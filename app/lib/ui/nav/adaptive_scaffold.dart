import 'dart:async' show Timer, unawaited;
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'breakpoint.dart';
import 'sidebar_provider.dart';
import '../../crypto/key_manager.dart';
import '../../crypto/secret_trigger/sequence_buffer.dart';
import '../../crypto/secret_trigger/sequence_encoding.dart';
import '../../crypto/secret_trigger/sequence_length.dart';
import '../../crypto/secret_trigger/vault_key_derivation.dart';
import '../../data/local/hidden/hidden_database.dart';
import '../../data/local/hidden/panic_canary.dart';
import '../../data/local/hidden/panic_wipe.dart';
import '../../data/local/hidden/vault_provisioning.dart';
import '../../domain/chat/hidden_vault_state.dart';
import '../../l10n/gen/app_localizations.dart';
import '../theme/components/app_badge.dart';
import '../screens/hidden/vault_setup_screen.dart';

enum _SetupPhase {
  revealEntry,
  revealConfirm,
  panicEntry,
  panicConfirm,
  done,
}

const _totalSetupSteps = 4;

extension on _SetupPhase {
  int get stepNumber => switch (this) {
        _SetupPhase.revealEntry => 1,
        _SetupPhase.revealConfirm => 2,
        _SetupPhase.panicEntry => 3,
        _SetupPhase.panicConfirm => 4,
        _SetupPhase.done => _totalSetupSteps,
      };
}

