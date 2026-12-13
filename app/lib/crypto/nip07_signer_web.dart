import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'nostr_signer.dart';

/// `window.nostr` (NIP-07): a chave fica na extensão (Alby, nos2x…) e nunca
/// entra no app (SPEC §10.1). Cifra exige `window.nostr.nip44`.
extension type _WindowNostr(JSObject _) implements JSObject {
  external JSPromise<JSString> getPublicKey();
  external JSPromise<JSAny?> signEvent(JSAny event);
  external _Nip44? get nip44;
}

extension type _Nip44(JSObject _) implements JSObject {
  external JSPromise<JSString> encrypt(JSString peer, JSString plaintext);
  external JSPromise<JSString> decrypt(JSString peer, JSString payload);
}

/// Conecta à extensão: devolve `null` sem extensão ou sem NIP-44; propaga
/// erro se o usuário recusar o acesso (a UI decide o que mostrar).
Future<NostrSigner?> connectNip07Signer() async {
  final raw = globalContext.getProperty<JSAny?>('nostr'.toJS);
  if (raw == null || raw.isUndefinedOrNull) return null;
  final window = _WindowNostr(raw as JSObject);
  if (window.nip44 == null) return null;
  final pubkey = (await window.getPublicKey().toDart).toDart;
  return _Nip07Signer(window, pubkey);
}

class _Nip07Signer implements NostrSigner {
  _Nip07Signer(this._nostr, this.publicKey);

  final _WindowNostr _nostr;

  @override
  final String publicKey;

  @override
  Future<Map<String, Object?>> signEvent({
    required int kind,
    required String content,
    List<List<String>> tags = const [],
    int? createdAt,
  }) async {
    final unsigned = {
      'kind': kind,
      'content': content,
      'tags': tags,
      'created_at': createdAt ?? DateTime.now().millisecondsSinceEpoch ~/ 1000,
      'pubkey': publicKey,
    };
    final signed = await _nostr.signEvent(unsigned.jsify()!).toDart;
    // Ida e volta por JSON normaliza tipos JS (números, arrays) para Dart.
    final map = jsonDecode(
      (globalContext['JSON'] as JSObject)
          .callMethod<JSString>('stringify'.toJS, signed)
          .toDart,
    ) as Map<String, Object?>;
    if (map['pubkey'] != publicKey) {
      throw StateError('extensão NIP-07 assinou com outra pubkey');
    }
    return map;
  }

  @override
  Future<String> nip44Encrypt(String peerPublicKey, String plaintext) async =>
      (await _nostr.nip44!.encrypt(peerPublicKey.toJS, plaintext.toJS).toDart)
          .toDart;

  @override
  Future<String> nip44Decrypt(String peerPublicKey, String payload) async =>
      (await _nostr.nip44!.decrypt(peerPublicKey.toJS, payload.toJS).toDart)
          .toDart;
}
