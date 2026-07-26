import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../sync/nostr/relay_probe.dart';
import '../../theme/app_spacing.dart';
import '../../theme/components/app_text_field.dart';
import '../../theme/app_status_colors.dart';

/// Gerência de relays (SPEC §7.3): lista com status de conexão, teste sob
/// demanda e informações NIP-11 — substitui o diálogo de texto plano que
/// existia antes em `SettingsScreen`. A lista em si continua vindo de
/// [relaysProvider]/[RelaySettingsRepository] (mesmo store CRDT); status de
/// conexão e info NIP-11 são só estado efêmero desta tela, nunca
/// persistidos (não fazem parte do domínio sincronizado).
class RelaysScreen extends ConsumerStatefulWidget {
  const RelaysScreen({super.key});

  @override
  ConsumerState<RelaysScreen> createState() => _RelaysScreenState();
}

class _RelaysScreenState extends ConsumerState<RelaysScreen> {
  final _probe = RelayProbe();
  final _results = <String, RelayProbeResult>{};
  final _infos = <String, RelayInfo?>{};
  final _expanded = <String>{};

  Future<void> _test(String url) async {
    setState(() => _results[url] = RelayProbeResult.checking);
    final result = await _probe.testConnection(url);
    if (!mounted) return;
    setState(() => _results[url] = result);
  }

  Future<void> _testAll(List<String> urls) async {
    for (final url in urls) {
      setState(() => _results[url] = RelayProbeResult.checking);
    }
    final futures = urls.map((url) async {
      final result = await _probe.testConnection(url);
      if (mounted) setState(() => _results[url] = result);
    });
    await Future.wait(futures);
  }

  Future<void> _loadInfo(String url) async {
    if (_infos.containsKey(url)) return;
    final info = await _probe.fetchInfo(url);
    if (!mounted) return;
    setState(() => _infos[url] = info);
  }

  void _toggleExpanded(String url) {
    setState(() {
      if (!_expanded.add(url)) {
        _expanded.remove(url);
        return;
      }
    });
    if (_expanded.contains(url)) unawaited(_loadInfo(url));
  }

  Future<void> _remove(String url, List<String> current) {
    final updated = current.where((u) => u != url).toList(growable: false);
    return ref.read(relaySettingsRepositoryProvider).setRelays(updated);
  }

  Future<void> _showAddDialog(List<String> current) async {
    final l10n = AppLocalizations.of(context)!;
    final controller = TextEditingController();
    String? error;

    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(l10n.relaysAddDialogTitle),
          content: AppTextField(
            controller: controller,
            autofocus: true,
            hint: l10n.relaysAddDialogHint,
            errorText: error,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(l10n.actionCancel),
            ),
            FilledButton(
              onPressed: () {
                final url = controller.text.trim();
                final uri = Uri.tryParse(url);
                if (uri == null || !{'ws', 'wss'}.contains(uri.scheme)) {
                  setDialogState(() => error = l10n.relaysInvalidUrl);
                  return;
                }
                if (current.contains(url)) {
                  setDialogState(() => error = l10n.relaysDuplicateUrl);
                  return;
                }
                Navigator.of(dialogContext).pop(url);
              },
              child: Text(l10n.actionSave),
            ),
          ],
        ),
      ),
    );

    if (result == null) return;
    await ref.read(relaySettingsRepositoryProvider).setRelays([
      ...current,
      result,
    ]);
    unawaited(_test(result));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final relaysAsync = ref.watch(relaysProvider);
    final relays = relaysAsync.asData?.value;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.relaysScreenTitle),
        actions: [
          if (relays != null && relays.length > 1)
            IconButton(
              tooltip: l10n.relaysTestAllAction,
              icon: const Icon(Icons.play_arrow),
              onPressed: () => _testAll(relays),
            ),
        ],
      ),
      body: relaysAsync.when(
        data: (relays) {
          if (relays.isEmpty) {
            return Center(
              child: Padding(
                padding: EdgeInsets.all(spacing.lg),
                child: Text(l10n.relaysEmptyState, textAlign: TextAlign.center),
              ),
            );
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView.separated(
                padding: EdgeInsets.all(spacing.md),
                itemCount: relays.length,
                separatorBuilder: (context, index) =>
                    SizedBox(height: spacing.sm),
                itemBuilder: (context, index) {
                  final url = relays[index];
                  return _RelayCard(
                    url: url,
                    result: _results[url],
                    info: _infos[url],
                    infoLoading:
                        _expanded.contains(url) && !_infos.containsKey(url),
                    expanded: _expanded.contains(url),
                    onTest: () => _test(url),
                    onToggleExpanded: () => _toggleExpanded(url),
                    onRemove: () => _remove(url, relays),
                  );
                },
              ),
            ),
          );
        },
        error: (error, stack) => Center(child: Text('$error')),
        loading: () => const Center(child: CircularProgressIndicator()),
      ),
      floatingActionButton: relays == null
          ? null
          : FloatingActionButton(
              tooltip: l10n.relaysAddTooltip,
              onPressed: () => _showAddDialog(relays),
              child: const Icon(Icons.add),
            ),
    );
  }
}

