/// Estado do usuário sobre stories (lido/favorito) — a única parte do
/// domínio HN que precisa sincronizar entre os dispositivos do usuário
/// (SPEC §6); o conteúdo em si (título, score, comentários…) é sempre
/// buscado de novo da API pública, nunca sincronizado via Nostr.
abstract class StoryStateRepository {
  /// Emite o conjunto de ids marcados como lidos sempre que mudar —
  /// inclusive quando a mudança vem de outro dispositivo via sync.
  Stream<Set<String>> watchReadIds();

  Stream<Set<String>> watchFavoriteIds();

  Future<void> markRead(String storyId);

  Future<void> setFavorite(String storyId, {required bool favorite});
}