class AdaptiveDestination {
  const AdaptiveDestination({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    this.badge,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;

  final Object? badge;
}

/// Shell de navegação única (SPEC §9): decide `NavigationBar` (compact),
/// ou barra lateral que alterna dinamicamente entre `NavigationDrawer` (expandida)
/// e `NavigationRail` (colapsada) para telas maiores (tablet+ / medium e expanded).
class AdaptiveScaffold extends ConsumerStatefulWidget {
  const AdaptiveScaffold({
    super.key,
    required this.navigationShell,
    required this.destinations,
  });

  final StatefulNavigationShell navigationShell;
  final List<AdaptiveDestination> destinations;

  static Widget iconWithBadge(IconData icon, Object? badge) {
    if (badge == null) return Icon(icon);
    return AppBadge(label: '$badge', child: Icon(icon));
  }

  @override
  ConsumerState<AdaptiveScaffold> createState() => _AdaptiveScaffoldState();
}

class _AdaptiveScaffoldState extends ConsumerState<AdaptiveScaffold> {
  static const _tripleTapWindow = Duration(milliseconds: 500);
  static const _sequenceMaxDuration = Duration(seconds: 2);

  int _settingsTapCount = 0;
  DateTime? _firstSettingsTap;

  bool _listening = false;
  bool _hasTapped = false;
  SequenceBuffer<int>? _tapBuffer;
  Timer? _sequenceTimer;
  bool _recordingDot = false;

  bool get _isAndroid => !kIsWeb && Platform.isAndroid;

  // Setup flow state (Android tap-seq setup)
  _SetupPhase? _setupPhase;
  SequenceBuffer<int>? _setupBuffer;
  Timer? _setupTimer;
  List<int>? _revealCandidate;
  List<int>? _revealSequence;
  List<int>? _panicCandidate;
  String? _setupError;
  int _setupTapCount = 0;
  bool _setupSaving = false;

  @override
  void dispose() {
    _sequenceTimer?.cancel();
    _tapBuffer?.dispose();
    _setupTimer?.cancel();
    _setupBuffer?.dispose();
    super.dispose();
  }

  void _onDestinationSelected(int index) {
    if (_setupPhase != null) {
      _onSetupTap(index);
      return;
    }
    if (_listening) {
      _onTapInListeningMode(index);
      return;
    }

    if (index == 2) {
      final now = DateTime.now();
      if (_firstSettingsTap == null ||
          now.difference(_firstSettingsTap!) > _tripleTapWindow) {
        _firstSettingsTap = now;
        _settingsTapCount = 1;
      } else {
        _settingsTapCount++;
        if (_settingsTapCount >= 3) {
          _settingsTapCount = 0;
          _firstSettingsTap = null;
          unawaited(_handleSettingsTripleTap());
          return;
        }
      }
    } else {
      _settingsTapCount = 0;
      _firstSettingsTap = null;
    }

    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  Future<void> _handleSettingsTripleTap() async {
    final configured = await VaultProvisioning.isConfigured();
    if (!mounted) return;

    if (!configured) {
      if (_isAndroid) {
        _startSetup();
      } else {
        unawaited(Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => const VaultSetupScreen(),
          ),
        ));
      }
      return;
    }

    if (!_isAndroid) return;

    final state = ref.read(hiddenVaultStateProvider);
    if (state is HiddenVaultUnlocked) return;

    _startListening();
  }

  // ---- Setup flow (Android tap-seq) ----

  void _startSetup() {
    setState(() {
      _setupPhase = _SetupPhase.revealEntry;
      _setupError = null;
      _setupTapCount = 0;
      _setupSaving = false;
      _revealCandidate = null;
      _revealSequence = null;
      _panicCandidate = null;
    });
  }

  void _onSetupTap(int index) {
    final isFirstTap = _setupBuffer == null;
    _setupBuffer?.add(index);
    if (isFirstTap) {
      _setupBuffer = SequenceBuffer<int>(length: secretSequenceLength);
      _setupBuffer!.onComplete.listen(_onSetupSequence);
      _setupBuffer!.add(index);
      _setupTimer = Timer(const Duration(seconds: 2), _cancelSetup);
    }
    setState(() => _setupTapCount++);
  }

  void _cancelSetup() {
    setState(() {
      _setupPhase = null;
      _setupError = null;
      _setupTapCount = 0;
      _revealCandidate = null;
      _revealSequence = null;
      _panicCandidate = null;
    });
    _setupTimer?.cancel();
    _setupTimer = null;
    _setupBuffer?.dispose();
    _setupBuffer = null;
  }

  Future<void> _onSetupSequence(List<int> sequence) async {
    _setupTimer?.cancel();
    _setupTimer = null;
    _setupBuffer?.dispose();
    _setupBuffer = null;

    final l10n = AppLocalizations.of(context)!;
    final phase = _setupPhase;

    if (phase == _SetupPhase.revealEntry) {
      setState(() {
        _revealCandidate = sequence;
        _setupPhase = _SetupPhase.revealConfirm;
        _setupTapCount = 0;
        _setupError = null;
      });
    } else if (phase == _SetupPhase.revealConfirm) {
      if (!_listEqual(sequence, _revealCandidate!)) {
        setState(() {
          _revealCandidate = null;
          _setupPhase = _SetupPhase.revealEntry;
          _setupTapCount = 0;
          _setupError = l10n.vaultSetupMismatchError;
        });
        return;
      }
      setState(() {
        _revealSequence = _revealCandidate;
        _revealCandidate = null;
        _setupPhase = _SetupPhase.panicEntry;
        _setupTapCount = 0;
        _setupError = null;
      });
    } else if (phase == _SetupPhase.panicEntry) {
      setState(() {
        _panicCandidate = sequence;
        _setupPhase = _SetupPhase.panicConfirm;
        _setupTapCount = 0;
        _setupError = null;
      });
    } else if (phase == _SetupPhase.panicConfirm) {
      if (!_listEqual(sequence, _panicCandidate!)) {
        setState(() {
          _panicCandidate = null;
          _setupPhase = _SetupPhase.panicEntry;
          _setupTapCount = 0;
          _setupError = l10n.vaultSetupMismatchError;
        });
        return;
      }
      if (_listEqual(sequence, _revealSequence!)) {
        setState(() {
          _panicCandidate = null;
          _setupPhase = _SetupPhase.panicEntry;
          _setupTapCount = 0;
          _setupError = l10n.vaultSetupSameAsRevealError;
        });
        return;
      }
      final reveal = _revealSequence!;
      final panic = _panicCandidate!;
      setState(() {
        _panicCandidate = null;
        _setupTapCount = 0;
        _setupError = null;
        _setupSaving = true;
      });
      await _saveVault(reveal, panic);
      if (!mounted) return;
      setState(() {
        _setupSaving = false;
        _setupPhase = _SetupPhase.done;
      });
    }
  }

  Future<void> _saveVault(List<int> reveal, List<int> panic) async {
    final revealBytes = encodePatternSequence(reveal);
    final panicBytes = encodePatternSequence(panic);
    await VaultProvisioning().setup(
      revealSequenceMaterial: revealBytes.toList(),
      panicSequenceMaterial: panicBytes.toList(),
    );
  }

  bool _listEqual(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _startListening() {
    _listening = true;
    _hasTapped = false;
    _tapBuffer = SequenceBuffer<int>(length: secretSequenceLength);
    _tapBuffer!.onComplete.listen(_onTapSequence);
  }

  void _onTapInListeningMode(int index) {
    _tapBuffer?.add(index);

    if (!_hasTapped) {
      _hasTapped = true;
      _recordingDot = true;
      if (mounted) setState(() {});
      _sequenceTimer = Timer(_sequenceMaxDuration, _stopListening);
    }
  }

  void _stopListening() {
    _listening = false;
    _hasTapped = false;
    _sequenceTimer?.cancel();
    _sequenceTimer = null;
    _tapBuffer?.dispose();
    _tapBuffer = null;
    if (_recordingDot) {
      _recordingDot = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _onTapSequence(List<int> sequence) async {
    _stopListening();
    final derivation = VaultKeyDerivation();
    final material = encodePatternSequence(sequence).toList();

    try {
      final results = await Future.wait([
        derivation.deriveRevealKey(material),
        derivation.derivePanicKey(material),
      ]);
      final revealKey = results[0];
      final panicKey = results[1];

      final db = await HiddenDatabase.tryOpen(cipherKey: revealKey);
      if (db != null) {
        final isLocked =
            ref.read(hiddenVaultStateProvider) is HiddenVaultLocked;
        if (isLocked) {
          final keyManager = KeyManager();
          final keys = await keyManager.loadOrCreate();
          await ref
              .read(hiddenVaultStateProvider.notifier)
              .unlock(database: db, keys: keys);
        } else {
          await db.close();
          await ref.read(hiddenVaultStateProvider.notifier).lock();
        }
        return;
      }

      if (await PanicCanary.tryOpen(cipherKey: panicKey)) {
        await PanicWipe(keyDerivation: derivation).wipe();
      }
    } finally {
      if (mounted) setState(() => _recordingDot = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isExpanded = ref.watch(sidebarExpandedProvider);

    Widget navChild = LayoutBuilder(
      builder: (context, constraints) {
        final breakpoint = breakpointForWidth(constraints.maxWidth);
        switch (breakpoint) {
          case AppBreakpoint.compact:
            return _CompactLayout(
              navigationShell: widget.navigationShell,
              destinations: widget.destinations,
              onDestinationSelected: _onDestinationSelected,
            );
          case AppBreakpoint.medium:
            return _RailLayout(
              navigationShell: widget.navigationShell,
              destinations: widget.destinations,
              extended: false,
              onDestinationSelected: _onDestinationSelected,
            );
          case AppBreakpoint.expanded:
            if (isExpanded) {
              return _DrawerLayout(
                navigationShell: widget.navigationShell,
                destinations: widget.destinations,
                onDestinationSelected: _onDestinationSelected,
              );
            } else {
              return _RailLayout(
                navigationShell: widget.navigationShell,
                destinations: widget.destinations,
                extended: false,
                onDestinationSelected: _onDestinationSelected,
              );
            }
        }
      },
    );

    if (_isAndroid) {
      if (_setupPhase != null) {
        navChild = Stack(
          children: [
            navChild,
            // O overlay cobre a tela inteira (inclusive a navbar) para
            // exibir instrução/progresso, mas o cadastro depende de o
            // usuário tocar na navbar *por baixo* dele — um `Material`
            // opaco em `Positioned.fill` absorve o toque antes que ele
            // chegue à `NavigationBar`. `IgnorePointer` deixa o overlay
            // passar os toques adiante em todo fase exceto `done`, onde o
            // botão "Concluído" precisa ser tocável.
            // O overlay cobre a tela inteira (inclusive a navbar) para
            // exibir instrução/progresso, mas o cadastro depende de o
            // usuário tocar na navbar *por baixo* dele — um `Material`
            // opaco em `Positioned.fill` absorve o toque antes que ele
            // chegue à `NavigationBar`. `IgnorePointer` deixa o overlay
            // passar os toques adiante em todo fase exceto `done`, onde o
            // botão "Concluído" precisa ser tocável.
            IgnorePointer(
              ignoring: _setupPhase != _SetupPhase.done,
              child: _buildSetupOverlay(context),
            ),
          ],
        );
      } else if (_recordingDot) {
        navChild = Stack(
          children: [
            navChild,
            _buildRecordingDot(context),
          ],
        );
      }
    }

    return navChild;
  }

  Widget _buildRecordingDot(BuildContext context) {
    return Positioned(
      bottom: 4,
      right: 8,
      child: Container(
        width: 4,
        height: 4,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primary.withAlpha(80),
          shape: BoxShape.circle,
        ),
      ),
    );
  }

  Widget _buildSetupOverlay(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final phase = _setupPhase!;

    final String instruction;
    if (_setupSaving) {
      instruction = l10n.vaultSetupSaving;
    } else if (phase == _SetupPhase.done) {
      instruction = l10n.vaultSetupTapDoneMessage;
    } else if (phase == _SetupPhase.revealEntry) {
      instruction = l10n.vaultSetupTapRevealEntryInstruction(
        secretSequenceLength,
      );
    } else if (phase == _SetupPhase.revealConfirm) {
      instruction = l10n.vaultSetupTapRevealConfirmInstruction;
    } else if (phase == _SetupPhase.panicEntry) {
      instruction = l10n.vaultSetupTapPanicEntryInstruction;
    } else {
      instruction = l10n.vaultSetupTapPanicConfirmInstruction;
    }

    final showProgress = !_setupSaving && phase != _SetupPhase.done;

    return Positioned.fill(
      child: Material(
        color: Colors.black.withAlpha(120),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Card(
                  elevation: 4,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_setupSaving)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 16),
                            child: CircularProgressIndicator(),
                          )
                        else ...[
                          if (showProgress) ...[
                            Text(
                              l10n.vaultSetupTapStepIndicator(
                                phase.stepNumber,
                                _totalSetupSteps,
                              ),
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: colorScheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                          Icon(
                            phase == _SetupPhase.done
                                ? Icons.check_circle_outline
                                : Icons.touch_app_outlined,
                            size: 48,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            instruction,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              height: 1.4,
                            ),
                          ),
                          if (showProgress) ...[
                            const SizedBox(height: 12),
                            Text(
                              l10n.vaultSetupTapProgress(
                                _setupTapCount,
                                secretSequenceLength,
                              ),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurface.withAlpha(180),
                              ),
                            ),
                          ],
                          if (_setupError != null) ...[
                            const SizedBox(height: 12),
                            Text(
                              _setupError!,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: colorScheme.error,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
                if (phase == _SetupPhase.done)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: FilledButton(
                      onPressed: _cancelSetup,
                      child: Text(l10n.vaultSetupDoneAction),
                    ),
                  )
                else ...[
                  const SizedBox(height: 16),
                  Text(
                    l10n.vaultSetupTapNavbarHint,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurface.withAlpha(180),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactLayout extends StatelessWidget {
  const _CompactLayout({
    required this.navigationShell,
    required this.destinations,
    required this.onDestinationSelected,
  });

  final StatefulNavigationShell navigationShell;
  final List<AdaptiveDestination> destinations;
  final ValueChanged<int> onDestinationSelected;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: onDestinationSelected,
        destinations: [
          for (final d in destinations)
            NavigationDestination(
              icon: AdaptiveScaffold.iconWithBadge(d.icon, d.badge),
              selectedIcon: Icon(d.selectedIcon),
              label: d.label,
            ),
        ],
      ),
    );
  }
}

class _RailLayout extends ConsumerWidget {
  const _RailLayout({
    required this.navigationShell,
    required this.destinations,
    required this.extended,
    required this.onDestinationSelected,
  });

  final StatefulNavigationShell navigationShell;
  final List<AdaptiveDestination> destinations;
  final bool extended;
  final ValueChanged<int> onDestinationSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            extended: extended,
            selectedIndex: navigationShell.currentIndex,
            onDestinationSelected: onDestinationSelected,
            labelType: extended ? null : NavigationRailLabelType.all,
            leading: IconButton(
              icon: const Icon(Icons.menu),
              tooltip: 'Expandir menu',
              onPressed: () =>
                  ref.read(sidebarExpandedProvider.notifier).state = true,
            ),
            destinations: [
              for (final d in destinations)
                NavigationRailDestination(
                  icon: AdaptiveScaffold.iconWithBadge(d.icon, d.badge),
                  selectedIcon: Icon(d.selectedIcon),
                  label: Text(d.label),
                ),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: navigationShell),
        ],
      ),
    );
  }
}

class _DrawerLayout extends ConsumerWidget {
  const _DrawerLayout({
    required this.navigationShell,
    required this.destinations,
    required this.onDestinationSelected,
  });

  final StatefulNavigationShell navigationShell;
  final List<AdaptiveDestination> destinations;
  final ValueChanged<int> onDestinationSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      body: Row(
        children: [
          SizedBox(
            width: 280,
            child: NavigationDrawer(
              selectedIndex: navigationShell.currentIndex,
              onDestinationSelected: onDestinationSelected,
              children: [
                Padding(
                  padding: const EdgeInsets.only(
                      top: 16, bottom: 8, left: 28, right: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        l10n.appTitle,
                        style:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.menu_open),
                        tooltip: 'Recolher menu',
                        onPressed: () => ref
                            .read(sidebarExpandedProvider.notifier)
                            .state = false,
                      ),
                    ],
                  ),
                ),
                for (final d in destinations)
                  NavigationDrawerDestination(
                    icon: AdaptiveScaffold.iconWithBadge(d.icon, d.badge),
                    selectedIcon: Icon(d.selectedIcon),
                    label: Text(d.label),
                  ),
              ],
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: navigationShell,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
