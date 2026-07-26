import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nostr/nostr.dart' as nostr;
import 'package:package_info_plus/package_info_plus.dart';

import '../../crypto/providers.dart';
import '../../data/local/hidden/panic_wipe.dart';
import '../../data/local/hidden/vault_provisioning.dart';
import '../../data/providers.dart';
import '../../domain/chat/hidden_vault_state.dart';
import '../../domain/feed_source_settings.dart';
import '../../domain/theme_settings.dart';
import '../../l10n/gen/app_localizations.dart';
import '../onboarding_notifier.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';
import '../theme/components/app_switch.dart';
import '../theme/components/app_radio_group.dart';
import '../theme/components/app_text_field.dart';
import 'hidden/vault_setup_screen.dart';
import 'settings/settings_card.dart';
import 'settings/settings_sheet.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsScreenTitle)),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isExpanded = constraints.maxWidth >= 600;

          if (isExpanded) {
            return Padding(
              padding: EdgeInsets.symmetric(
                horizontal: spacing.lg,
                vertical: spacing.md,
              ),
              child: CustomScrollView(
                slivers: [
                  SliverGrid(
                    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 400,
                      mainAxisExtent: 104,
                      crossAxisSpacing: spacing.md,
                      mainAxisSpacing: spacing.md,
                    ),
                    delegate: SliverChildListDelegate([
                      _AppearanceCard(),
                      _RelaysCard(),
                      if (!kIsWeb) _IdentityCard(),
                      _FeedSourceCard(),
                      _AdvancedCard(),
                    ]),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.only(top: spacing.md),
                      child: _ResetSection(),
                    ),
                  ),
                ],
              ),
            );
          }

          return ListView(
            padding: EdgeInsets.all(spacing.md),
            children: [
              _AppearanceCard(),
              SizedBox(height: spacing.md),
              _RelaysCard(),
              if (!kIsWeb) ...[
                SizedBox(height: spacing.md),
                _IdentityCard(),
              ],
              SizedBox(height: spacing.md),
              _FeedSourceCard(),
              SizedBox(height: spacing.md),
              _AdvancedCard(),
              SizedBox(height: spacing.lg),
              _ResetSection(),
            ],
          );
        },
      ),
    );
  }
}

class _AppearanceCard extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final themeSettings = ref.watch(themeSettingsProvider).asData?.value ??
        ThemeSettings.defaults;

    String modeLabel;
    switch (themeSettings.themeMode) {
      case ThemeMode.system:
        modeLabel = l10n.settingsThemeModeSystem;
      case ThemeMode.light:
        modeLabel = l10n.settingsThemeModeLight;
      case ThemeMode.dark:
        modeLabel = l10n.settingsThemeModeDark;
    }

    return SettingsCard(
      icon: const Icon(Icons.palette_outlined),
      title: l10n.settingsAppearanceTitle,
      subtitle: modeLabel,
      onTap: () => _showAppearanceSheet(context, ref),
    );
  }
}

class _RelaysCard extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final relays = ref.watch(relaysProvider).asData?.value;

    String subtitle;
    if (relays == null || relays.isEmpty) {
      subtitle = l10n.settingsRelaysEmpty;
    } else {
      subtitle = '${relays.length} relay${relays.length > 1 ? 's' : ''}';
    }

    return SettingsCard(
      icon: const Icon(Icons.dns_outlined),
      title: l10n.settingsRelaysTitle,
      subtitle: subtitle,
      onTap: () => context.push('/settings/relays'),
    );
  }
}

class _IdentityCard extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final keysAsync = ref.watch(ownKeysProvider);

    final subtitle = keysAsync.when(
      data: (keys) => keys.npub.substring(0, 16).padRight(19, '…'),
      loading: () => l10n.settingsVersionLoading,
      error: (_, __) => 'Erro',
    );

    return SettingsCard(
      icon: const Icon(Icons.key_outlined),
      title: l10n.settingsNostrIdentityTitle,
      subtitle: subtitle,
      onTap: () => _showIdentitySheet(context, ref),
    );
  }
}

