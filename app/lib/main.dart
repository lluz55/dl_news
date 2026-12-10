import 'dart:async';
import 'dart:io';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'domain/rss/rss_providers.dart';
import 'domain/post_aggregation.dart';
import 'domain/search/search_providers.dart';
import 'package:google_fonts/google_fonts.dart';

import 'crash_logging.dart';
import 'crypto/dev_config.dart';
import 'crypto/key_manager.dart';
import 'crypto/secret_trigger/keyboard_sequence_detector.dart';
import 'crypto/secret_trigger/sequence_buffer.dart';
import 'crypto/secret_trigger/sequence_encoding.dart';
import 'crypto/secret_trigger/sequence_length.dart';
import 'crypto/secret_trigger/vault_background_lock.dart';
import 'crypto/secret_trigger/vault_inactivity_guard.dart';
import 'crypto/secret_trigger/vault_key_derivation.dart';
import 'crypto/secret_trigger/vault_unlock_controller.dart';
import 'data/local/app_database.dart';
import 'data/tts/linux_audio_backend.dart';
import 'data/local/hidden/hidden_database.dart';
import 'data/local/local_index_database.dart';
import 'data/local/hidden/panic_canary.dart';
import 'data/local/hidden/panic_wipe.dart';
import 'data/providers.dart';
import 'domain/chat/chat_providers.dart';
import 'sync/providers.dart' as sync_providers;
import 'domain/chat/hidden_vault_state.dart';
import 'domain/chat/vault_lock_settings.dart';
import 'domain/theme_settings.dart';
import 'l10n/gen/app_localizations.dart';
import 'ui/nav/esc_pop_handler.dart';
import 'ui/onboarding_notifier.dart';
import 'ui/router.dart';
import 'ui/share_binding.dart';
import 'ui/screens/hidden/conversations_screen.dart';
import 'ui/theme/app_theme.dart';

void main() {
  // Todo o app roda dentro de uma zona guardada para que erros assíncronos
  // não tratados (streams de background, futures, isolates) sejam
  // registrados em vez de sumirem — a causa do "crash/erro sem log".
  // `ensureInitialized` e `runApp` precisam rodar NESTA zona (senão o
  // Flutter reclama de "Zone mismatch"), por isso ficam dentro do callback.
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    initLinuxAudioBackend(); // só atua no Linux (just_audio_media_kit/libmpv)

    // Fontes Sora/Inter embutidas em assets/fonts/ (redesign 2026-09):
    // sem isto o google_fonts baixaria as fontes em runtime — o app é
    // offline-first e não faz tráfego fora dos relays (SPEC §10).
    GoogleFonts.config.allowRuntimeFetching = false;

    // Erros de build/layout do Flutter: mantém o comportamento padrão
    // (tela de erro em debug) e também registra.
    final defaultOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      defaultOnError?.call(details);
      CrashLogger.instance
          .log(details.exception, details.stack, context: 'FlutterError');
    };
    // Erros assíncronos que chegam à plataforma (ex.: stream sem onError).
    WidgetsBinding.instance.platformDispatcher.onError = (error, stack) {
      CrashLogger.instance.log(error, stack, context: 'PlatformDispatcher');
      return true;
    };

    final database = await AppDatabase.open();
    final localIndex = await LocalIndexDatabase.open();

    final devConfig = await DevConfig.load();

    final onboardingRows = await database.crdt
        .watch(
          'SELECT onboarding_completed FROM app_preferences WHERE id = ?1',
          () => ['app'],
        )
        .first;
    if (onboardingRows.isNotEmpty &&
        (onboardingRows.single['onboarding_completed'] as int?) == 1) {
      onboardingNotifier.value = true;
    }

    runApp(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
          localIndexDatabaseProvider.overrideWithValue(localIndex),
          if (devConfig != null)
            sync_providers.devConfigProvider.overrideWithValue(devConfig),
        ],
        child: const App(),
      ),
    );
  }, (error, stack) {
    CrashLogger.instance.log(error, stack, context: 'zone');
  });
}

class App extends ConsumerStatefulWidget {
  const App({super.key, this.keyManager, this.vaultKeyDerivation});

