/// Tamanho da sequência secreta (SPEC do disfarce): curto o bastante para
/// ser praticável de repetir, longo o bastante para não ser confundido com
/// uso normal do app. Mesmo tamanho para revelação e coação.
///
/// Fonte única de verdade — `main.dart` (captura em runtime) e
/// `VaultSetupScreen` (configuração inicial) precisam concordar sempre: se
/// um dos dois usasse um tamanho diferente, nenhuma sequência digitada
/// depois do setup completaria o buffer no mesmo ponto usado para derivar
/// a chave, e o baú nunca mais abriria.
const secretSequenceLength = 4;

/// Mínimo de pontos num padrão 3×3 (Android-style pattern lock).
const patternMinLength = 4;

/// Máximo de pontos num padrão 3×3 (todos os 9 pontos).
const patternMaxLength = 9;
