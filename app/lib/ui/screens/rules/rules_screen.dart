import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../domain/rules/feed_rule.dart';
import '../../../domain/rules/rules_providers.dart';
import '../../../domain/search/search_hit.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../theme/app_spacing.dart';
import '../../theme/components/app_switch.dart';
import '../../theme/components/app_text_field.dart';
import '../search/search_screen.dart' show searchSourceLabel;

String ruleKindLabel(FeedRuleKind k, AppLocalizations l10n) => switch (k) {
      FeedRuleKind.mute => l10n.rulesKindMute,
      FeedRuleKind.highlight => l10n.rulesKindHighlight,
      FeedRuleKind.minScore => l10n.rulesKindMinScore,
    };

IconData ruleKindIcon(FeedRuleKind k) => switch (k) {
      FeedRuleKind.mute => Icons.visibility_off_outlined,
      FeedRuleKind.highlight => Icons.highlight_outlined,
      FeedRuleKind.minScore => Icons.trending_up,
    };

/// Gerência das regras de filtro (silenciar / destacar / score mínimo).
class RulesScreen extends ConsumerWidget {
  const RulesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final rules = ref.watch(feedRulesProvider).valueOrNull ?? const [];
    final repo = ref.read(feedRulesRepositoryProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsRulesTitle)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showDialog<void>(
          context: context,
          builder: (_) => _AddRuleDialog(onSave: repo.upsert),
        ),
        icon: const Icon(Icons.add),
        label: Text(l10n.rulesAdd),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: rules.isEmpty
              ? Center(
                  child: Padding(
                    padding: EdgeInsets.all(spacing.lg),
                    child: Text(l10n.rulesEmpty, textAlign: TextAlign.center),
                  ),
                )
              : ListView.builder(
                  padding: EdgeInsets.only(bottom: spacing.xl * 3),
                  itemCount: rules.length,
                  itemBuilder: (context, i) {
                    final r = rules[i];
                    return ListTile(
                      key: ValueKey(r.id),
                      leading: Icon(ruleKindIcon(r.kind)),
                      title: Text(r.pattern),
                      subtitle: Text([
                        ruleKindLabel(r.kind, l10n),
                        r.source == null
                            ? l10n.rulesAllSources
                            : searchSourceLabel(r.source!, l10n),
                      ].join(' · ')),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppSwitch(
                            value: r.enabled,
                            onChanged: (v) => repo.setEnabled(r.id, v),
                          ),
                          IconButton(
                            tooltip: l10n.rulesDelete,
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => repo.delete(r.id),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}

class _AddRuleDialog extends StatefulWidget {
  const _AddRuleDialog({required this.onSave});

  final Future<void> Function(FeedRule) onSave;

  @override
  State<_AddRuleDialog> createState() => _AddRuleDialogState();
}

class _AddRuleDialogState extends State<_AddRuleDialog> {
  final _pattern = TextEditingController();
  FeedRuleKind _kind = FeedRuleKind.mute;
  SearchSource? _source;

  @override
  void dispose() {
    _pattern.dispose();
    super.dispose();
  }

  bool get _valid {
    final t = _pattern.text.trim();
    if (t.isEmpty) return false;
    return _kind != FeedRuleKind.minScore || int.tryParse(t) != null;
  }

  Future<void> _save() async {
    if (!_valid) return;
    await widget.onSave(FeedRule(
      id: const Uuid().v4(),
      kind: _kind,
      source: _source,
      pattern: _pattern.text.trim(),
    ));
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    return AlertDialog(
      title: Text(l10n.rulesAdd),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SegmentedButton<FeedRuleKind>(
                showSelectedIcon: false,
                segments: [
                  for (final k in FeedRuleKind.values)
                    ButtonSegment(
                      value: k,
                      icon: Icon(ruleKindIcon(k)),
                      label: Text(ruleKindLabel(k, l10n)),
                    ),
                ],
                selected: {_kind},
                onSelectionChanged: (s) => setState(() => _kind = s.first),
              ),
              SizedBox(height: spacing.md),
              DropdownButtonFormField<SearchSource?>(
                initialValue: _source,
                decoration: InputDecoration(labelText: l10n.rulesSource),
                items: [
                  DropdownMenuItem(
                    value: null,
                    child: Text(l10n.rulesAllSources),
                  ),
                  for (final s in SearchSource.values)
                    DropdownMenuItem(
                      value: s,
                      child: Text(searchSourceLabel(s, l10n)),
                    ),
                ],
                onChanged: (v) => setState(() => _source = v),
              ),
              SizedBox(height: spacing.md),
              AppTextField(
                controller: _pattern,
                autofocus: true,
                label: _kind == FeedRuleKind.minScore
                    ? l10n.rulesMinScoreLabel
                    : l10n.rulesPatternLabel,
                helperText: _kind == FeedRuleKind.minScore
                    ? l10n.rulesMinScoreHelp
                    : null,
                keyboardType: _kind == FeedRuleKind.minScore
                    ? TextInputType.number
                    : TextInputType.text,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _save(),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed: _valid ? _save : null,
          child: Text(l10n.rulesSave),
        ),
      ],
    );
  }
}