class _FeedSourceCard extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final settings = ref.watch(feedSourceSettingsProvider).valueOrNull ??
        FeedSourceSettings.defaults;

    final subtitle =
        settings.feedSource == FeedSource.hn ? 'Hacker News' : l10n.navTabNews;

    return SettingsCard(
      icon: const Icon(Icons.source_outlined),
      title: l10n.settingsFeedSourceTitle,
      subtitle: subtitle,
      onTap: () => _showFeedSourceSheet(context, ref),
    );
  }
}

class _AdvancedCard extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;

    return FutureBuilder<PackageInfo>(
      future: PackageInfo.fromPlatform(),
      builder: (context, snapshot) {
        final info = snapshot.data;
        return SettingsCard(
          icon: const Icon(Icons.tune_outlined),
          title: l10n.settingsVersionTitle,
          subtitle: info == null
              ? l10n.settingsVersionLoading
              : '${info.version}+${info.buildNumber}',
          onTap: () => _showAdvancedSheet(context, ref, l10n),
        );
      },
    );
  }
}

class _ResetSection extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;

    return Center(
      child: OutlinedButton.icon(
        onPressed: () => _confirmReset(context, ref, l10n),
        icon: const Icon(Icons.refresh),
        label: Text(l10n.settingsResetAction),
        style: OutlinedButton.styleFrom(
          foregroundColor: Theme.of(context).colorScheme.error,
          side: BorderSide(color: Theme.of(context).colorScheme.error),
        ),
      ),
    );
  }

  void _confirmReset(
      BuildContext context, WidgetRef ref, AppLocalizations l10n) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.settingsResetTitle),
        content: Text(l10n.settingsResetWarning),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.actionCancel),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              final db = ref.read(appDatabaseProvider);
              await db.resetApp();
              // "Apagar todos os dados" também precisa levar o cofre oculto
              // junto (SPEC do disfarce) — mesmo wipe seguro do gatilho de
              // pânico, silencioso, sem nunca mencionar "cofre" na UI.
              await ref.read(hiddenVaultStateProvider.notifier).lock();
              await PanicWipe().wipe();
              onboardingNotifier.value = false;
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(l10n.settingsResetDone)),
                );
              }
            },
            child: Text(l10n.settingsResetConfirm),
          ),
        ],
      ),
    );
  }
}

// ─── Appearance sheet ──────────────────────────────────────────────────────────

void _showAppearanceSheet(BuildContext context, WidgetRef ref) {
  final l10n = AppLocalizations.of(context)!;

  showSettingsSheet(
    context: context,
    title: Text(l10n.settingsAppearanceTitle),
    child: _AppearanceSheetContent(),
  );
}

