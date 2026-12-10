import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/tts/tts_controller.dart';
import '../../domain/tts/tts_providers.dart';
import '../../l10n/gen/app_localizations.dart';
import '../theme/app_spacing.dart';

/// Controles da leitura em voz alta (aparece só enquanto há leitura ativa).
class TtsMiniPlayer extends ConsumerWidget {
  const TtsMiniPlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(ttsControllerProvider);
    final c = ref.read(ttsControllerProvider.notifier);
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    if (!s.isActive && s.error == null) return const SizedBox.shrink();
    final spacing = context.spacing;

    return Material(
      color: theme.colorScheme.secondaryContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.symmetric(
              horizontal: spacing.md, vertical: spacing.xs),
          child: s.error != null
              ? Row(children: [
                  Expanded(child: Text(l10n.ttsError)),
                  IconButton(
                    tooltip: l10n.ttsStop,
                    icon: const Icon(Icons.close),
                    onPressed: c.stop,
                  ),
                ])
              : Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.title ?? '',
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                          LinearProgressIndicator(
                            value:
                                s.total == 0 ? null : (s.index + 1) / s.total,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.ttsPrevious,
                      icon: const Icon(Icons.skip_previous),
                      onPressed: () => c.skip(-1),
                    ),
                    IconButton.filled(
                      tooltip: s.status == TtsStatus.paused
                          ? l10n.ttsResume
                          : l10n.ttsPause,
                      icon: s.status == TtsStatus.loading
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(s.status == TtsStatus.paused
                              ? Icons.play_arrow
                              : Icons.pause),
                      onPressed:
                          s.status == TtsStatus.paused ? c.resume : c.pause,
                    ),
                    IconButton(
                      tooltip: l10n.ttsNext,
                      icon: const Icon(Icons.skip_next),
                      onPressed: () => c.skip(1),
                    ),
                    IconButton(
                      tooltip: l10n.ttsStop,
                      icon: const Icon(Icons.stop),
                      onPressed: c.stop,
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
