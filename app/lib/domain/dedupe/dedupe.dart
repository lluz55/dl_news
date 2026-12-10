import '../rules/feed_rule.dart' show FeedRuleEngine;
import '../search/search_hit.dart';

/// Parâmetros de rastreio que não mudam o destino da URL.
bool _isTrackingParam(String name) {
  final n = name.toLowerCase();
  return n.startsWith('utm_') ||
      const {
        'fbclid',
        'gclid',
        'mc_cid',
        'mc_eid',
        'igshid',
        'ref',
        'ref_src',
        'source',
        'cmpid'
      }.contains(n);
}

/// URL canônica para comparar o mesmo artigo entre fontes: host em minúsculas
/// sem `www.`, esquema ignorado, sem fragmento, sem parâmetros de rastreio e
/// sem barra final; parâmetros restantes ordenados. `null` se não for http(s).
String? canonicalUrl(String? raw) {
  if (raw == null) return null;
  final uri = Uri.tryParse(raw.trim());
  if (uri == null || !uri.hasAuthority) return null;
  if (uri.scheme != 'http' && uri.scheme != 'https') return null;
  var host = uri.host.toLowerCase();
  if (host.startsWith('www.')) host = host.substring(4);
  var path = uri.path;
  while (path.length > 1 && path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  if (path == '/') path = '';
  final params = uri.queryParametersAll.entries
      .where((e) => !_isTrackingParam(e.key))
      .expand((e) => e.value.map((v) => '${e.key}=$v'))
      .toList()
    ..sort();
  final port =
      uri.hasPort && uri.port != 80 && uri.port != 443 ? ':${uri.port}' : '';
  return '$host$port$path${params.isEmpty ? '' : '?${params.join('&')}'}';
}

/// Trigramas do título normalizado (sem acento/caixa/pontuação).
Set<String> titleTrigrams(String title) {
  final s = FeedRuleEngine.normalize(title)
      .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (s.length < 3) return s.isEmpty ? <String>{} : {s};
  return {for (var i = 0; i <= s.length - 3; i++) s.substring(i, i + 3)};
}

double jaccard(Set<String> a, Set<String> b) {
  if (a.isEmpty || b.isEmpty) return 0;
  final inter = a.length < b.length
      ? a.where(b.contains).length
      : b.where(a.contains).length;
  return inter / (a.length + b.length - inter);
}

const titleSimilarityThreshold = 0.8;

/// Item mínimo para deduplicação (independente de fonte).
class DedupeItem {
  const DedupeItem({
    required this.source,
    required this.id,
    required this.title,
    this.url,
    required this.day,
  });

  final SearchSource source;
  final String id;
  final String title;
  final String? url;

  /// Dia (epoch day UTC) — o fallback por título só compara no mesmo dia.
  final int day;

  String get key => '${source.name}|$id';
}

bool areDuplicates(DedupeItem a, DedupeItem b) {
  if (a.key == b.key) return false;
  final ca = canonicalUrl(a.url);
  final cb = canonicalUrl(b.url);
  if (ca != null && ca == cb) return true;
  if (a.day != b.day) return false;
  return jaccard(titleTrigrams(a.title), titleTrigrams(b.title)) >=
      titleSimilarityThreshold;
}

/// Agrupa duplicatas (componentes conexos). Cada grupo tem ≥ 2 itens, na
/// ordem de entrada (o primeiro é o "principal"). Itens sem duplicata não
/// aparecem. Puro e sem estado — chamado em `compute` para listas grandes.
List<List<DedupeItem>> groupDuplicates(List<DedupeItem> items) {
  final parent = List<int>.generate(items.length, (i) => i);
  int find(int x) {
    while (parent[x] != x) {
      parent[x] = parent[parent[x]];
      x = parent[x];
    }
    return x;
  }

  void union(int a, int b) {
    final ra = find(a), rb = find(b);
    if (ra == rb) return;
    if (ra < rb) {
      parent[rb] = ra;
    } else {
      parent[ra] = rb;
    }
  }

  final canon = [for (final i in items) canonicalUrl(i.url)];
  final tri = [for (final i in items) titleTrigrams(i.title)];
  final byUrl = <String, int>{};
  final byDay = <int, List<int>>{};
  for (var i = 0; i < items.length; i++) {
    final c = canon[i];
    if (c != null) {
      final prev = byUrl[c];
      if (prev == null) {
        byUrl[c] = i;
      } else {
        union(prev, i);
      }
    }
    final bucket = byDay.putIfAbsent(items[i].day, () => []);
    for (final j in bucket) {
      if (find(j) != find(i) &&
          jaccard(tri[j], tri[i]) >= titleSimilarityThreshold) {
        union(j, i);
      }
    }
    bucket.add(i);
  }

  final groups = <int, List<DedupeItem>>{};
  for (var i = 0; i < items.length; i++) {
    groups.putIfAbsent(find(i), () => []).add(items[i]);
  }
  return groups.values.where((g) => g.length > 1).toList(growable: false);
}

/// Versão serializável para `compute`: entrada/saída em tipos simples.
List<List<int>> groupDuplicateIndices(List<DedupeItem> items) {
  final index = {for (var i = 0; i < items.length; i++) items[i].key: i};
  return [
    for (final g in groupDuplicates(items)) [for (final i in g) index[i.key]!],
  ];
}
