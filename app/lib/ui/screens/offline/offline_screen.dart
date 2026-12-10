import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/offline/offline_providers.dart';
import '../../../domain/offline/offline_settings.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../theme/app_spacing.dart';

String formatBytes(int bytes) {
  const mb = 1024 * 1024;
  if (bytes < mb) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / mb).toStringAsFixed(1)} MB';
}

/// Configurações do cache offline: orçamento de disco, rede, espaço usado.
class OfflineScreen extends ConsumerWidget {
  const OfflineScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final theme = Theme.of(context);
    final settings = ref.watch(offlineSettingsProvider).valueOrNull ??
        OfflineSettings.defaults;
    final repo = ref.read(offlineSettingsRepositoryProvider);
    final usage = ref.watch(offlineUsageProvider).valueOrNull ?? 0;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsOfflineTitle)),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: EdgeInsets.all(spacing.md),
            children: [
              Text(l10n.offlineIntro, style: theme.textTheme.bodyMedium),
              SizedBox(height: spacing.lg),
              Text(l10n.offlineBudget(settings.budgetMb),
                  style: theme.textTheme.titleMedium),
              Slider(
                value: settings.budgetMb.toDouble(),
                min: OfflineSettings.minBudgetMb.toDouble(),
                max: OfflineSettings.maxBudgetMb.toDouble(),
                divisions: 39,
                label: '${settings.budgetMb} MB',
                onChanged: (v) => repo.setBudgetMb(v.round()),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.offlineUnmeteredOnly),
                subtitle: Text(l10n.offlineUnmeteredOnlyHelp),
                value: settings.unmeteredOnly,
                onChanged: repo.setUnmeteredOnly,
              ),
              SizedBox(height: spacing.md),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.offlineUsage(formatBytes(usage))),
                trailing: OutlinedButton.icon(
                  icon: const Icon(Icons.delete_outline),
                  label: Text(l10n.offlineClear),
                  onPressed: usage == 0
                      ? null
                      : () async {
                          await ref.read(offlineCacheProvider)?.clearImages();
                          ref.invalidate(offlineUsageProvider);
                        },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