class _AppearanceSheetContent extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final themeSettings = ref.watch(themeSettingsProvider).asData?.value ??
        ThemeSettings.defaults;
    final themeSettingsRepo = ref.read(themeSettingsRepositoryProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppRadioGroup<ThemeMode>(
          value: themeSettings.themeMode,
          onChanged: (m) => themeSettingsRepo.setThemeMode(m),
          options: [
            AppRadioOption(
              value: ThemeMode.system,
              icon: Icons.brightness_auto_outlined,
              label: l10n.settingsThemeModeSystem,
            ),
            AppRadioOption(
              value: ThemeMode.light,
              icon: Icons.light_mode_outlined,
              label: l10n.settingsThemeModeLight,
            ),
            AppRadioOption(
              value: ThemeMode.dark,
              icon: Icons.dark_mode_outlined,
              label: l10n.settingsThemeModeDark,
            ),
          ],
        ),
        SizedBox(height: spacing.md),
        Text(
          l10n.settingsSeedColorLabel,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        SizedBox(height: spacing.sm),
        Wrap(
          spacing: spacing.sm,
          runSpacing: spacing.sm,
          children: [
            for (final color in AppTheme.seedPalette)
              _SeedColorSwatch(
                color: color,
                selected: (themeSettings.seedColor ?? AppTheme.defaultSeedColor)
                        .toARGB32() ==
                    color.toARGB32(),
                onTap: () => themeSettingsRepo.setSeedColor(color),
              ),
          ],
        ),
        SizedBox(height: spacing.sm),
        ListTile(
          leading: const Icon(Icons.wallpaper_outlined),
          title: Text(l10n.settingsDynamicColorLabel),
          subtitle: Text(l10n.settingsDynamicColorSubtitle),
          trailing: AppSwitch(
            value: themeSettings.useDynamicColor,
            onChanged: (value) => themeSettingsRepo.setUseDynamicColor(value),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.dark_mode_outlined),
          title: Text(l10n.settingsTrueDarkLabel),
          subtitle: Text(l10n.settingsTrueDarkSubtitle),
          trailing: AppSwitch(
            value: themeSettings.useTrueDark,
            onChanged: (value) => themeSettingsRepo.setUseTrueDark(value),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.contrast_outlined),
          title: Text(l10n.settingsHighContrastLabel),
          subtitle: Text(l10n.settingsHighContrastSubtitle),
          trailing: AppSwitch(
            value: themeSettings.useHighContrast,
            onChanged: (value) => themeSettingsRepo.setUseHighContrast(value),
          ),
        ),
      ],
    );
  }
}

class _SeedColorSwatch extends StatelessWidget {
  const _SeedColorSwatch({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: selected
                ? Border.all(
                    color: Theme.of(context).colorScheme.onSurface,
                    width: 2,
                  )
                : null,
          ),
          child: selected
              ? Icon(Icons.check, color: _contrastingColor(color), size: 20)
              : null,
        ),
      ),
    );
  }

  Color _contrastingColor(Color background) =>
      ThemeData.estimateBrightnessForColor(background) == Brightness.dark
          ? Colors.white
          : Colors.black;
}

// ─── Identity sheet ───────────────────────────────────────────────────────────

void _showIdentitySheet(BuildContext context, WidgetRef ref) {
  final l10n = AppLocalizations.of(context)!;

  showSettingsSheet(
    context: context,
    title: Text(l10n.settingsNostrIdentityTitle),
    child: _IdentitySheetContent(),
  );
}

class _IdentitySheetContent extends ConsumerStatefulWidget {
  @override
  ConsumerState<_IdentitySheetContent> createState() =>
      _IdentitySheetContentState();
}

class _IdentitySheetContentState extends ConsumerState<_IdentitySheetContent> {
  bool _revealNsec = false;

