import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/stats/reading_stats.dart';
import '../../../domain/stats/stats_providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../theme/app_spacing.dart';
import '../search/search_screen.dart' show searchSourceIcon, searchSourceLabel;

String formatDuration(Duration d, AppLocalizations l10n) {
  if (d.inMinutes < 1) return l10n.statsDurationSeconds(d.inSeconds);
  if (d.inHours < 1) return l10n.statsDurationMinutes(d.inMinutes);
  return l10n.statsDurationHours(d.inHours, d.inMinutes % 60);
}

/// Estatísticas pessoais de leitura — calculadas só de eventos locais.
class StatsScreen extends ConsumerWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final summary = ref.watch(readingSummaryProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.statsTitle),
        actions: [
          IconButton(
            tooltip: l10n.statsClear,
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text(l10n.statsClear),
                  content: Text(l10n.statsClearConfirm),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: Text(l10n.actionCancel),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      child: Text(l10n.statsClear),
                    ),
                  ],
                ),
              );
              if (ok == true) {
                await ref.read(readEventsRepositoryProvider)?.clear();
                ref.invalidate(readingSummaryProvider);
              }
            },
          ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: summary.when(
            data: (s) => s.isEmpty
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.all(spacing.lg),
                      child: Text(l10n.statsEmpty, textAlign: TextAlign.center),
                    ),
                  )
                : _Body(summary: s),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text(l10n.feedError('$e'))),
          ),
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.summary});

  final ReadingSummary summary;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final theme = Theme.of(context);
    final maxLabel = summary.byLabel.isEmpty
        ? 1
        : summary.byLabel.first.total.inSeconds.clamp(1, 1 << 30);

    return ListView(
      padding: EdgeInsets.all(spacing.md),
      children: [
        Wrap(
          spacing: spacing.md,
          runSpacing: spacing.md,
          children: [
            _Metric(l10n.statsToday, formatDuration(summary.today, l10n)),
            _Metric(l10n.stats7Days, formatDuration(summary.last7Days, l10n)),
            _Metric(l10n.stats30Days, formatDuration(summary.last30Days, l10n)),
            _Metric(l10n.statsItemsRead, '${summary.itemsRead30Days}'),
            _Metric(l10n.statsStreak, l10n.statsStreakDays(summary.streakDays)),
          ],
        ),
        SizedBox(height: spacing.lg),
        Text(l10n.statsBySource, style: theme.textTheme.titleMedium),
        SizedBox(height: spacing.sm),
        for (final e in summary.bySource.entries)
          ListTile(
            dense: true,
            leading: Icon(searchSourceIcon(e.key)),
            title: Text(searchSourceLabel(e.key, l10n)),
            trailing: Text(formatDuration(e.value, l10n)),
          ),
        SizedBox(height: spacing.lg),
        Text(l10n.statsTopSources, style: theme.textTheme.titleMedium),
        SizedBox(height: spacing.sm),
        for (final l in summary.byLabel)
          Padding(
            padding: EdgeInsets.symmetric(vertical: spacing.xs),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                        child: Text(l.label, overflow: TextOverflow.ellipsis)),
                    Text(formatDuration(l.total, l10n),
                        style: theme.textTheme.labelMedium),
                  ],
                ),
                SizedBox(height: spacing.xs),
                LinearProgressIndicator(value: l.total.inSeconds / maxLabel),
              ],
            ),
          ),
        SizedBox(height: spacing.lg),
        Text(
          l10n.statsPrivacyNote,
          style: theme.textTheme.bodySmall
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final theme = Theme.of(context);
    return SizedBox(
      width: 150,
      child: Card(
        child: Padding(
          padding: EdgeInsets.all(spacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: theme.textTheme.titleLarge),
              Text(label, style: theme.textTheme.labelMedium),
            ],
          ),
        ),
      ),
    );
  }
}