enum _RelayAction { test, remove }

class _RelayCard extends StatelessWidget {
  const _RelayCard({
    required this.url,
    required this.result,
    required this.info,
    required this.infoLoading,
    required this.expanded,
    required this.onTest,
    required this.onToggleExpanded,
    required this.onRemove,
  });

  final String url;
  final RelayProbeResult? result;
  final RelayInfo? info;
  final bool infoLoading;
  final bool expanded;
  final VoidCallback onTest;
  final VoidCallback onToggleExpanded;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;

    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: _StatusDot(status: result?.status),
            title: Text(url, style: const TextStyle(fontFamily: 'monospace')),
            subtitle: Text(_statusLabel(l10n)),
            trailing: PopupMenuButton<_RelayAction>(
              onSelected: (action) => switch (action) {
                _RelayAction.test => onTest(),
                _RelayAction.remove => onRemove(),
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: _RelayAction.test,
                  child: Text(l10n.relaysTestAction),
                ),
                PopupMenuItem(
                  value: _RelayAction.remove,
                  child: Text(l10n.relaysRemoveAction),
                ),
              ],
            ),
            onTap: onToggleExpanded,
          ),
          if (expanded)
            Padding(
              padding: EdgeInsets.fromLTRB(
                spacing.md,
                0,
                spacing.md,
                spacing.md,
              ),
              child: infoLoading
                  ? const LinearProgressIndicator()
                  : _RelayInfoPanel(info: info),
            ),
        ],
      ),
    );
  }

  String _statusLabel(AppLocalizations l10n) {
    final status = result;
    if (status == null) return l10n.relaysStatusUntested;
    switch (status.status) {
      case RelayProbeStatus.checking:
        return l10n.relaysStatusChecking;
      case RelayProbeStatus.ok:
        return l10n.relaysStatusOk(status.latency!.inMilliseconds);
      case RelayProbeStatus.error:
        return l10n.relaysStatusError(status.errorMessage ?? '');
    }
  }
}

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.status});

  final RelayProbeStatus? status;

  @override
  Widget build(BuildContext context) {
    if (status == RelayProbeStatus.checking) {
      return const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    final color = switch (status) {
      RelayProbeStatus.ok => context.statusColors.success,
      RelayProbeStatus.error => context.statusColors.danger,
      _ => Theme.of(context).colorScheme.outline,
    };
    return Container(
      width: 12,
      height: 12,
      margin: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class _RelayInfoPanel extends StatelessWidget {
  const _RelayInfoPanel({required this.info});

  final RelayInfo? info;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final relayInfo = info;
    if (relayInfo == null) {
      return Text(
        l10n.relaysInfoUnavailable,
        style: Theme.of(context).textTheme.bodySmall,
      );
    }

    final software = [
      relayInfo.software,
      relayInfo.version,
    ].whereType<String>().join(' ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (relayInfo.name != null)
          Text(relayInfo.name!, style: Theme.of(context).textTheme.titleSmall),
        if (relayInfo.description != null) Text(relayInfo.description!),
        if (software.isNotEmpty)
          Text(software, style: Theme.of(context).textTheme.bodySmall),
        if (relayInfo.supportedNips.isNotEmpty)
          Text(
            l10n.relaysInfoSupportedNips(relayInfo.supportedNips.join(', ')),
          ),
      ],
    );
  }
}
