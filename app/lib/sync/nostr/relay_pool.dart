import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:web_socket_channel/web_socket_channel.dart';

/// Confirmação de publicação (`OK`) de um relay para um evento publicado
/// (SPEC §7.3). `accepted == false` significa que o relay recusou o evento
/// (rate limit, política de kind, etc.) — sem isso ser observado em algum
/// lugar, uma publicação recusada é indistinguível de uma bem-sucedida.
class RelayOk {
  const RelayOk({
    required this.relayUrl,
    required this.eventId,
    required this.accepted,
    required this.message,
  });

  final String relayUrl;
  final String eventId;
  final bool accepted;
  final String message;
}

/// Backoff exponencial com teto, usado entre tentativas de reconexão de um
/// mesmo relay: 1s, 2s, 4s, 8s, 16s, 30s (teto), 30s, ...
Duration _defaultBackoff(int attempt) {
  final seconds = min(30, pow(2, attempt - 1).toInt());
  return Duration(seconds: seconds);
}

/// Pool de relays Nostr (SPEC §7.3): conecta a múltiplos relays via
/// WebSocket, fala o protocolo NIP-01 "cru" (frames JSON `EVENT`/`REQ`/
/// `CLOSE`/`EOSE`/`OK`), deduplica eventos recebidos por `id` e reconecta
/// com backoff um relay que caiu.
///
/// Isolado da lógica de domínio: [SyncEngine] decide o que publicar/pedir,
/// este pool só fala WebSocket. Relays não são confiáveis (SPEC §10.3) —
/// nenhum evento é aceito aqui sem que a camada de cripto verifique a
/// assinatura antes de aplicar no store local.
class RelayPool {
  RelayPool(
    this.relayUrls, {
    WebSocketChannel Function(Uri)? channelFactory,
    Duration Function(int attempt)? backoffFor,
  })  : _channelFactory = channelFactory ?? WebSocketChannel.connect,
        _backoffFor = backoffFor ?? _defaultBackoff;

  final List<String> relayUrls;

  /// Injetável só para teste (SPEC §16 pede cobertura sem depender de rede
  /// real) — em produção é sempre `WebSocketChannel.connect`.
  final WebSocketChannel Function(Uri) _channelFactory;

  /// Injetável só para teste (backoff real seria lento demais numa suíte) —
  /// em produção é [_defaultBackoff].
  final Duration Function(int attempt) _backoffFor;

  final _channels = <String, WebSocketChannel>{};

  /// Teto do cache de dedup de eventos vistos. Sem limite, `_seenEventIds`
  /// cresceria indefinidamente numa sessão longa (um id por evento recebido,
  /// para sempre). Como `Set` do Dart preserva ordem de inserção, ao estourar
  /// o teto descartamos os mais antigos (FIFO) — a janela de dedup passa a ser
  /// os últimos [_maxSeenEventIds] ids, larga o bastante; e mesmo um raro
  /// duplicata fora da janela é inofensivo (verify+merge a jusante são
  /// idempotentes).
  static const _maxSeenEventIds = 10000;
  final _seenEventIds = <String>{};
  final _incomingController =
      StreamController<Map<String, Object?>>.broadcast();
  final _eoseController = StreamController<String>.broadcast();
  final _okController = StreamController<RelayOk>.broadcast();

  /// Subscrições ativas (`subscriptionId` → filtros), para reenviar `REQ`
  /// quando um relay reconecta — uma conexão nova não lembra as
  /// subscrições da conexão anterior com o mesmo relay.
  final _activeSubscriptions = <String, List<Map<String, Object?>>>{};
  final _reconnectTimers = <String, Timer>{};
  final _reconnectAttempts = <String, int>{};

  /// `true` só depois de [close] — evita reconectar um relay que caiu como
  /// consequência do fechamento intencional do pool.
  bool _closed = false;

  /// Eventos brutos (ainda cifrados/não verificados) recebidos de qualquer
  /// relay do pool, já deduplicados por `id`.
  Stream<Map<String, Object?>> get events => _incomingController.stream;

  /// Emite o `subscriptionId` toda vez que algum relay do pool sinaliza
  /// "fim dos eventos armazenados" (`EOSE`) para aquela subscrição — é como
  /// um consumidor de bootstrap (SPEC §7.2) sabe que já recebeu tudo que o
  /// relay tinha e pode parar de esperar em vez de usar um timeout arbitrário
  /// como único sinal de conclusão.
  Stream<String> get eoseNotices => _eoseController.stream;

  /// Emite uma [RelayOk] toda vez que algum relay confirma (ou recusa) a
  /// publicação de um evento.
  Stream<RelayOk> get okNotices => _okController.stream;

  Future<void> connect() async {
    _closed = false;
    for (final url in relayUrls) {
      _openChannel(url);
    }
  }

