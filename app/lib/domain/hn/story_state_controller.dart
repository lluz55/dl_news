import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../crypto/providers.dart';
import '../../sync/providers.dart';
import 'hn_providers.dart';
import 'story_state_repository.dart';

/// Ponto de entrada das mutações de estado do usuário (lido/favorito) para a
/// UI: persiste no store local (otimista — a UI reage pelo stream antes de
/// qualquer confirmação de relay) e **então** publica o delta para os outros
/// dispositivos do mesmo dono (SPEC §7.2: "uma mutação local gera um
/// changeset").
///
/// Mesmo espírito do `ChatSyncEngine.sendMessage`: salva primeiro, publica
/// depois. A publicação é sempre em segundo plano e **best-effort** — offline
/// ou relay indisponível nunca vira erro na UI; o `deviceSyncProvider`
/// reconcilia no próximo bootstrap (merge CRDT idempotente).
class StoryStateController {
  StoryStateController(this._ref);

  final Ref _ref;

  StoryStateRepository get _repository =>
      _ref.read(storyStateRepositoryProvider);

  Future<void> markRead(String storyId) async {
    await _repository.markRead(storyId);
    _publishDeltas();
  }

  Future<void> setFavorite(String storyId, {required bool favorite}) async {
    await _repository.setFavorite(storyId, favorite: favorite);
    _publishDeltas();
  }

  /// Publica o changeset local sem bloquear o chamador (a UI já reagiu ao
  /// write local). Engole qualquer erro — sync é sempre segundo plano e
  /// best-effort; a próxima publicação ou o bootstrap reconciliam.
  void _publishDeltas() {
    unawaited(_tryPublish());
  }

  Future<void> _tryPublish() async {
    try {
      final keys = await _ref.read(ownKeysProvider.future);
      final engine = await _ref.read(syncEngineProvider.future);
      await engine.push(secretKeyHex: keys.secret, publicKeyHex: keys.public);
    } on Object {
      // Best-effort: dispositivo offline / relay fora do ar não é erro de UX.
    }
  }
}

final storyStateControllerProvider = Provider<StoryStateController>(
  StoryStateController.new,
);
