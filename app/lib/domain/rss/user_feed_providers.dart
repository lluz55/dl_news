import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/user_feeds_local_repository.dart';
import '../../data/providers.dart';
import 'user_feed.dart';

final userFeedsRepositoryProvider = Provider<UserFeedsLocalRepository>(
  (ref) => UserFeedsLocalRepository(ref.watch(appDatabaseProvider)),
);

final userFeedsProvider = StreamProvider<List<UserFeed>>(
  (ref) => ref.watch(userFeedsRepositoryProvider).watchFeeds(),
);
