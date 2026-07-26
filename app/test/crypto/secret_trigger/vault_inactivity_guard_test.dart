import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dl_news/crypto/secret_trigger/vault_inactivity_guard.dart';
import 'package:dl_news/domain/chat/vault_lock_settings.dart';

void main() {
  testWidgets('chama onTimeout depois do tempo parado', (tester) async {
    var timedOut = false;

    await tester.pumpWidget(
      MaterialApp(
        home: VaultInactivityGuard(
          timeout: const Duration(seconds: 5),
          onTimeout: () => timedOut = true,
          child: const SizedBox(),
        ),
      ),
    );

    await tester.pump(const Duration(seconds: 5));
    expect(timedOut, isTrue);
  });

  testWidgets('toque reseta o cronômetro', (tester) async {
    var timedOut = false;

    await tester.pumpWidget(
      MaterialApp(
        home: VaultInactivityGuard(
          timeout: const Duration(seconds: 5),
          onTimeout: () => timedOut = true,
          child: Container(color: Colors.blue, width: 400, height: 400),
        ),
      ),
    );

    await tester.pump(const Duration(seconds: 3));
    await tester.tapAt(const Offset(200, 200));
    await tester.pump(const Duration(seconds: 3));
    expect(
      timedOut,
      isFalse,
      reason: 'o toque em t=3s devia ter resetado o cronômetro',
    );

    await tester.pump(const Duration(seconds: 3));
    expect(timedOut, isTrue);
  });

  testWidgets('tecla reseta o cronômetro', (tester) async {
    var timedOut = false;

    await tester.pumpWidget(
      MaterialApp(
        home: VaultInactivityGuard(
          timeout: const Duration(seconds: 5),
          onTimeout: () => timedOut = true,
          child: const SizedBox(),
        ),
      ),
    );

    await tester.pump(const Duration(seconds: 3));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyA);
    await tester.pump(const Duration(seconds: 3));
    expect(
      timedOut,
      isFalse,
      reason: 'a tecla em t=3s devia ter resetado o cronômetro',
    );
  });

  testWidgets(
    'não deixa Timer pendente quando removido da árvore antes do timeout',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: VaultInactivityGuard(
            timeout: const Duration(seconds: 5),
            onTimeout: () {},
            child: const SizedBox(),
          ),
        ),
      );

      // Se o Timer não fosse cancelado em dispose(), o tester acusaria um
      // timer pendente ao final do teste (falha automática do flutter_test).
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    },
  );

  testWidgets(
    'mudar o timeout com o widget já montado reinicia o cronômetro com o '
    'valor novo (modo inatividade)',
    (tester) async {
      var timedOut = false;

      Widget build(Duration timeout) => MaterialApp(
            home: VaultInactivityGuard(
              timeout: timeout,
              onTimeout: () => timedOut = true,
              child: const SizedBox(),
            ),
          );

      await tester.pumpWidget(build(const Duration(seconds: 60)));
      await tester.pump(const Duration(seconds: 3));

      // Simula o usuário trocando o dropdown de 60s para 5s na tela de
      // configurações, sem tocar em mais nada depois — reconstrói com um
      // `timeout` novo, mas é o MESMO `State` (mesmo tipo/posição na
      // árvore), então sem `didUpdateWidget` o timer antigo (55s
      // restantes) continuaria correndo e ignoraria a troca.
      await tester.pumpWidget(build(const Duration(seconds: 5)));
      await tester.pump(const Duration(seconds: 5));

      expect(
        timedOut,
        isTrue,
        reason:
            'o timeout novo (5s) devia valer imediatamente, sem esperar os '
            '~57s que faltavam no timer antigo (60s - 3s já passados)',
      );
    },
  );

  testWidgets(
    'mudar o timeout com o widget já montado reinicia o cronômetro com o '
    'valor novo (modo contínuo)',
    (tester) async {
      var timedOut = false;

      Widget build(Duration timeout) => MaterialApp(
            home: VaultInactivityGuard(
              mode: VaultLockMode.continuous,
              timeout: timeout,
              onTimeout: () => timedOut = true,
              child: const SizedBox(),
            ),
          );

      await tester.pumpWidget(build(const Duration(seconds: 60)));
      await tester.pump(const Duration(seconds: 3));

      await tester.pumpWidget(build(const Duration(seconds: 5)));
      await tester.pump(const Duration(seconds: 5));

      expect(
        timedOut,
        isTrue,
        reason:
            'modo contínuo nunca reinicia via toque/tecla (_resetTimer é '
            'no-op) — sem didUpdateWidget, a troca de timeout não teria '
            'nenhuma outra chance de valer nesta sessão',
      );
    },
  );

  testWidgets(
    'trocar de contínuo pra inatividade com o widget já montado passa a '
    'resetar com tecla',
    (tester) async {
      // O `Listener` de ponteiro (`build()`) já lê `widget.mode` ao vivo a
      // cada toque, então o caminho de ponteiro "funcionaria" mesmo sem
      // `didUpdateWidget`. O handler de teclado é diferente: só é
      // registrado em `initState`/removido em `dispose` — sem
      // `didUpdateWidget` religando-o na troca de modo, uma tecla depois
      // de virar "inatividade" continuaria sem resetar nada.
      var timedOut = false;

      Widget build(VaultLockMode mode) => MaterialApp(
            home: VaultInactivityGuard(
              mode: mode,
              timeout: const Duration(seconds: 5),
              onTimeout: () => timedOut = true,
              child: const SizedBox(),
            ),
          );

      await tester.pumpWidget(build(VaultLockMode.continuous));
      await tester.pumpWidget(build(VaultLockMode.inactivity));

      await tester.pump(const Duration(seconds: 3));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyA);
      await tester.pump(const Duration(seconds: 3));
      expect(
        timedOut,
        isFalse,
        reason:
            'depois de virar modo inatividade, a tecla em t=3s devia '
            'resetar o cronômetro — só funciona se o handler de teclado '
            'tiver sido religado em didUpdateWidget',
      );
    },
  );

  testWidgets('modo contínuo: toque não reseta o cronômetro', (tester) async {
    var timedOut = false;

    await tester.pumpWidget(
      MaterialApp(
        home: VaultInactivityGuard(
          mode: VaultLockMode.continuous,
          timeout: const Duration(seconds: 5),
          onTimeout: () => timedOut = true,
          child: Container(color: Colors.blue, width: 400, height: 400),
        ),
      ),
    );

    await tester.pump(const Duration(seconds: 3));
    await tester.tapAt(const Offset(200, 200));
    await tester.pump(const Duration(seconds: 2));
    expect(
      timedOut,
      isTrue,
      reason: 'modo contínuo não deve resetar com toque/uso',
    );
  });
}
