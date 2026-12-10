import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/tts/kokoro_model_manager.dart';
import '../../../domain/tts/tts_providers.dart';
import '../../../domain/tts/tts_settings.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../theme/app_spacing.dart';

/// Leitura em voz alta: voz do sistema (padrão) ou Kokoro (neural, offline,
/// baixado sob demanda — nunca no APK — com aviso de tamanho/rede).
class TtsSettingsScreen extends ConsumerWidget {
  const TtsSettingsScreen({super.key});

  Future<void> _download(
      BuildContext context, WidgetRef ref, TtsSettings s) async {
    final l10n = AppLocalizations.of(context)!;
    if (!s.kokoroAck) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.download_outlined),
          title: Text(l10n.ttsDownloadTitle),
          content: Text(l10n.ttsDownloadBody(KokoroModelManager.approxMb)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(l10n.actionCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(l10n.ttsDownloadAccept),
            ),
          ],
        ),
      );
      if (ok != true) return;
      await ref
          .read(ttsSettingsRepositoryProvider)
          .save(s.copyWith(kokoroAck: true));
    }
    await ref.read(kokoroDownloadProvider.notifier).start();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final theme = Theme.of(context);
    final s =
        ref.watch(ttsSettingsProvider).valueOrNull ?? TtsSettings.defaults;
    final repo = ref.read(ttsSettingsRepositoryProvider);
    final installed = ref.watch(kokoroInstalledProvider).valueOrNull ?? false;
    final progress = ref.watch(kokoroDownloadProvider);
    final error = ref.read(kokoroDownloadProvider.notifier).lastError;
    final controller = ref.read(ttsControllerProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTtsTitle)),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: EdgeInsets.all(spacing.md),
            children: [
              Text(l10n.ttsIntro, style: theme.textTheme.bodyMedium),
              SizedBox(height: spacing.md),
              RadioGroup<TtsEngineKind>(
                groupValue: s.engine,
                onChanged: (v) {
                  if (v != null) repo.save(s.copyWith(engine: v));
                },
                child: Column(
                  children: [
                    RadioListTile<TtsEngineKind>(
                      value: TtsEngineKind.system,
                      title: Text(l10n.ttsEngineSystem),
                      subtitle: Text(l10n.ttsEngineSystemHelp),
                    ),
                    RadioListTile<TtsEngineKind>(
                      value: TtsEngineKind.kokoro,
                      enabled: !kIsWeb,
                      title: Text(l10n.ttsEngineKokoro),
                      subtitle: Text(
                        kIsWeb ? l10n.ttsKokoroNoWeb : l10n.ttsEngineKokoroHelp,
                      ),
                    ),
                  ],
                ),
              ),
              if (!kIsWeb) ...[
                SizedBox(height: spacing.sm),
                Card(
                  child: Padding(
                    padding: EdgeInsets.all(spacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          installed
                              ? l10n.ttsModelInstalled
                              : l10n.ttsModelMissing,
                          style: theme.textTheme.titleSmall,
                        ),
                        if (progress != null) ...[
                          SizedBox(height: spacing.sm),
                          LinearProgressIndicator(value: progress),
                          Text('${(progress * 100).round()}%'),
                        ] else ...[
                          SizedBox(height: spacing.sm),
                          Wrap(
                            spacing: spacing.sm,
                            children: [
                              if (!installed)
                                FilledButton.icon(
                                  onPressed: () => _download(context, ref, s),
                                  icon: const Icon(Icons.download),
                                  label: Text(l10n.ttsDownload(
                                      KokoroModelManager.approxMb)),
                                )
                              else
                                OutlinedButton.icon(
                                  onPressed: () async {
                                    await ref
                                        .read(kokoroManagerProvider)
                                        .remove();
                                    ref.invalidate(kokoroInstalledProvider);
                                  },
                                  icon: const Icon(Icons.delete_outline),
                                  label: Text(l10n.ttsRemoveModel),
                                ),
                            ],
                          ),
                          if (error != null)
                            Padding(
                              padding: EdgeInsets.only(top: spacing.sm),
                              child: Text(
                                l10n.ttsDownloadFailed,
                                style:
                                    TextStyle(color: theme.colorScheme.error),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
                SizedBox(height: spacing.md),
                DropdownButtonFormField<int>(
                  initialValue: s.voiceSid,
                  decoration: InputDecoration(labelText: l10n.ttsVoice),
                  items: [
                    for (final v in KokoroModelManager.voices)
                      DropdownMenuItem(value: v.sid, child: Text(v.name)),
                  ],
                  onChanged: (v) {
                    if (v != null) repo.save(s.copyWith(voiceSid: v));
                  },
                ),
              ],
              SizedBox(height: spacing.md),
              Text(l10n.ttsSpeed(s.speed.toStringAsFixed(2)),
                  style: theme.textTheme.titleSmall),
              Slider(
                value: s.speed,
                min: TtsSettings.minSpeed,
                max: TtsSettings.maxSpeed,
                divisions: 9,
                onChanged: (v) => repo.save(s.copyWith(speed: v)),
              ),
              SizedBox(height: spacing.sm),
              OutlinedButton.icon(
                onPressed: () => controller.play(
                  title: l10n.settingsTtsTitle,
                  text: l10n.ttsSampleText,
                ),
                icon: const Icon(Icons.record_voice_over_outlined),
                label: Text(l10n.ttsTest),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
