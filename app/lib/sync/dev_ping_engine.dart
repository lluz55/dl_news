import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:nostr/nostr.dart' as nostr;
import 'package:package_info_plus/package_info_plus.dart';
import '../crypto/dev_config.dart';
import 'event_verifier.dart';
import 'nip44_cipher.dart';
import 'nostr/kinds.dart';
import 'nostr/relay_pool.dart';

class DevUpdate {
  DevUpdate({required this.message, required this.timestamp});
  final String message;
  final DateTime timestamp;
}

class DevPingEngine {
  DevPingEngine({
    required RelayPool relayPool,
    required DevConfig devConfig,
    Nip44Cipher? cipher,
    EventVerifier? verifier,
  })  : _relayPool = relayPool,
        _devConfig = devConfig,
        _cipher = cipher ?? const RealNip44Cipher(),
        _verifier = verifier ?? const RealEventVerifier();

  final RelayPool _relayPool;
  final DevConfig _devConfig;
  final Nip44Cipher _cipher;
  final EventVerifier _verifier;

  final _updateController = StreamController<DevUpdate>.broadcast();
  Stream<DevUpdate> get updates => _updateController.stream;

  StreamSubscription<Map<String, Object?>>? _subscription;

  void start({required String ownSecretKey, required String ownPublicKey}) {
    const subId = 'dev-ping';
    _relayPool.subscribe(subId, [
      {
        'kinds': [devPingKind, devUpdateKind],
        'authors': [_devConfig.devPubkey],
        '#p': [ownPublicKey],
      },
    ]);

    _subscription = _relayPool.events
        .where((event) {
          final kind = event['kind'];
          final author = event['pubkey'] as String?;
          return (kind == devPingKind || kind == devUpdateKind) &&
              author == _devConfig.devPubkey;
        })
        // `verify` é assíncrono (Schnorr fora da UI thread) — filtra via
        // `asyncMap` em vez de um `where` síncrono.
        .asyncMap((event) async => (event, await _verifier.verify(event)))
        .where((result) => result.$2)
        .map((result) => result.$1)
        .listen((event) {
          _handleIncoming(event,
              ownSecretKey: ownSecretKey, ownPublicKey: ownPublicKey);
        });
  }

  Future<void> _handleIncoming(
    Map<String, Object?> raw, {
    required String ownSecretKey,
    required String ownPublicKey,
  }) async {
    final Map<String, dynamic> payload;
    try {
      final ciphertext = raw['content'] as String;
      final decrypted = await _cipher.decrypt(
        secretKeyHex: ownSecretKey,
        ownPublicKeyHex: _devConfig.devPubkey,
        ciphertext: ciphertext,
      );
      payload = jsonDecode(utf8.decode(decrypted)) as Map<String, dynamic>;
    } on Object {
      return;
    }

    final type = payload['type'] as String?;
    final pingId = payload['id'] as String?;
    if (pingId == null) return;

    await _sendPong(
      pingId: pingId,
      ownSecretKey: ownSecretKey,
      ownPublicKey: ownPublicKey,
    );

    if (type == 'update') {
      final message = payload['message'] as String?;
      if (message != null && message.isNotEmpty) {
        _updateController.add(DevUpdate(
          message: message,
          timestamp: DateTime.now(),
        ));
      }
    }
  }

  Future<void> _sendPong({
    required String pingId,
    required String ownSecretKey,
    required String ownPublicKey,
  }) async {
    var device = 'unknown';
    var appVersion = 'unknown';

    if (!kIsWeb) {
      try {
        final info = await PackageInfo.fromPlatform();
        appVersion = '${info.version}+${info.buildNumber}';
      } on Object {
        // ignore
      }
      try {
        device = Platform.operatingSystem;
      } on Object {
        // ignore
      }
    }

    final pongPayload = jsonEncode({
      'type': 'pong',
      'id': pingId,
      'ts': DateTime.now().millisecondsSinceEpoch ~/ 1000,
      'device': device,
      'appVersion': appVersion,
    });

    final ciphertext = await _cipher.encrypt(
      secretKeyHex: ownSecretKey,
      ownPublicKeyHex: _devConfig.devPubkey,
      plaintext: utf8.encode(pongPayload),
    );

    final event = nostr.Event.from(
      kind: devPongKind,
      content: ciphertext,
      secretKey: ownSecretKey,
      tags: [
        ['p', _devConfig.devPubkey],
      ],
    );

    _relayPool.publish(event.toMap());
  }

  void stop() {
    _subscription?.cancel();
    _subscription = null;
  }

  void dispose() {
    stop();
    _updateController.close();
  }
}
