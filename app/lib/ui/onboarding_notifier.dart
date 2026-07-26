import 'package:flutter/foundation.dart';

/// Notificador síncrono usado pelo [GoRouter.redirect] para checar se o
/// onboarding já foi concluído. Inicializado em `main.dart` com o valor real
/// do banco; atualizado pela [OnboardingScreen] ao finalizar.
final onboardingNotifier = ValueNotifier<bool>(false);
