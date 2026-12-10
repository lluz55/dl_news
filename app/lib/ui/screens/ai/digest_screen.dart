import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../data/local/llm_notes_repository.dart';
import '../../../domain/llm/llm_providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/safe_markdown_body.dart';
import '../../widgets/tts_mini_player.dart';
import '../../../domain/tts/sentences.dart';
import '../../../domain/tts/tts_providers.dart';

String briefingKindLabel(String kind, AppLocalizations l10n) => switch (kind) {
      'daily' => l10n.digestKindDaily,
      'weekly' => l10n.digestKindWeekly,
      'morning' => l10n.digestKindMorning,
      _ => l10n.digestKindEvening,
    };

/// Digests diários/semanais e briefings das edições, gerados pela LLM
/// (opt-in). Gerar agora ou automático (Configurações → Resumo por IA).
class DigestScreen extends ConsumerStatefulWidget {
  const DigestScreen({super.key});

  @override
  ConsumerState<DigestScreen> createState() => _DigestScreenState();
}

class _DigestScreenState extends ConsumerState<DigestScreen> {
  bool _busy = false;

  Future<void> _generate(DigestPeriod period) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final b = await ref.read(digestServiceProvider).generate(period);
      if (b == null) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.digestNeedAi)));
      }
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.digestFailed)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final locale = Localizations.localeOf(context).toString();
    final briefings =
        ref.watch(briefingsProvider).valueOrNull ?? const <Briefing>[];

    return Scaffold(
      bottomNavigationBar: const TtsMiniPlayer(),
      appBar: AppBar(title: Text(l10n.digestTitle)),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: EdgeInsets.all(spacing.md),
            children: [
              Wrap(
                spacing: spacing.sm,
                runSpacing: spacing.sm,
                children: [
                  FilledButton.icon(
                    onPressed:
                        _busy ? null : () => _generate(DigestPeriod.daily),
                    icon: _busy
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.today_outlined),
                    label: Text(l10n.digestGenerateDaily),
                  ),
                  OutlinedButton.icon(
                    onPressed:
                        _busy ? null : () => _generate(DigestPeriod.weekly),
                    icon: const Icon(Icons.date_range_outlined),
                    label: Text(l10n.digestGenerateWeekly),
                  ),
                ],
              ),
              SizedBox(height: spacing.md),
              if (briefings.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: spacing.lg),
                  child: Text(l10n.digestEmpty, textAlign: TextAlign.center),
                ),
              for (final b in briefings)
                Card(
                  key: ValueKey(b.id),
                  child: Padding(
                    padding: EdgeInsets.all(spacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${briefingKindLabel(b.kind, l10n)} · '
                                '${DateFormat.yMMMd(locale).add_Hm().format(b.editionAt)}',
                                style: Theme.of(context).textTheme.labelMedium,
                              ),
                            ),
                            IconButton(
                              tooltip: l10n.ttsListen,
                              icon: const Icon(Icons.headphones_outlined),
                              onPressed: () =>
                                  ref.read(ttsControllerProvider.notifier).play(
                                        title: briefingKindLabel(b.kind, l10n),
                                        text: stripMarkdown(b.text),
                                      ),
                            ),
                          ],
                        ),
                        SizedBox(height: spacing.sm),
                        SafeMarkdownBody(data: b.text, selectable: true),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
