import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../crypto/secret_trigger/keyboard_sequence_detector.dart';
import '../../../crypto/secret_trigger/sequence_buffer.dart';
import '../../../crypto/secret_trigger/sequence_encoding.dart';
import '../../../crypto/secret_trigger/sequence_length.dart';
import '../../../data/local/hidden/vault_provisioning.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../theme/app_spacing.dart';

enum _SetupPhase {
  revealEntry,
  revealConfirm,
  panicEntry,
  panicConfirm,
  done,
}

class VaultSetupScreen extends StatefulWidget {
  const VaultSetupScreen({super.key});

  @override
  State<VaultSetupScreen> createState() => _VaultSetupScreenState();
}

class _VaultSetupScreenState extends State<VaultSetupScreen> {
  late final SequenceBuffer<LogicalKeyboardKey> _keyBuffer;
  late final KeyboardSequenceDetector _keyboardDetector;
  StreamSubscription? _subscription;

  _SetupPhase _phase = _SetupPhase.revealEntry;
  List<int>? _revealCandidate;
  List<int>? _revealSequence;
  List<int>? _panicCandidate;
  List<int>? _panicSequence;
  String? _errorMessage;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _keyBuffer = SequenceBuffer<LogicalKeyboardKey>(
      length: secretSequenceLength,
    );
    _keyboardDetector = KeyboardSequenceDetector(_keyBuffer)..attach();
    _subscription = _keyBuffer.onComplete.listen(_handleKeySequence);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _keyboardDetector.detach();
    _keyBuffer.dispose();
    super.dispose();
  }

  bool _sequencesEqual(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _handleKeySequence(List<LogicalKeyboardKey> sequence) {
    _handleSequence(sequence.map((k) => k.keyId).toList());
  }

  Future<void> _handleSequence(List<int> sequence) async {
    final l10n = AppLocalizations.of(context)!;

    switch (_phase) {
      case _SetupPhase.revealEntry:
        setState(() {
          _revealCandidate = sequence;
          _phase = _SetupPhase.revealConfirm;
          _errorMessage = null;
        });
      case _SetupPhase.revealConfirm:
        if (!_sequencesEqual(sequence, _revealCandidate!)) {
          setState(() {
            _revealCandidate = null;
            _phase = _SetupPhase.revealEntry;
            _errorMessage = l10n.vaultSetupMismatchError;
          });
          return;
        }
        setState(() {
          _revealSequence = _revealCandidate;
          _revealCandidate = null;
          _phase = _SetupPhase.panicEntry;
          _errorMessage = null;
        });
      case _SetupPhase.panicEntry:
        setState(() {
          _panicCandidate = sequence;
          _phase = _SetupPhase.panicConfirm;
          _errorMessage = null;
        });
      case _SetupPhase.panicConfirm:
        if (!_sequencesEqual(sequence, _panicCandidate!)) {
          setState(() {
            _panicCandidate = null;
            _phase = _SetupPhase.panicEntry;
            _errorMessage = l10n.vaultSetupMismatchError;
          });
          return;
        }
        if (_sequencesEqual(sequence, _revealSequence!)) {
          setState(() {
            _panicCandidate = null;
            _phase = _SetupPhase.panicEntry;
            _errorMessage = l10n.vaultSetupSameAsRevealError;
          });
          return;
        }
        setState(() {
          _panicSequence = _panicCandidate;
          _panicCandidate = null;
        });
        await _save();
      case _SetupPhase.done:
        break;
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final revealBytes = encodeKeySequence(
      _revealSequence!.map((k) => LogicalKeyboardKey(k)).toList(),
    );
    final panicBytes = encodeKeySequence(
      _panicSequence!.map((k) => LogicalKeyboardKey(k)).toList(),
    );

    await VaultProvisioning().setup(
      revealSequenceMaterial: revealBytes.toList(),
      panicSequenceMaterial: panicBytes.toList(),
    );

    if (!mounted) return;
    setState(() {
      _saving = false;
      _phase = _SetupPhase.done;
    });
  }

  String _instructionFor(AppLocalizations l10n) {
    switch (_phase) {
      case _SetupPhase.revealEntry:
        return l10n.vaultSetupRevealEntryInstruction(secretSequenceLength);
      case _SetupPhase.revealConfirm:
        return l10n.vaultSetupRevealConfirmInstruction;
      case _SetupPhase.panicEntry:
        return l10n.vaultSetupPanicEntryInstruction(secretSequenceLength);
      case _SetupPhase.panicConfirm:
        return l10n.vaultSetupPanicConfirmInstruction;
      case _SetupPhase.done:
        return l10n.vaultSetupDoneMessage;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.vaultSetupTitle),
        elevation: 0,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(
            padding: EdgeInsets.all(spacing.lg),
            child: _saving
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      SizedBox(height: spacing.md),
                      Text(l10n.vaultSetupSaving),
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Card(
                        elevation: 0,
                        color:
                            Theme.of(context).colorScheme.surfaceContainerLow,
                        shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(spacing.radiusLarge),
                          side: BorderSide(
                            color: Theme.of(context)
                                .colorScheme
                                .outlineVariant
                                .withAlpha(80),
                          ),
                        ),
                        child: Padding(
                          padding: EdgeInsets.all(spacing.lg),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _phase == _SetupPhase.done
                                    ? Icons.check_circle_outline
                                    : Icons.keyboard_outlined,
                                size: 48,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              SizedBox(height: spacing.md),
                              Text(
                                _instructionFor(l10n),
                                textAlign: TextAlign.center,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyLarge
                                    ?.copyWith(
                                      height: 1.4,
                                    ),
                              ),
                              if (_errorMessage != null) ...[
                                SizedBox(height: spacing.md),
                                Text(
                                  _errorMessage!,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.error,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      if (_phase == _SetupPhase.done) ...[
                        SizedBox(height: spacing.lg),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: Text(l10n.vaultSetupDoneAction),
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
