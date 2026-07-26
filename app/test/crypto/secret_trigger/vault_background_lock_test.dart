import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dl_news/crypto/secret_trigger/vault_background_lock.dart';

void main() {
  test('paused/hidden/detached contam como foi pra segundo plano', () {
    expect(isGenuinelyBackgrounded(AppLifecycleState.paused), isTrue);
    expect(isGenuinelyBackgrounded(AppLifecycleState.hidden), isTrue);
    expect(isGenuinelyBackgrounded(AppLifecycleState.detached), isTrue);
  });

  test(
    'resumed/inactive não contam — inactive é só perda transitória de foco '
    '(teclado, diálogo) com o app ainda visível',
    () {
      expect(isGenuinelyBackgrounded(AppLifecycleState.resumed), isFalse);
      expect(isGenuinelyBackgrounded(AppLifecycleState.inactive), isFalse);
    },
  );
}