  final KeyManager? keyManager;
  final VaultKeyDerivation? vaultKeyDerivation;

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> with WidgetsBindingObserver {
  final _keyboardBuffer = SequenceBuffer<LogicalKeyboardKey>(
    length: secretSequenceLength,
  );

  late final KeyManager _keyManager;
  late final VaultKeyDerivation _vaultKeyDerivation;
  KeyboardSequenceDetector? _keyboardDetector;
  EscPopHandler? _escPopHandler;
  ShareBinding? _share;
  VaultUnlockController<LogicalKeyboardKey>? _keyboardUnlockController;

  bool get _isKeyboardMode => kIsWeb || !Platform.isAndroid;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _keyManager = widget.keyManager ?? KeyManager();
    _vaultKeyDerivation = widget.vaultKeyDerivation ?? VaultKeyDerivation();

    if (_isKeyboardMode) {
      _keyboardDetector = KeyboardSequenceDetector(_keyboardBuffer)..attach();
      _keyboardUnlockController = VaultUnlockController<LogicalKeyboardKey>(
        buffer: _keyboardBuffer,
        encodeSequence: encodeKeySequence,
        keyDerivation: _vaultKeyDerivation,
        onAttempt: _handleUnlockAttempt,
      );
    }

    _escPopHandler = EscPopHandler()..attach();

    // Agregação RSS agendada (manhã/noite) enquanto o app está aberto.
    ref.read(rssSchedulerProvider);
    ref.read(searchBackfillProvider);
    ref.read(postAggregationProvider);
    _share = ShareBinding(ref)..start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _share?.dispose();
    _keyboardDetector?.detach();
    _escPopHandler?.detach();
    _keyboardUnlockController?.dispose();
    _keyboardBuffer.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(rssSchedulerProvider).checkNow();
    }
    if (isGenuinelyBackgrounded(state)) {
      final settings = ref.watch(vaultLockSettingsProvider).asData?.value;
      if (settings?.aggressiveLock ??
          VaultLockSettings.defaults.aggressiveLock) {
        ref.read(hiddenVaultStateProvider.notifier).lock();
      }
    }
  }

  Future<void> _handleUnlockAttempt(VaultUnlockAttempt attempt) async {
    final isLocked = ref.read(hiddenVaultStateProvider) is HiddenVaultLocked;
    if (!isLocked) return;

    final hiddenDatabase = await HiddenDatabase.tryOpen(
      cipherKey: attempt.revealKey,
    );
    if (hiddenDatabase != null) {
      final keys = await _keyManager.loadOrCreate();
      await ref
          .read(hiddenVaultStateProvider.notifier)
          .unlock(database: hiddenDatabase, keys: keys);
      return;
    }

    if (await PanicCanary.tryOpen(cipherKey: attempt.panicKey)) {
      await PanicWipe(keyDerivation: _vaultKeyDerivation).wipe();
    }
  }

  @override
  Widget build(BuildContext context) {
    final vaultState = ref.watch(hiddenVaultStateProvider);
    final themeSettings = ref.watch(themeSettingsProvider).asData?.value ??
        ThemeSettings.defaults;

    ref.watch(sync_providers.devPingWatcherProvider);

    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        final useDynamic = themeSettings.useDynamicColor;
        final theme = themeSettings.useHighContrast
            ? AppTheme.highContrast(
                dynamicScheme: useDynamic ? lightDynamic : null,
                seedColor: themeSettings.seedColor,
                dark: false,
              )
            : AppTheme.light(
                dynamicScheme: useDynamic ? lightDynamic : null,
                seedColor: themeSettings.seedColor,
              );
        final darkTheme = themeSettings.useHighContrast
            ? AppTheme.highContrast(
                dynamicScheme: useDynamic ? darkDynamic : null,
                seedColor: themeSettings.seedColor,
                dark: true,
              )
            : themeSettings.useTrueDark
                ? AppTheme.trueDark(
                    dynamicScheme: useDynamic ? darkDynamic : null,
                    seedColor: themeSettings.seedColor,
                  )
                : AppTheme.dark(
                    dynamicScheme: useDynamic ? darkDynamic : null,
                    seedColor: themeSettings.seedColor,
                  );

        if (vaultState is HiddenVaultUnlocked) {
          return ProviderScope(
            overrides: [
              hiddenDatabaseProvider.overrideWithValue(vaultState.database),
              ownNostrKeysProvider.overrideWithValue(vaultState.keys),
            ],
            child: _UnlockedVaultApp(
              theme: theme,
              darkTheme: darkTheme,
              themeMode: themeSettings.themeMode,
              onTimeout: () =>
                  ref.read(hiddenVaultStateProvider.notifier).lock(),
            ),
          );
        }

        return MaterialApp.router(
          onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
          debugShowCheckedModeBanner: false,
          theme: theme,
          darkTheme: darkTheme,
          themeMode: themeSettings.themeMode,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: appRouter,
        );
      },
    );
  }
}

class _UnlockedVaultApp extends ConsumerWidget {
  const _UnlockedVaultApp({
    required this.theme,
    required this.darkTheme,
    required this.themeMode,
    required this.onTimeout,
  });

  final ThemeData theme;
  final ThemeData darkTheme;
  final ThemeMode themeMode;
  final VoidCallback onTimeout;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lockSettings = ref.watch(vaultLockSettingsProvider).asData?.value ??
        VaultLockSettings.defaults;

    return VaultInactivityGuard(
      mode: lockSettings.mode,
      timeout: lockSettings.timeout,
      onTimeout: onTimeout,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        darkTheme: darkTheme,
        themeMode: themeMode,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const ConversationsScreen(),
      ),
    );
  }
}
