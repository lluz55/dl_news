import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nostr/nostr.dart' as nostr;
import 'package:dl_news/sync/nip44_cipher.dart';
import 'package:dl_news/sync/proto/changeset.pb.dart' as proto;

/// Interop Dart↔Go (SPEC §16): vetor compartilhado com
/// `cli/internal/payload/interop_test.go` — cada lado decifra o payload
/// gerado pelo outro. `GEN_INTEROP=1` regrava `dart_content`.
void main() {
  final file = File('../shared/testdata/payload_interop.json');

  test('decifra o payload gerado em Go e o próprio', () async {
    final vector = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    final sk = vector['secret_key'] as String;
    final pk = nostr.Keys(sk).public;
    final expected = proto.Changeset()
      ..mergeFromProto3Json(vector['changeset']);
    const cipher = RealNip44Cipher();

    if (Platform.environment['GEN_INTEROP'] == '1') {
      vector['dart_content'] = await cipher.encrypt(
        secretKeyHex: sk,
        ownPublicKeyHex: pk,
        plaintext: expected.writeToBuffer(),
      );
      file.writeAsStringSync(
        '${const JsonEncoder.withIndent('  ').convert(vector)}\n',
      );
    }

    for (final key in ['go_content', 'dart_content']) {
      final content = vector[key] as String;
      expect(content, isNotEmpty, reason: '$key vazio: GEN_INTEROP=1');
      final bytes = await cipher.decrypt(
        secretKeyHex: sk,
        ownPublicKeyHex: pk,
        ciphertext: content,
      );
      // Compara na forma proto3 JSON: o `==` do protobuf Dart distingue
      // campo "presente com 0" de ausente, o que em proto3 é o mesmo valor.
      expect(
        proto.Changeset.fromBuffer(bytes).toProto3Json(),
        expected.toProto3Json(),
        reason: key,
      );
    }
  });
}
