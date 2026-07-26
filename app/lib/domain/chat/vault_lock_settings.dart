/// Como o modo seguro tranca sozinho quando ninguém está olhando. Os dois
/// modos são mutuamente exclusivos — só um está ativo por vez (nunca os
/// dois ao mesmo tempo), e ambos usam [VaultLockSettings.timeout]
/// (`VaultInactivityGuard`, reage a mudança em tempo real via
/// `didUpdateWidget` — trocar o dropdown com o baú já aberto não exige
/// destrancar de novo): [inactivity] reseta o cronômetro a cada
/// toque/tecla; [continuous] tranca [VaultLockSettings.timeout] depois de
/// desbloquear, **sem** resetar com uso — uma sessão de duração máxima
/// fixa, independente de quão ativo o uso seja.
enum VaultLockMode { inactivity, continuous }

/// Configuração persistida dentro do baú (nunca no `AppDatabase` do
/// disfarce — ver `knowledge/concepts/security.md`). Sincroniza como
/// qualquer outro dado do baú (mesmo store CRDT).
class VaultLockSettings {
  const VaultLockSettings({
    required this.mode,
    required this.timeout,
    required this.aggressiveLock,
  });

  static const defaults = VaultLockSettings(
    mode: VaultLockMode.inactivity,
    timeout: Duration(seconds: 5),
    aggressiveLock: true,
  );

  final VaultLockMode mode;
  final Duration timeout;
  final bool aggressiveLock;
}

abstract class VaultLockSettingsRepository {
  /// Emite a configuração atual sempre que mudar.
  Stream<VaultLockSettings> watchVaultLockSettings();

  Future<void> setMode(VaultLockMode mode);

  Future<void> setTimeout(Duration timeout);

  Future<void> setAggressiveLock(bool enabled);
}
