import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../rss/rss_providers.dart';
import 'share_import_service.dart';

final shareImportServiceProvider = Provider<ShareImportService>(
  (ref) => ShareImportService(
    articles: ref.watch(rssArticleRepositoryProvider),
    fetchHtml: ref.watch(rssApiClientProvider).fetch,
  ),
);
