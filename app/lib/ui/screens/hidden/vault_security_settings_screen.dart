import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/chat/chat_providers.dart';
import '../../../domain/chat/vault_lock_settings.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../theme/app_spacing.dart';
import 'device_sync_export_screen.dart';
import 'device_sync_import_screen.dart';

/// Configuração de auto-bloqueio do modo seguro — só alcançável de dentro
/// do baú já desbloqueado (ícone em `ConversationsScreen`), nunca por rota do
/// `go_router` do disfarce.
class VaultSecuritySettingsScreen extends ConsumerWidget {
  const VaultSecuritySettingsScreen({super.key});

  static const _timeoutOptions = <Duration>[
    Duration(seconds: 5),
    Duration(seconds: 10),
    Duration(seconds: 15),
    Duration(seconds: 45),
    Duration(seconds: 60),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final settings = ref.watch(vaultLockSettingsProvider).asData?.value ??
        VaultLockSettings.defaults;
    final repository = ref.read(vaultLockSettingsRepositoryProvider);
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.hiddenSecuritySettingsTitle),
        elevation: 0,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: ListView(
            padding: EdgeInsets.all(spacing.md),
            children: [
              // Lock Mode Selection Cards wrapped in RadioGroup
              RadioGroup<VaultLockMode>(
                groupValue: settings.mode,
                onChanged: (mode) => repository.setMode(mode!),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildLockModeCard(
                      context,
                      title: l10n.hiddenSecurityModeInactivity,
                      subtitle: l10n.hiddenSecurityModeInactivityDescription,
                      value: VaultLockMode.inactivity,
                      selected: settings.mode == VaultLockMode.inactivity,
                      icon: Icons.timer_outlined,
                      onTap: () => repository.setMode(VaultLockMode.inactivity),
                    ),
                    SizedBox(height: spacing.md),
                    _buildLockModeCard(
                      context,
                      title: l10n.hiddenSecurityModeContinuous,
                      subtitle: l10n.hiddenSecurityModeContinuousDescription,
                      value: VaultLockMode.continuous,
                      selected: settings.mode == VaultLockMode.continuous,
                      icon: Icons.lock_clock_outlined,
                      onTap: () => repository.setMode(VaultLockMode.continuous),
                    ),
                  ],
                ),
              ),
              SizedBox(height: spacing.lg),

              // Timeout Card
              Card(
                elevation: 0,
                color: colorScheme.surfaceContainerLow,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(spacing.radius),
                  side: BorderSide(
                    color: colorScheme.outlineVariant.withAlpha(80),
                  ),
                ),
                child: Padding(
                  padding: EdgeInsets.all(spacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.hiddenSecurityTimeoutLabel,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      SizedBox(height: spacing.md),
                      Consumer(
                        builder: (context, ref, child) {
                          final timeout = ref
                              .watch(vaultLockSettingsProvider)
                              .asData
                              ?.value
                              .timeout;
                          return DropdownButtonFormField<Duration>(
                            // initialValue só vale na criação: a key recria o
                            // campo quando o timeout muda por fora (ex.: sync).
                            key: ValueKey(timeout),
                            decoration: InputDecoration(
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: spacing.md,
                                vertical: spacing.xs,
                              ),
                              filled: true,
                              fillColor: colorScheme.surfaceContainerHighest,
                              border: OutlineInputBorder(
                                borderRadius:
                                    BorderRadius.circular(spacing.radius),
                                borderSide: BorderSide.none,
                              ),
                            ),
                            initialValue: _timeoutOptions.contains(timeout)
                                ? timeout
                                : _timeoutOptions.first,
                            items: [
                              for (final duration in _timeoutOptions)
                                DropdownMenuItem(
                                  value: duration,
                                  child: Text(_formatDuration(l10n, duration)),
                                ),
                            ],
                            onChanged: (duration) =>
                                repository.setTimeout(duration!),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(height: spacing.lg),

              // Aggressive Lock Card
              Card(
                elevation: 0,
                color: colorScheme.surfaceContainerLow,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(spacing.radius),
                  side: BorderSide(
                    color: colorScheme.outlineVariant.withAlpha(80),
                  ),
                ),
                child: Padding(
                  padding: EdgeInsets.all(spacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.hiddenSecurityAggressiveLockLabel,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      SizedBox(height: spacing.xs),
                      Text(
                        l10n.hiddenSecurityAggressiveLockDescription,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              height: 1.3,
                            ),
                      ),
                      SizedBox(height: spacing.md),
                      SwitchListTile(
                        value: settings.aggressiveLock,
                        onChanged: repository.setAggressiveLock,
                        title: const SizedBox.shrink(),
                        subtitle: const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(height: spacing.lg),

              // Device Sync Card
              Card(
                elevation: 0,
                color: colorScheme.surfaceContainerLow,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(spacing.radius),
                  side: BorderSide(
                    color: colorScheme.outlineVariant.withAlpha(80),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        spacing.md,
                        spacing.md,
                        spacing.md,
                        spacing.xs,
                      ),
                      child: Text(
                        l10n.hiddenDeviceSyncTitle,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                    ),
                    ListTile(
                      leading: const Icon(Icons.qr_code_outlined),
                      title: Text(l10n.hiddenDeviceSyncExportTile),
                      subtitle: Text(l10n.hiddenDeviceSyncExportSubtitle),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (context) => const DeviceSyncExportScreen(),
                        ),
                      ),
                    ),
                    const Divider(height: 1, indent: 16, endIndent: 16),
                    ListTile(
                      leading: const Icon(Icons.qr_code_scanner_outlined),
                      title: Text(l10n.hiddenDeviceSyncImportTile),
                      subtitle: Text(l10n.hiddenDeviceSyncImportSubtitle),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (context) => const DeviceSyncImportScreen(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLockModeCard(
    BuildContext context, {
    required String title,
    required String subtitle,
    required VaultLockMode value,
    required bool selected,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    final spacing = context.spacing;
    final colorScheme = Theme.of(context).colorScheme;

    return Card(
      elevation: 0,
      color: selected
          ? colorScheme.primaryContainer.withAlpha(50)
          : colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(spacing.radius),
        side: BorderSide(
          color: selected
              ? colorScheme.primary
              : colorScheme.outlineVariant.withAlpha(80),
          width: selected ? 2 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(spacing.radius),
        child: Padding(
          padding: EdgeInsets.all(spacing.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                icon,
                color: selected
                    ? colorScheme.primary
                    : colorScheme.onSurfaceVariant,
              ),
              SizedBox(width: spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: selected
                                ? colorScheme.primary
                                : colorScheme.onSurface,
                          ),
                    ),
                    SizedBox(height: spacing.xs),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            height: 1.3,
                          ),
                    ),
                  ],
                ),
              ),
              Radio<VaultLockMode>(
                value: value,
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDuration(AppLocalizations l10n, Duration duration) {
    if (duration.inSeconds >= 120) {
      return l10n.hiddenSecurityTimeoutMinutes(duration.inMinutes);
    }
    return l10n.hiddenSecurityTimeoutSeconds(duration.inSeconds);
  }
}
