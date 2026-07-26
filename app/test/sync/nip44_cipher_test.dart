import 'package:flutter_test/flutter_test.dart';
import 'package:nostr/nostr.dart' as nostr;
import 'package:dl_news/sync/nip44_cipher.dart';

/// `package:nostr` não distribui os vetores de teste oficiais da NIP-44
/// junto com o pacote publicado (só no repositório-fonte, que não está
/// disponível aqui). Como a cifra em si (`Encryption`/ChaCha20+HMAC) é
/// responsabilidade do pacote — já usado por outros clientes Nostr em
/// produção — o que este teste garante é a camada que é nossa: o
/// adaptador [RealNip44Cipher] preserva os bytes originais ida e volta
/// (incluindo bytes não-UTF-8 válidos, já que o payload real é protobuf
/// binário) e rejeita ciphertext adulterado/chave errada.
void main() {
  late RealNip44Cipher cipher;
  late String aliceSecret;
  late String alicePublic;
  late String bobPublic;

  setUp(() {
    cipher = const RealNip44Cipher();
    final alice = nostr.Keys.generate();
    final bob = nostr.Keys.generate();
    aliceSecret = alice.secret;
    alicePublic = alice.public;
    bobPublic = bob.public;
  });

  test('encrypt/decrypt (auto-cifra) recupera os bytes originais', () async {
    final plaintext = [0, 1, 2, 255, 254, 128, 10, 13, 0, 200];

    final ciphertext = await cipher.encrypt(
      secretKeyHex: aliceSecret,
      ownPublicKeyHex: alicePublic,
      plaintext: plaintext,
    );
    final decrypted = await cipher.decrypt(
      secretKeyHex: aliceSecret,
      ownPublicKeyHex: alicePublic,
      ciphertext: ciphertext,
    );

    expect(decrypted, plaintext);
  });

  test(
    'bytes arbitrários não-UTF-8 válidos sobrevivem ao round-trip',
    () async {
      // 0xFF sozinho não é uma sequência UTF-8 válida — se o adaptador
      // tentasse tratar os bytes como texto diretamente (em vez de base64),
      // isto corromperia o payload.
      final plaintext = List<int>.generate(256, (i) => i);

      final ciphertext = await cipher.encrypt(
        secretKeyHex: aliceSecret,
        ownPublicKeyHex: alicePublic,
        plaintext: plaintext,
      );
      final decrypted = await cipher.decrypt(
        secretKeyHex: aliceSecret,
        ownPublicKeyHex: alicePublic,
        ciphertext: ciphertext,
      );

      expect(decrypted, plaintext);
    },
  );

  test('decifrar com a chave pública errada falha', () async {
    final ciphertext = await cipher.encrypt(
      secretKeyHex: aliceSecret,
      ownPublicKeyHex: alicePublic,
      plaintext: [1, 2, 3],
    );

    expect(
      () => cipher.decrypt(
        secretKeyHex: aliceSecret,
        ownPublicKeyHex: bobPublic,
        ciphertext: ciphertext,
      ),
      throwsA(anything),
    );
  });

  test('ciphertext adulterado falha na verificação do MAC', () async {
    final ciphertext = await cipher.encrypt(
      secretKeyHex: aliceSecret,
      ownPublicKeyHex: alicePublic,
      plaintext: [1, 2, 3],
    );
    final tampered = '${ciphertext.substring(0, ciphertext.length - 4)}AAAA';

    expect(
      () => cipher.decrypt(
        secretKeyHex: aliceSecret,
        ownPublicKeyHex: alicePublic,
        ciphertext: tampered,
      ),
      throwsA(anything),
    );
  });
}
