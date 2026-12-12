import 'package:dio/dio.dart';
import '../config.dart';
import '../models/article.dart';
import '../models/briefing.dart';
import '../models/cluster.dart';
import '../models/rewards.dart';
import '../models/stats.dart';
import '../models/widgets_data.dart';

/// Typed client for the News Signal mobile backend (`/api/v1`) — channel 2 of the
/// hybrid model (public feed + secret-backed aggregates). User-owned writes go
/// direct to Supabase elsewhere.
class ApiClient {
  ApiClient({Dio? dio}) : _dio = dio ?? _buildDio();

  static Dio _buildDio() {
    final dio = Dio(BaseOptions(
      baseUrl: Config.apiBase,
      // Generous on mobile: flaky WiFi/cellular + a cold serverless backend can
      // take >15s to establish. Too-tight timeouts turned a slow connection
      // into a hard "Couldn't load" / blank landing.
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 30),
      headers: {'Accept': 'application/json'},
    ));
    // Auto-retry transient network failures (timeout / connection drop) on safe
    // GET reads — up to 2 extra tries with a short backoff. A cold relay/origin
    // first-hit on a flaky WiFi now self-heals instead of surfacing a glitch.
    dio.interceptors.add(InterceptorsWrapper(
      onError: (e, handler) async {
        const transient = {
          DioExceptionType.connectionTimeout,
          DioExceptionType.receiveTimeout,
          DioExceptionType.sendTimeout,
          DioExceptionType.connectionError,
        };
        final opts = e.requestOptions;
        final tries = (opts.extra['retry'] as int?) ?? 0;
        if (transient.contains(e.type) && opts.method == 'GET' && tries < 2) {
          await Future<void>.delayed(Duration(milliseconds: 400 * (tries + 1)));
          opts.extra['retry'] = tries + 1;
          try {
            return handler.resolve(await dio.fetch<dynamic>(opts));
          } on DioException catch (err) {
            return handler.next(err);
          }
        }
        return handler.next(e);
      },
    ));
    return dio;
  }

  final Dio _dio;

  Future<FeedPage> feed({
    String? cursor,
    int limit = 12,
    String? category,
    String? source,
    String? sort,
    String? since,
    bool video = false,
    // User's news segment — the server pre-filters to that region's
    // sources + globals in SQL, so pages arrive dense instead of mostly
    // dropped by the client gate (which still applies for exact country).
    String? region,
    // MULTI/cross-region preference: every selected segment — the server
    // returns the UNION (+ globals). Wins over [region] when non-empty.
    List<String>? regions,
    // STRICT favorites: pages arrive favorites-only from the server (the
    // client gate stays as the enforcement backstop).
    List<String>? sources,
  }) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/feed',
      queryParameters: {
        if (cursor != null) 'cursor': cursor,
        'limit': limit,
        if (category != null) 'category': category,
        if (source != null) 'source': source,
        if (sort != null) 'sort': sort,
        if (since != null) 'since': since,
        if (video) 'video': '1',
        if (regions != null && regions.isNotEmpty)
          'regions': regions.join(',')
        else if (region != null)
          'region': region,
        if (sources != null && sources.isNotEmpty)
          'sources': sources.join(','),
      },
    );
    return FeedPage.fromJson(res.data ?? const {});
  }

  Future<Article?> article(String id) async {
    final res = await _dio.get<Map<String, dynamic>>('/articles/$id');
    final data = res.data?['article'];
    return data == null ? null : Article.fromJson(data as Map<String, dynamic>);
  }

  /// Full-coverage lookup: the multi-source cluster this article belongs
  /// to (null for single-source stories). The endpoint returns a partial
  /// cluster shape — parse defensively, fail to null.
  Future<({String id, String title, int sources})?> clusterForArticle(
      String dbId) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/cluster-for-article',
        queryParameters: {'articleId': dbId},
      );
      final data = res.data?['cluster'];
      if (data is! Map<String, dynamic>) return null;
      final count = (data['articleCount'] as num?)?.toInt() ??
          ((data['sources'] as List?)?.length ?? 0);
      if (count < 2) return null;
      return (
        id: data['id'] as String,
        title: (data['title'] as String?) ?? '',
        sources: count,
      );
    } catch (_) {
      return null;
    }
  }

  Future<List<StoryCluster>> clusters() async {
    final res = await _dio.get<Map<String, dynamic>>('/clusters');
    final list = (res.data?['clusters'] as List?) ?? const [];
    return list
        .map((e) => StoryCluster.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<ClusterDetail?> cluster(String id) async {
    final res = await _dio.get<Map<String, dynamic>>('/clusters/$id');
    final data = res.data;
    if (data == null || data['cluster'] == null) return null;
    final articles = (data['articles'] as List?) ?? const [];
    return ClusterDetail(
      cluster: StoryCluster.fromJson(data['cluster'] as Map<String, dynamic>),
      articles: articles
          .map((e) => Article.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Future<WidgetsData> widgets() async {
    final res = await _dio.get<Map<String, dynamic>>('/widgets');
    return WidgetsData.fromJson(res.data ?? const {});
  }

  Future<CorpusStats> stats() async {
    final res = await _dio.get<Map<String, dynamic>>('/stats');
    return CorpusStats.fromJson(
        (res.data?['stats'] as Map<String, dynamic>?) ?? const {});
  }

  /// Distinct article source names, most frequent first — for the News Feed
  /// source picker. Pairs with feed(source: ...).
  Future<List<String>> sources({int limit = 50}) async {
    final res = await _dio.get<Map<String, dynamic>>('/sources',
        queryParameters: {'limit': limit});
    final list = (res.data?['sources'] as List?) ?? const [];
    return list
        .map((e) => (e as Map<String, dynamic>)['source']?.toString() ?? '')
        .where((s) => s.isNotEmpty)
        .toList();
  }

  /// The FULL ingest roster (every publisher News Signal carries), not just the
  /// sources currently in the corpus — for pickers like "Favorite your
  /// publishers" that must offer a location's complete roster.
  Future<List<String>> publishers() async {
    final res = await _dio.get<Map<String, dynamic>>('/publishers');
    final list = (res.data?['publishers'] as List?) ?? const [];
    return list.map((e) => e.toString()).where((s) => s.isNotEmpty).toList();
  }

  /// Classifier deltas from the Control panel (custom sources, region
  /// re-tags, flagship forces) — merged over the built-in gate at startup.
  Future<Map<String, dynamic>> sourceMap() async {
    final res = await _dio.get<Map<String, dynamic>>('/source-map');
    return res.data ?? const {};
  }

  /// Remote product settings (feature switches, feed composition) from the
  /// Control panel — merged over compiled defaults at startup.
  Future<Map<String, dynamic>> appSettings() async {
    final res = await _dio.get<Map<String, dynamic>>('/app-settings');
    return res.data ?? const {};
  }

  /// Fire-and-forget launch ping so the Control panel can see which app
  /// versions are actually in the field before tightening the min-version
  /// gate. Never surfaces an error.
  Future<void> reportVersion(String version, String platform) async {
    try {
      await _dio.post<Map<String, dynamic>>(
        '/telemetry/version',
        data: {'v': version, 'platform': platform},
      );
    } catch (_) {
      // Telemetry is best-effort.
    }
  }

  /// Latest daily briefing for a region edition (server falls back to
  /// Worldwide when that region has none yet).
  Future<DailyBriefing?> briefing({String? region}) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/briefing',
      queryParameters: {
        if (region != null && region.isNotEmpty) 'region': region,
      },
    );
    final b = res.data?['briefing'];
    return b == null ? null : DailyBriefing.fromJson(b as Map<String, dynamic>);
  }

  Future<List<TrendingTopic>> trending({String? region}) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/right-rail',
      queryParameters: {
        if (region != null && region.isNotEmpty) 'region': region,
      },
    );
    final list = (res.data?['trending'] as List?) ?? const [];
    return list
        .map((e) => TrendingTopic.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Full-text search. Empty for queries under 2 chars.
  Future<List<Article>> search(String query, {int limit = 20}) async {
    final q = query.trim();
    if (q.length < 2) return const [];
    final res = await _dio.get<Map<String, dynamic>>(
      '/search',
      queryParameters: {'q': q, 'limit': limit},
    );
    final list = (res.data?['results'] as List?) ?? const [];
    return list
        .map((e) => Article.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// One page of a category feed (used by the topic screen). No cursor yet.
  /// [sources]/[regions] push the user's strict favorites + scopes into the
  /// server so pages arrive pre-filtered (For You rail).
  Future<List<Article>> categoryFeed(String slug,
      {int limit = 20, List<String>? sources, List<String>? regions}) async {
    final page = await feed(
        category: slug, limit: limit, sources: sources, regions: regions);
    return page.items;
  }

  /// Reader-rewards summary (balance, missions, funded offers, redemption
  /// history) for the signed-in user. Requires the Supabase bearer token —
  /// the reward tables are server-only (RLS denies direct client access).
  Future<RewardsSummary> rewards(String jwt) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/rewards',
      options: Options(headers: {'Authorization': 'Bearer $jwt'}),
    );
    return RewardsSummary.fromJson(res.data ?? const {});
  }

  /// Request a pending redemption for a funded offer. Returns the server
  /// error code ('offer_unavailable' | 'insufficient_points') on a 409, or
  /// null on success.
  Future<String?> requestRedemption(String jwt, String offerId) async {
    try {
      await _dio.post<Map<String, dynamic>>(
        '/rewards/redemptions',
        data: {'offerId': offerId},
        options: Options(headers: {'Authorization': 'Bearer $jwt'}),
      );
      return null;
    } on DioException catch (e) {
      final msg = (e.response?.data is Map)
          ? (e.response!.data as Map)['error']?.toString()
          : null;
      return msg ?? 'request_failed';
    }
  }

  /// Batch fetch by DB uuid (used by Saved) — one request for all bookmarks.
  Future<List<Article>> articlesByIds(List<String> ids) async {
    if (ids.isEmpty) return const [];
    final res = await _dio.get<Map<String, dynamic>>(
      '/articles',
      queryParameters: {'ids': ids.join(',')},
    );
    final list = (res.data?['articles'] as List?) ?? const [];
    return list
        .map((e) => Article.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
