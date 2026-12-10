import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';

import '../../data/providers.dart';
import '../../domain/feed_source_settings.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../ui/theme/app_category_colors.dart';
import '../../ui/theme/components/app_radio_group.dart';
import '../onboarding_notifier.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  FeedSource _selected = FeedSource.hn;
  ThemeMode _selectedTheme = ThemeMode.system;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 48),
                    Icon(
                      Icons.article_outlined,
                      size: 80,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(height: 24),
                    Text(
                      l10n.onboardingTitle,
                      style:
                          Theme.of(context).textTheme.headlineMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      l10n.onboardingSubtitle,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 32),
                    Text(
                      l10n.onboardingChooseSource,
                      style: Theme.of(context).textTheme.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    _SourceCard(
                      icon: Icons.terminal_outlined,
                      title: 'Hacker News',
                      subtitle: l10n.onboardingHNSubtitle,
                      color: context.categoryColors.hn,
                      selected: _selected == FeedSource.hn,
                      onTap: () => setState(() => _selected = FeedSource.hn),
                    ),
                    const SizedBox(height: 12),
                    _SourceCard(
                      icon: Icons.forum_outlined,
                      title: 'TabNews',
                      subtitle: l10n.onboardingTabNewsSubtitle,
                      color: context.categoryColors.tabnews,
                      selected: _selected == FeedSource.tabnews,
                      onTap: () =>
                          setState(() => _selected = FeedSource.tabnews),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      l10n.onboardingChooseTheme,
                      style: Theme.of(context).textTheme.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.onboardingThemeSubtitle,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    AppRadioGroup<ThemeMode>(
                      value: _selectedTheme,
                      onChanged: (m) => setState(() => _selectedTheme = m),
                      options: [
                        AppRadioOption(
                          value: ThemeMode.system,
                          icon: Icons.brightness_auto_outlined,
                          label: l10n.onboardingThemeSystem,
                        ),
                        AppRadioOption(
                          value: ThemeMode.light,
                          icon: Icons.light_mode_outlined,
                          label: l10n.onboardingThemeLight,
                        ),
                        AppRadioOption(
                          value: ThemeMode.dark,
                          icon: Icons.dark_mode_outlined,
                          label: l10n.onboardingThemeDark,
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
              child: FilledButton(
                onPressed: () async {
                  final repo = ref.read(feedSourceRepositoryProvider);
                  await repo.setFeedSource(_selected);
                  await repo.completeOnboarding();
                  await ref
                      .read(themeSettingsRepositoryProvider)
                      .setThemeMode(_selectedTheme);
                  onboardingNotifier.value = true;
                  if (context.mounted) context.go('/stories');
                },
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  textStyle: Theme.of(context).textTheme.titleMedium,
                ),
                child: Text(l10n.onboardingStart),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SourceCard extends StatelessWidget {
  const _SourceCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final CategoryColor color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: selected
              ? color.color
              : Theme.of(context).colorScheme.outlineVariant,
          width: selected ? 2 : 1,
        ),
        gradient: selected
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [color.soft, color.soft.withAlpha(40)],
              )
            : null,
        color: selected ? null : Theme.of(context).colorScheme.surfaceContainer,
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.soft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, size: 24, color: color.onSoft),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
              if (selected) Icon(Icons.check_circle, color: color.color),
            ],
          ),
        ),
      ),
    );
  }
}
