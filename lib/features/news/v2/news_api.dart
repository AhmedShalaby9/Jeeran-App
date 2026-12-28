import '../../../core/network/api_client.dart';

/// What a story is tied to — "About" chip on the article, opens that compound/developer page.
class NewsLinkedEntity {
  final int id;
  final String name;
  final String? image;

  const NewsLinkedEntity({required this.id, required this.name, this.image});

  static NewsLinkedEntity? fromJson(Map<String, dynamic>? j) {
    if (j == null) return null;
    final name = (j['name_en'] as String?)?.isNotEmpty == true
        ? j['name_en'] as String
        : (j['name_ar'] as String?)?.trim();
    if (name == null || name.isEmpty) return null;
    return NewsLinkedEntity(
      id: (j['id'] as num).toInt(),
      name: name,
      image: (j['main_image'] ?? j['logo']) as String?,
    );
  }
}

/// One story as the v2 screens read it: title, text, media (images and videos), date.
class NewsItem {
  final int id;
  final String title;
  final String body; // full text on the article, a short excerpt in lists
  final List<String> media;
  final DateTime? publishedAt;
  final NewsLinkedEntity? compound;
  final NewsLinkedEntity? developer;

  const NewsItem({
    required this.id,
    required this.title,
    required this.body,
    required this.media,
    required this.publishedAt,
    this.compound,
    this.developer,
  });

  factory NewsItem.fromJson(Map<String, dynamic> j) {
    final raw = j['media'];
    final text = (j['content'] ?? j['excerpt']) as String? ?? '';
    return NewsItem(
      id: (j['id'] as num).toInt(),
      title: (j['title'] as String? ?? '').trim(),
      body: text.trim(),
      media: raw is List
          ? raw.whereType<String>().where((u) => u.startsWith('http')).toList()
          : const [],
      publishedAt: DateTime.tryParse(j['published_at'] as String? ?? ''),
      compound: NewsLinkedEntity.fromJson((j['compound'] ?? j['project']) as Map<String, dynamic>?),
      developer: NewsLinkedEntity.fromJson(j['developer'] as Map<String, dynamic>?),
    );
  }

  static bool isVideo(String url) {
    final u = url.toLowerCase().split('?').first;
    return const ['.mp4', '.mov', '.avi', '.mkv', '.webm'].any(u.endsWith);
  }

  bool get hasVideo => media.any(isVideo);

  /// First image if there is one; otherwise nothing (a video url is not a picture).
  String? get cover {
    for (final m in media) {
      if (!isVideo(m)) return m;
    }
    return null;
  }

  /// The article text as paragraphs: blank lines separate them.
  List<String> get paragraphs => body
      .split(RegExp(r'\n\s*\n'))
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .toList();

  /// Single-line preview for rows.
  String get excerpt {
    final t = body.replaceAll(RegExp(r'\s+'), ' ').trim();
    return t.length > 160 ? '${t.substring(0, 157)}…' : t;
  }
}

class NewsApi {
  static const pageSize = 12;
  final ApiClient client;
  NewsApi(this.client);

  Future<List<NewsItem>> list({int page = 1, int? compoundId, int? developerId}) async {
    final res = await client.get(
      '/news',
      queryParams: {
        'summary': 'true',
        'limit': pageSize,
        'page': page,
        if (compoundId != null) 'compound_id': compoundId,
        if (developerId != null) 'developer_id': developerId,
      },
      headers: ApiClient.apiV2,
    );
    final rows = (res.data['data'] as List?) ?? const [];
    return rows
        .whereType<Map<String, dynamic>>()
        .map(NewsItem.fromJson)
        .toList();
  }

  Future<NewsItem> byId(int id) async {
    final res = await client.get('/news/$id', headers: ApiClient.apiV2);
    return NewsItem.fromJson(res.data['data'] as Map<String, dynamic>);
  }
}
