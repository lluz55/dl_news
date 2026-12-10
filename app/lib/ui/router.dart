import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../l10n/gen/app_localizations.dart';
import '../sync/providers.dart' as sync_providers;
import 'nav/adaptive_scaffold.dart';
import 'onboarding_notifier.dart';
import 'screens/favorites_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/relays/relays_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/ai/ai_settings_screen.dart';
import 'screens/ai/digest_screen.dart';
import 'screens/collections/collections_ui.dart';
import 'screens/feeds/feeds_screen.dart';
import 'screens/offline/offline_screen.dart';
import 'screens/rules/rules_screen.dart';
import 'screens/stats/stats_screen.dart';
import 'screens/tts/tts_settings_screen.dart';
import 'widgets/read_tracking_scope.dart';
import '../domain/search/search_hit.dart';
import 'screens/rss/rss_article_screen.dart';
import 'screens/search/search_screen.dart';
import 'screens/stories_screen.dart';
import 'screens/story_detail_screen.dart';
import 'screens/tabnews/tabnews_post_detail_screen.dart';

final appRouter = GoRouter(
  initialLocation: '/stories',
  refreshListenable: onboardingNotifier,
  redirect: (context, state) {
    if (!onboardingNotifier.value && state.matchedLocation != '/onboarding') {
      return '/onboarding';
    }
    return null;
  },
  routes: [
    GoRoute(
      path: '/onboarding',
      builder: (context, state) => const OnboardingScreen(),
    ),
    GoRoute(
      path: '/tabnews/:username/:slug',
      redirect: (context, state) =>
          '/stories/tabnews/${state.pathParameters['username']}/${state.pathParameters['slug']}',
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        final l10n = AppLocalizations.of(context)!;
        return Consumer(
          builder: (context, ref, _) {
            final badge = ref.watch(sync_providers.devUpdateBadgeProvider);
            return AdaptiveScaffold(
              navigationShell: navigationShell,
              destinations: [
                AdaptiveDestination(
                  icon: Icons.article_outlined,
                  selectedIcon: Icons.article,
                  label: l10n.navStories,
                ),
                AdaptiveDestination(
                  icon: Icons.star_border,
                  selectedIcon: Icons.star,
                  label: l10n.navFavorites,
                ),
                AdaptiveDestination(
                  icon: Icons.settings_outlined,
                  selectedIcon: Icons.settings,
                  label: l10n.navSettings,
                  badge: badge,
                ),
              ],
            );
          },
        );
      },
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/stories',
              builder: (context, state) => const StoriesScreen(),
              routes: [
                GoRoute(
                  path: 'rss',
                  builder: (context, state) => RssArticleScreen(
                    articleId: state.uri.queryParameters['id'] ?? '',
                  ),
                ),
                GoRoute(
                  path: 'search',
                  builder: (context, state) => SearchScreen(
                    initialQuery: state.uri.queryParameters['q'] ?? '',
                  ),
                ),
                GoRoute(
                  path: ':id',
                  builder: (context, state) => ReadTrackingScope(
                    source: SearchSource.hn,
                    itemId: state.pathParameters['id']!,
                    label: 'Hacker News',
                    child: StoryDetailScreen(
                      storyId: int.parse(state.pathParameters['id']!),
                    ),
                  ),
                ),
                GoRoute(
                  path: 'tabnews/:username/:slug',
                  builder: (context, state) => ReadTrackingScope(
                    source: SearchSource.tabnews,
                    itemId:
                        '${state.pathParameters['username']}/${state.pathParameters['slug']}',
                    label: 'TabNews',
                    child: TabNewsPostDetailScreen(
                      username: state.pathParameters['username']!,
                      slug: state.pathParameters['slug']!,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/favorites',
              builder: (context, state) => const FavoritesScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/settings',
              builder: (context, state) => const SettingsScreen(),
              routes: [
                GoRoute(
                  path: 'tts',
                  builder: (context, state) => const TtsSettingsScreen(),
                ),
                GoRoute(
                  path: 'feeds',
                  builder: (context, state) => const FeedsScreen(),
                ),
                GoRoute(
                  path: 'offline',
                  builder: (context, state) => const OfflineScreen(),
                ),
                GoRoute(
                  path: 'ai',
                  builder: (context, state) => const AiSettingsScreen(),
                ),
                GoRoute(
                  path: 'digests',
                  builder: (context, state) => const DigestScreen(),
                ),
                GoRoute(
                  path: 'collections',
                  builder: (context, state) => const CollectionsScreen(),
                ),
                GoRoute(
                  path: 'stats',
                  builder: (context, state) => const StatsScreen(),
                ),
                GoRoute(
                  path: 'rules',
                  builder: (context, state) => const RulesScreen(),
                ),
                GoRoute(
                  path: 'relays',
                  builder: (context, state) => const RelaysScreen(),
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  ],
);
