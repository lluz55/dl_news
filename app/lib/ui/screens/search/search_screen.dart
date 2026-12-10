import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/search/search_hit.dart';
import '../../../domain/search/search_providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../theme/app_spacing.dart';

/// Busca full-text local (FTS5) sobre todas as fontes já carregadas. Só lê
/// o índice local (SPEC §11); consulta com debounce para não travar a UI.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key, this.initialQuery = ''});

  final String initialQuery;

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  late final TextEditingController _controller;
  Timer? _debounce;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialQuery);
    _query = widget.initialQuery;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _query = value.trim());
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onChanged: _onChanged,
          onSubmitted: (v) {
            _debounce?.cancel();
            setState(() => _query = v.trim());
          },
          decoration: InputDecoration(
            hintText: l10n.searchHint,
            border: InputBorder.none,
          ),
        ),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: _query.isEmpty
              ? Center(
                  child: Padding(
                    padding: EdgeInsets.all(spacing.lg),
                    child: Text(
                      l10n.searchPrompt,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                )
              : ref.watch(searchResultsProvider(_query)).when(
                    data: (hits) => hits.isEmpty
                        ? Center(
                            child: Text(l10n.searchNoResults(_query)),
                          )
                        : ListView.builder(
                            itemCount: hits.length,
                            itemBuilder: (context, i) =>
                                SearchHitTile(hit: hits[i]),
                          ),
                    error: (e, _) => Center(child: Text(l10n.feedError('$e'))),
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                  ),
        ),
      ),
    );
  }
}

String searchSourceLabel(SearchSource s, AppLocalizations l10n) => switch (s) {
      SearchSource.rss => l10n.searchSourceRss,
      SearchSource.hn => l10n.searchSourceHn,
      SearchSource.tabnews => l10n.searchSourceTabnews,
    };

IconData searchSourceIcon(SearchSource s) => switch (s) {
      SearchSource.rss => Icons.rss_feed,
      SearchSource.hn => Icons.arrow_upward,
      SearchSource.tabnews => Icons.forum_outlined,
    };

class SearchHitTile extends StatelessWidget {
  const SearchHitTile({super.key, required this.hit});

  final SearchHit hit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListTile(
      minVerticalPadding: context.spacing.sm,
      leading: Icon(searchSourceIcon(hit.source)),
      title: Text(hit.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          searchSourceLabel(hit.source, l10n),
          if (hit.snippet.isNotEmpty) hit.snippet
        ].join(' · '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => context.go(hit.location),
    );
  }
}
