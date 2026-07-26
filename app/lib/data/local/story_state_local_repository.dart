import '../../domain/hn/story_state_repository.dart';
import 'app_database.dart';

/// Implementação do [StoryStateRepository] sobre o store local CRDT
/// (`AppDatabase`) — mesmo tratamento de `ItemLocalRepository`: única
/// camada que sabe falar SQL para esta tabela.
class StoryStateLocalRepository implements StoryStateRepository {
  StoryStateLocalRepository(this._db);

  final AppDatabase _db;

  @override
  Stream<Set<String>> watchReadIds() {
    return _db.crdt
        .watch(
          'SELECT id FROM story_user_state WHERE read = 1 AND is_deleted = 0',
        )
        .map((rows) => rows.map((row) => row['id'] as String).toSet());
  }

  @override
  Stream<Set<String>> watchFavoriteIds() {
    return _db.crdt
        .watch(
          'SELECT id FROM story_user_state WHERE favorite = 1 AND is_deleted = 0',
        )
        .map((rows) => rows.map((row) => row['id'] as String).toSet());
  }

  @override
  Future<void> markRead(String storyId) => _upsert(storyId, read: true);

  @override
  Future<void> setFavorite(String storyId, {required bool favorite}) =>
      _upsert(storyId, favorite: favorite);

  /// `INSERT ... ON CONFLICT DO UPDATE` só toca a coluna que mudou,
  /// preservando o outro flag (ex.: favoritar não deve resetar `read`).
  Future<void> _upsert(String storyId, {bool? read, bool? favorite}) {
    return _db.crdt.execute(
      '''
      INSERT INTO story_user_state (id, read, favorite)
        VALUES (?1, COALESCE(?2, 0), COALESCE(?3, 0))
      ON CONFLICT(id) DO UPDATE SET
        read = COALESCE(?2, story_user_state.read),
        favorite = COALESCE(?3, story_user_state.favorite)
      ''',
      [
        storyId,
        read == null ? null : (read ? 1 : 0),
        favorite == null ? null : (favorite ? 1 : 0),
      ],
    );
  }
}
