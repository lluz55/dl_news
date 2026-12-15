/// Categorias de notícias agregadas via RSS (aba "RSS").
///
/// Cada categoria agrupa uma ou mais fontes ([RssFeed]). As categorias
/// habilitadas nas configurações determinam tanto os chips visíveis na aba
/// quanto quais feeds são buscados.
enum RssCategory {
  petrolina,
  juazeiro,
  tecnologia,
  inteligenciaArtificial,
  brasil,
}

extension RssCategoryExtension on RssCategory {
  String get dbValue => name;

  static RssCategory fromDb(String value) {
    return RssCategory.values.firstWhere(
      (c) => c.name == value,
      orElse: () => RssCategory.brasil,
    );
  }
}

/// Uma fonte RSS/Atom pertencente a uma [category].
class RssFeed {
  const RssFeed({
    required this.category,
    required this.sourceName,
    required this.url,
  });

  final RssCategory category;

  /// Nome curto da fonte (ex. "G1 Tecnologia") — exibido na UI, texto
  /// puramente de domínio, dispensa i18n (nomes próprios).
  final String sourceName;
  final String url;
}

const _youtube = 'https://www.youtube.com/feeds/videos.xml?channel_id=';

/// Catálogo de feeds. Adicionar uma fonte = uma linha aqui; chips/filtro e
/// configurações funcionam só com as categorias.
const rssFeeds = <RssFeed>[
  // Petrolina e região: busca no Google News (cobertura ampla) + portais e
  // canais locais com RSS próprio, verificados em 2026-12-14.
  RssFeed(
    category: RssCategory.petrolina,
    sourceName: 'Google News',
    url: 'https://news.google.com/rss/search?q=Petrolina'
        '&hl=pt-BR&gl=BR&ceid=BR:pt-419',
  ),
  // Juazeiro-BA (o sufixo "- BA" desambígua de Juazeiro do Norte-CE).
  RssFeed(
    category: RssCategory.juazeiro,
    sourceName: 'Google News',
    url: 'https://news.google.com/rss/search?q=%22Juazeiro%20-%20BA%22'
        '&hl=pt-BR&gl=BR&ceid=BR:pt-419',
  ),
  RssFeed(
    category: RssCategory.petrolina,
    sourceName: 'G1 Petrolina',
    url: 'https://g1.globo.com/rss/g1/pe/petrolina-regiao/',
  ),
  RssFeed(
    category: RssCategory.petrolina,
    sourceName: 'Carlos Britto',
    url: 'https://www.carlosbritto.com/feed/',
  ),
  RssFeed(
    category: RssCategory.petrolina,
    sourceName: 'Waldiney Passos',
    url: 'https://waldineypassos.com.br/feed/',
  ),
  RssFeed(
    category: RssCategory.petrolina,
    sourceName: 'Petrolina em Foco',
    url: 'https://petrolinaemfoco.com.br/feed/',
  ),
  RssFeed(
    category: RssCategory.petrolina,
    sourceName: 'PetrolinaNews (YouTube)',
    url: '${_youtube}UCZxiimJsYdunlkOSBsLhsbA',
  ),
  RssFeed(
    category: RssCategory.petrolina,
    sourceName: 'Divulga Petrolina (YouTube)',
    url: '${_youtube}UCgatwDH6cxVo933V-Kbe3kw',
  ),
  RssFeed(
    category: RssCategory.juazeiro,
    sourceName: 'Preto no Branco',
    url: 'https://pretonobranco.org/feed/',
  ),
  RssFeed(
    category: RssCategory.juazeiro,
    sourceName: 'redeGN (YouTube)',
    url: '${_youtube}UCg8vW0URfzUg2SqFF1vOhaw',
  ),
  RssFeed(
    category: RssCategory.juazeiro,
    sourceName: 'Portal Spy (YouTube)',
    url: '${_youtube}UC71cCfV1x9s2GuCqhte5yjg',
  ),
  RssFeed(
    category: RssCategory.tecnologia,
    sourceName: 'G1 Tecnologia',
    url: 'https://g1.globo.com/rss/g1/tecnologia/',
  ),
  RssFeed(
    category: RssCategory.tecnologia,
    sourceName: 'Ars Technica',
    url: 'https://feeds.arstechnica.com/arstechnica/index',
  ),
  RssFeed(
    category: RssCategory.tecnologia,
    sourceName: 'The Verge',
    url: 'https://www.theverge.com/rss/index.xml',
  ),
  RssFeed(
    category: RssCategory.inteligenciaArtificial,
    sourceName: 'TechCrunch AI',
    url: 'https://techcrunch.com/category/artificial-intelligence/feed/',
  ),
  RssFeed(
    category: RssCategory.inteligenciaArtificial,
    sourceName: 'Ars Technica AI',
    url: 'https://arstechnica.com/ai/feed/',
  ),
  RssFeed(
    category: RssCategory.inteligenciaArtificial,
    sourceName: 'The Decoder',
    url: 'https://the-decoder.com/feed/',
  ),
  RssFeed(
    category: RssCategory.inteligenciaArtificial,
    sourceName: 'MIT Tech Review',
    url: 'https://www.technologyreview.com/feed/',
  ),
  RssFeed(
    category: RssCategory.brasil,
    sourceName: 'G1',
    url: 'https://g1.globo.com/rss/g1/',
  ),
  RssFeed(
    category: RssCategory.brasil,
    sourceName: 'O Globo',
    url: 'https://oglobo.globo.com/rss',
  ),
  RssFeed(
    category: RssCategory.brasil,
    sourceName: 'Poder360',
    url: 'https://www.poder360.com.br/feed/',
  ),
  RssFeed(
    category: RssCategory.brasil,
    sourceName: 'InfoMoney',
    url: 'https://www.infomoney.com.br/feed/',
  ),
];

List<RssFeed> feedsFor(RssCategory category) =>
    rssFeeds.where((f) => f.category == category).toList(growable: false);
