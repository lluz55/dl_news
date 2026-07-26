import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nostr/nostr.dart' as nostr;
import 'package:dl_news/crypto/key_manager.dart';
import 'package:dl_news/crypto/providers.dart';

class _FixedKeyManager extends KeyManager {
  _FixedKeyManager(this._keys);
  final nostr.Keys _keys;

  @override
  Future<nostr.Keys> loadOrCreate() async => _keys;
}

/// Reproduz o `KeyManager` na Web: nunca guarda a chave, então
/// `loadOrCreate` lança (NIP-07/NIP-46 pendentes, ver TODO no KeyManager).
class _WebKeyManager extends KeyManager {
  @override
  Future<nostr.Keys> loadOrCreate() async =>
      throw UnsupportedError('KeyManager não se aplica à Web');
}

void main() {
  test(
    'ownKeysProvider resolve as chaves carregadas pelo KeyManager',
    () async {
      final keys = nostr.Keys.generate();
      final container = ProviderContainer(
        overrides: [
          keyManagerProvider.overrideWithValue(_FixedKeyManager(keys)),
        ],
      );
      addTearDown(container.dispose);

      final resolved = await container.read(ownKeysProvider.future);
      expect(resolved.public, keys.public);
      expect(resolved.secret, keys.secret);
    },
  );

  test(
      'ownKeysProvider propaga UnsupportedError quando não há chave local '
      '(Web) — quem depende disto trata como sync desligado', () async {
    final container = ProviderContainer(
      overrides: [keyManagerProvider.overrideWithValue(_WebKeyManager())],
    );
    addTearDown(container.dispose);

    await expectLater(
      container.read(ownKeysProvider.future),
      throwsUnsupportedError,
    );
  });
}