  void _copyToClipboard(BuildContext context, String text, String message) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _generateNewIdentity(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.settingsNostrIdentityGenerateConfirmTitle),
        content: Text(l10n.settingsNostrIdentityGenerateConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.actionCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.actionOk),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final newKeys = nostr.Keys.generate();
    await ref.read(keyManagerProvider).save(newKeys.secret);
    ref.invalidate(ownKeysProvider);
  }

  Future<void> _importIdentity(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final controller = TextEditingController();

    final inputKey = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.settingsNostrIdentityImportDialogTitle),
        content: AppTextField(
          controller: controller,
          hint: l10n.settingsNostrIdentityImportHint,
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.actionCancel),
          ),
          FilledButton(
            onPressed: () {
              final val = controller.text.trim();
              if (val.isNotEmpty) {
                Navigator.of(ctx).pop(val);
              }
            },
            child: Text(l10n.actionOk),
          ),
        ],
      ),
    );

    controller.dispose();

    if (inputKey == null || inputKey.isEmpty) return;

    nostr.Keys keys;
    try {
      keys = nostr.Keys(inputKey);
    } on Object {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.settingsNostrIdentityInvalidKey)),
        );
      }
      return;
    }

    if (!context.mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.settingsNostrIdentityImportConfirmTitle),
        content: Text(l10n.settingsNostrIdentityImportConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.actionCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.actionOk),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    await ref.read(keyManagerProvider).save(keys.secret);
    ref.invalidate(ownKeysProvider);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final keysAsync = ref.watch(ownKeysProvider);

    return keysAsync.when(
      data: (keys) {
        final npub = keys.npub;
        final nsecBech32 = keys.nsec;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.settingsNostrIdentityNpub),
              subtitle:
                  Text(npub, maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: IconButton(
                icon: const Icon(Icons.copy),
                onPressed: () => _copyToClipboard(
                  context,
                  npub,
                  l10n.settingsNostrIdentityCopied,
                ),
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.settingsNostrIdentityNsec),
              subtitle: Text(
                _revealNsec
                    ? nsecBech32
                    : '••••••••••••••••••••••••••••••••••••••••••••••••',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: Icon(
                        _revealNsec ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => _revealNsec = !_revealNsec),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy),
                    onPressed: () => _copyToClipboard(
                      context,
                      nsecBech32,
                      l10n.settingsNostrIdentityCopied,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: spacing.sm),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _generateNewIdentity(context),
                    icon: const Icon(Icons.autorenew),
                    label: Text(l10n.settingsNostrIdentityGenerate),
                  ),
                ),
                SizedBox(width: spacing.sm),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _importIdentity(context),
                    icon: const Icon(Icons.file_download_outlined),
                    label: Text(l10n.settingsNostrIdentityImport),
                  ),
                ),
              ],
            ),
          ],
        );
      },
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsets.all(16.0),
          child: CircularProgressIndicator(),
        ),
      ),
      error: (err, _) => ListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Error loading keys'),
        subtitle: Text(err.toString()),
      ),
    );
  }
}

// ─── Feed source sheet ────────────────────────────────────────────────────────

void _showFeedSourceSheet(BuildContext context, WidgetRef ref) {
  final l10n = AppLocalizations.of(context)!;

  showSettingsSheet(
    context: context,
    title: Text(l10n.settingsFeedSourceTitle),
    child: _FeedSourceSheetContent(),
  );
}

class _FeedSourceSheetContent extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final settings = ref.watch(feedSourceSettingsProvider).valueOrNull ??
        FeedSourceSettings.defaults;
    final repo = ref.read(feedSourceRepositoryProvider);

    return AppRadioGroup<FeedSource>(
      value: settings.feedSource,
      onChanged: (s) => repo.setFeedSource(s),
      options: [
        const AppRadioOption(
          value: FeedSource.hn,
          label: 'Hacker News',
          icon: Icons.terminal_outlined,
        ),
        AppRadioOption(
          value: FeedSource.tabnews,
          label: l10n.navTabNews,
          icon: Icons.forum_outlined,
        ),
      ],
    );
  }
}

// ─── Advanced sheet ───────────────────────────────────────────────────────────

void _showAdvancedSheet(
    BuildContext context, WidgetRef ref, AppLocalizations l10n) {
  showSettingsSheet(
    context: context,
    title: Text(l10n.settingsVersionTitle),
    child: _AdvancedSheetContent(),
  );
}

class _AdvancedSheetContent extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;

    return FutureBuilder<PackageInfo>(
      future: PackageInfo.fromPlatform(),
      builder: (context, snapshot) {
        final info = snapshot.data;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.info_outline),
              title: Text(l10n.settingsVersionTitle),
              subtitle: Text(
                info == null
                    ? l10n.settingsVersionLoading
                    : '${info.version}+${info.buildNumber}',
              ),
              onLongPress: () => _handleVersionLongPress(context, l10n),
            ),
          ],
        );
      },
    );
  }

  Future<void> _handleVersionLongPress(
      BuildContext context, AppLocalizations l10n) async {
    if (kIsWeb) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.vaultSetupUnsupportedWeb)),
      );
      return;
    }

    if (await VaultProvisioning.isConfigured()) return;
    if (!context.mounted) return;

    await Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const VaultSetupScreen()),
    );
  }
}
