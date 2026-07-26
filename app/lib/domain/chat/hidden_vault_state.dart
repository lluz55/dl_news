import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nostr/nostr.dart' as nostr;

import '../../data/local/hidden/hidden_database.dart';

/// Estado do baú oculto (SPEC do disfarce, Fase F): trancado (disfarce
/// visível) ou destrancado (chat visível). Nunca há um terceiro estado
/// "tentando" exposto à UI — uma tentativa que falha simplesmente não
/// muda nada, silenciosamente (SPEC: sem feedback de "senha errada").
sealed class HiddenVaultState {
  const HiddenVaultState();
}

class HiddenVaultLocked extends HiddenVaultState {
  const HiddenVaultLocked();
}

class HiddenVaultUnlocked extends HiddenVaultState {
  const HiddenVaultUnlocked({required this.database, required this.keys});

  final HiddenDatabase database;
  final nostr.Keys keys;
}

class HiddenVaultNotifier extends StateNotifier<HiddenVaultState> {
  HiddenVaultNotifier() : super(const HiddenVaultLocked());

  Future<void> unlock({
    required HiddenDatabase database,
    required nostr.Keys keys,
  }) async {
    await _closeIfUnlocked();
    state = HiddenVaultUnlocked(database: database, keys: keys);
  }

  /// Chamado tanto pelo botão "sair" (dentro da tela oculta) quanto
  /// automaticamente quando o app vai para segundo plano (fechamento
  /// agressivo, SPEC do disfarce Fase D).
  Future<void> lock() async {
    await _closeIfUnlocked();
    state = const HiddenVaultLocked();
  }

  Future<void> _closeIfUnlocked() async {
    final current = state;
    if (current is HiddenVaultUnlocked) {
      await current.database.close();
    }
  }
}

final hiddenVaultStateProvider =
    StateNotifierProvider<HiddenVaultNotifier, HiddenVaultState>(
  (ref) => HiddenVaultNotifier(),
);
