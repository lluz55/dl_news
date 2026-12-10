import 'package:connectivity_plus/connectivity_plus.dart';

import '../../domain/offline/offline_cache.dart';

/// [NetworkPolicy] sobre `connectivity_plus`. "Não medida" = Wi-Fi, ethernet
/// (VPN só conta se a rede por baixo também contar). Em plataformas que não
/// reportam o tipo (ex.: Linux sem NetworkManager) assume-se rede liberada.
class ConnectivityNetworkPolicy implements NetworkPolicy {
  ConnectivityNetworkPolicy({Connectivity? connectivity})
      : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  @override
  Future<bool> canPrefetch({required bool unmeteredOnly}) async {
    final List<ConnectivityResult> results;
    try {
      results = await _connectivity.checkConnectivity();
    } catch (_) {
      return !unmeteredOnly;
    }
    return allowsPrefetch(results, unmeteredOnly: unmeteredOnly);
  }

  /// Regra pura (testável sem plugin).
  static bool allowsPrefetch(
    List<ConnectivityResult> results, {
    required bool unmeteredOnly,
  }) {
    if (results.isEmpty || results.contains(ConnectivityResult.none)) {
      return false;
    }
    if (!unmeteredOnly) return true;
    return results.any((r) =>
        r == ConnectivityResult.wifi ||
        r == ConnectivityResult.ethernet ||
        r == ConnectivityResult.other);
  }
}
