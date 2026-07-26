import 'package:flutter/widgets.dart';

/// Decide se um [AppLifecycleState] conta como "foi pra segundo plano" pro
/// fechamento agressivo do baú (`VaultLockSettings.aggressiveLock`,
/// `App.didChangeAppLifecycleState` em `main.dart`).
///
/// Deliberadamente **exclui** [AppLifecycleState.inactive]: esse estado
/// dispara pra qualquer perda transitória de foco com o app ainda 100%
/// visível na tela — abrir o teclado virtual pra digitar, um diálogo de
/// permissão, o seletor de compartilhamento — não só "trocou de app". Antes
/// desta função existir, `main.dart` trancava com `state != resumed`, o que
/// tornava o baú inutilizável pra digitar uma mensagem: focar o campo de
/// texto (ou tocar em enviar, que também passa por `inactive` num piscar de
/// olhos) já disparava o lock. [AppLifecycleState.paused]/[hidden]/
/// [detached] são os estados que de fato significam "não está mais visível
/// pra quem está usando" — esses sim devem trancar.
bool isGenuinelyBackgrounded(AppLifecycleState state) => switch (state) {
      AppLifecycleState.paused ||
      AppLifecycleState.hidden ||
      AppLifecycleState.detached =>
        true,
      AppLifecycleState.resumed || AppLifecycleState.inactive => false,
    };
