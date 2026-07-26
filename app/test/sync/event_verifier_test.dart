import 'package:flutter_test/flutter_test.dart';
import 'package:nostr/nostr.dart' as nostr;
import 'package:dl_news/sync/event_verifier.dart';

void main() {
  const verifier = RealEventVerifier();

  Map<String, Object?> signedEventMap({
    int kind = 9411,
    String content = 'cifrado',
  }) {
    final keys = nostr.Keys.generate();
    final event = nostr.Event.from(
      kind: kind,
      content: content,
      secretKey: keys.secret,
    );
    return event.toMap();
  }

  test('assinatura válida passa', () async {
    expect(await verifier.verify(signedEventMap()), isTrue);
  });

  test('assinatura adulterada falha', () async {
    final event = Map<String, Object?>.from(signedEventMap());
    event['sig'] =
        '0' * 128; // 64 bytes hex de zeros — sintaticamente válido, errado
    expect(await verifier.verify(event), isFalse);
  });

  test('conteúdo alterado após assinar (id/sig não batem mais) falha',
      () async {
    final event = Map<String, Object?>.from(signedEventMap());
    event['content'] = 'conteúdo trocado depois da assinatura';
    expect(await verifier.verify(event), isFalse);
  });

  test('pubkey trocado por outra chave válida (mas errada) falha', () async {
    final event = Map<String, Object?>.from(signedEventMap());
    event['pubkey'] = nostr.Keys.generate().public;
    expect(await verifier.verify(event), isFalse);
  });

  test('evento malformado (campo obrigatório ausente) falha sem lançar',
      () async {
    final event = <String, Object?>{'id': 'abc'};
    expect(await verifier.verify(event), isFalse);
  });

  test('evento com tipos errados falha sem lançar', () async {
    final event = Map<String, Object?>.from(signedEventMap());
    event['created_at'] = 'não é um número';
    expect(await verifier.verify(event), isFalse);
  });
}