  void _openChannel(String url) {
    if (_closed) return;
    final channel = _channelFactory(Uri.parse(url));
    _channels[url] = channel;
    channel.ready.then(
      (_) => _reconnectAttempts.remove(url),
      onError: (Object _) {},
    );
    channel.stream.listen(
      (raw) => _handleFrame(url, raw as String),
      onError: (Object _, StackTrace __) => _handleDisconnect(url),
      onDone: () => _handleDisconnect(url),
      cancelOnError: false,
    );

    // Uma conexão nova não herda as subscrições que o relay tinha para a
    // conexão anterior (ex.: depois de uma queda) — sem isso, o pool
    // "parece" reconectado mas fica surdo para tudo que já estava sendo
    // escutado, e mensagens endereçadas a esse relay nunca mais aparecem.
    for (final entry in _activeSubscriptions.entries) {
      _sendFrame(channel, ['REQ', entry.key, ...entry.value]);
    }
  }

  void _handleDisconnect(String url) {
    _channels.remove(url);
    if (_closed) return;
    _scheduleReconnect(url);
  }

  void _scheduleReconnect(String url) {
    _reconnectTimers[url]?.cancel();
    final attempt = (_reconnectAttempts[url] ?? 0) + 1;
    _reconnectAttempts[url] = attempt;
    _reconnectTimers[url] = Timer(_backoffFor(attempt), () {
      _reconnectTimers.remove(url);
      _openChannel(url);
    });
  }

  /// Um relay não é confiável (SPEC §10.3): frame malformado, tipo
  /// inesperado ou campo ausente não pode derrubar o pool inteiro — só o
  /// frame ofensor é descartado.
  void _handleFrame(String relayUrl, String raw) {
    try {
      final frame = jsonDecode(raw) as List<dynamic>;
      if (frame.isEmpty) return;

      switch (frame[0]) {
        case 'EVENT':
          final event = frame[2] as Map<String, Object?>;
          final id = event['id'] as String?;
          if (id != null && _seenEventIds.add(id)) {
            if (_seenEventIds.length > _maxSeenEventIds) {
              _seenEventIds.remove(_seenEventIds.first);
            }
            _incomingController.add(event);
          }
        case 'EOSE':
          final subscriptionId = frame.length > 1 ? frame[1] as String? : null;
          if (subscriptionId != null) _eoseController.add(subscriptionId);
        case 'OK':
          final eventId = frame.length > 1 ? frame[1] as String? : null;
          final accepted = frame.length > 2 ? frame[2] as bool? : null;
          final message = frame.length > 3 ? frame[3] as String? : '';
          if (eventId != null && accepted != null) {
            _okController.add(
              RelayOk(
                relayUrl: relayUrl,
                eventId: eventId,
                accepted: accepted,
                message: message ?? '',
              ),
            );
          }
        case 'NOTICE':
          break;
      }
    } on Object {
      // Frame JSON inválido ou com formato inesperado vindo de `relayUrl` —
      // descarta silenciosamente em vez de propagar e derrubar o listener
      // do WebSocket (que encerraria a conexão com esse relay).
    }
  }

  void _sendFrame(WebSocketChannel channel, List<Object?> frame) {
    channel.sink.add(jsonEncode(frame));
  }

  /// Publica um evento (já assinado e com `content` cifrado, ver
  /// `Nip44Cipher`) em todos os relays conectados. Um relay caído (fora de
  /// `_channels` no momento da publicação) simplesmente não recebe — não há
  /// fila de reenvio para publicações feitas enquanto ele estava fora do ar.
  void publish(Map<String, Object?> signedEvent) {
    for (final channel in _channels.values) {
      _sendFrame(channel, ['EVENT', signedEvent]);
    }
  }

  /// Assina uma subscrição (`REQ`) em todos os relays conectados e guarda os
  /// filtros para reenviar automaticamente se algum relay reconectar depois
  /// (ver [_openChannel]).
  void subscribe(String subscriptionId, List<Map<String, Object?>> filters) {
    _activeSubscriptions[subscriptionId] = filters;
    for (final channel in _channels.values) {
      _sendFrame(channel, ['REQ', subscriptionId, ...filters]);
    }
  }

  void unsubscribe(String subscriptionId) {
    _activeSubscriptions.remove(subscriptionId);
    for (final channel in _channels.values) {
      _sendFrame(channel, ['CLOSE', subscriptionId]);
    }
  }

  Future<void> close() async {
    _closed = true;
    for (final timer in _reconnectTimers.values) {
      timer.cancel();
    }
    _reconnectTimers.clear();
    _reconnectAttempts.clear();
    _activeSubscriptions.clear();

    // Snapshot antes de iterar: `sink.close()` dispara `onDone` (que remove
    // de `_channels`) cedo o bastante, com um `WebSocketChannel` real, para
    // mutar o mapa no meio do `for` — só aparece fora do canal fake dos
    // testes, que não dispara `onDone` no mesmo tick.
    for (final channel in _channels.values.toList()) {
      await channel.sink.close();
    }
    _channels.clear();
    await _incomingController.close();
    await _eoseController.close();
    await _okController.close();
  }
}
