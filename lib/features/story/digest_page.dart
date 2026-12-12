import 'package:dio/dio.dart' show DioException;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/feed_controller.dart' show apiClientProvider;
import '../../models/article.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../utils/interleave.dart' show throttleVideoCards;
import '../feed/widgets/card_extras.dart' show FadeSlideIn;
import '../feed/widgets/feed_filters.dart';
import '../feed/widgets/feed_pattern.dart';
import '../shell/app_bottom_nav.dart' show LandingBottomNav;
import 'landing_header.dart';

/// In-app landing for the ▶×3 digest push — the FULL group of stories the
/// notification listed, rendered EXACTLY like the FEED tab (owner ruling
/// 2026-10-27: the Feed page's thumbnail/card style, not Home's) via the
/// shared newsFeedCard template: Overlay hero, 6-step cycle, 2-up pairs,
/// fade-slide entrances. A TOP-LEVEL route (outside the shell) so it can
/// never stack on the Feed branch; the footer tabs are drawn by
/// [LandingBottomNav] (router.dart /digest).
class DigestPage extends ConsumerStatefulWidget {
  const DigestPage({super.key, required this.ids});

  /// Comma-separated article ids (external_id ?? uuid) from the push payload.
  final String ids;

  @override
  ConsumerState<DigestPage> createState() => _DigestPageState();
}

class _DigestPageState extends ConsumerState<DigestPage> {
  final _scroll = ScrollController();
  List<Article>? _articles;
  bool _loading = true;
  // Non-null when we got nothing AND couldn't reach the server (timeout/offline)
  // — a retryable connection error, distinct from "all stories purged" (_empty).
  Object? _loadError;
  // View layout (same options as the Feed). No time filter: the pushed GROUP is
  // a fixed set, so "past hour/week" has nothing to narrow.
  FeedView _view = FeedView.mixed;
  // Infinite personalised feed below the pushed group (owner 2026-12-12) — the
  // digest is now a continuous Feed stream that scrolls forever + carries ads.
  List<Article> _more = const [];
  String? _cursor;
  bool _hasMore = true;
  bool _loadingMore = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.hasClients &&
          _scroll.position.pixels >= _scroll.position.maxScrollExtent - 600) {
        _fetchFeed(append: true);
      }
    });
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    final ids = widget.ids
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .take(10)
        .toList();
    final api = ref.read(apiClientProvider);
    Object? netError;
    // Fetch in parallel; a purged story (404) simply drops off the list, but a
    // failure to REACH the server (no response) is remembered so we can show a
    // retryable connection error instead of the misleading "stories purged".
    final results = await Future.wait(
      ids.map((id) async {
        try {
          return await api.article(id);
        } on DioException catch (e) {
          if (e.response == null) netError = e;
          return null;
        } catch (_) {
          return null;
        }
      }),
    );
    if (!mounted) return;
    final arts = results.whereType<Article>().toList();
    setState(() {
      _articles = arts;
      _loadError = (arts.isEmpty && netError != null) ? netError : null;
      _loading = false;
    });
    if (arts.isNotEmpty) {
      _cursor = null;
      _hasMore = true;
      await _fetchFeed();
    }
  }

  /// The infinite personalised feed below the pushed group, paginated.
  /// [append] loads the next page via the cursor; otherwise resets.
  Future<void> _fetchFeed({bool append = false}) async {
    if (append && (_loadingMore || !_hasMore)) return;
    if (append && mounted) setState(() => _loadingMore = true);
    try {
      final page =
          await ref.read(apiClientProvider).feed(limit: 15, cursor: append ? _cursor : null);
      if (!mounted) return;
      final seen = <String>{
        ...(_articles ?? const <Article>[]).map((m) => m.id),
        if (append) ..._more.map((m) => m.id),
      };
      final fresh =
          page.items.where((m) => !seen.contains(m.id)).cast<Article>().toList();
      setState(() {
        _more = append ? [..._more, ...fresh] : fresh;
        _cursor = page.nextCursor;
        _hasMore = page.nextCursor != null;
        _loadingMore = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final articles = _articles ?? const <Article>[];
    return Scaffold(
      backgroundColor: c.bg,
      // Footer tabs on the landing (owner 2026-11-25) via the shared
      // LandingBottomNav. DigestPage is a top-level route, so the Feed tab is
      // never polluted.
      bottomNavigationBar: const LandingBottomNav(),
      body: RefreshIndicator.adaptive(
        onRefresh: _load,
        child: _loading
            ? _loadingView(c)
            : _loadError != null
                ? _connectionError(c)
                : articles.isEmpty
                    ? _empty(c)
                    : _feed(context, c, articles),
      ),
    );
  }

  /// The digest landing = ONE continuous Feed-rhythm stream (owner 2026-12-12):
  /// the pushed GROUP leads, then the personalised feed flows below it
  /// infinitely (scroll-to-load-more) in the Feed-tab cadence. No-photo stories
  /// pool into "More headlines" (standing order). AD-READY: interleave an ad row
  /// into `rows` here when Phase-1 ads ship.
  Widget _feed(BuildContext context, NewsSignalColors c, List<Article> articles) {
    // The pushed group leads; the infinite feed continues below — one stream.
    final combined = [...articles, ..._more];
    final videoOk = throttleVideoCards(combined);
    final split = splitForHeadlines(combined);
    final imageless = split.imageless;
    final rows = planFeedRows(split.withImage);
    final mixed = _view == FeedView.mixed;

    return CustomScrollView(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      slivers: [
        landingHeader(context,
            eyebrow:
                '${articles.length} ${articles.length == 1 ? 'story' : 'stories'}',
            title: 'Fresh Stories',
            actions: [
              FeedViewButton(
                  current: _view, onSelected: (v) => setState(() => _view = v)),
            ]),
        if (mixed)
          SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (context, i) {
              final row = rows[i];
              return FadeSlideIn(
                key: ValueKey(row.first.id),
                child: row.length == 2
                    ? feedPairRow(context, row)
                    : newsFeedCard(i, row.first,
                        flushBelow: newsFeedFlushBelow(rows, i),
                        videoOk: videoOk.contains(row.first.id)),
              );
            },
          )
        else
          feedViewSliver(_view, split.withImage),
        if (imageless.isNotEmpty)
          SliverToBoxAdapter(child: moreHeadlinesBlock(context, imageless)),
        // Infinite-scroll loader / tail.
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.xl),
            child: _hasMore
                ? const Center(child: CircularProgressIndicator.adaptive())
                : const SizedBox(height: AppSpace.lg),
          ),
        ),
      ],
    );
  }

  // Keep the branded header on screen while loading — a bare spinner on a white
  // Scaffold read as a "blank" screen on a slow connection.
  Widget _loadingView(NewsSignalColors c) {
    return CustomScrollView(
      slivers: [
        landingHeader(context, eyebrow: 'Fresh', title: 'Fresh Stories'),
        const SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: CircularProgressIndicator()),
        ),
      ],
    );
  }

  // Couldn't reach the server (timeout/offline) — retryable. Distinct from
  // _empty (the stories themselves are genuinely gone).
  Widget _connectionError(NewsSignalColors c) {
    return CustomScrollView(
      slivers: [
        landingHeader(context, eyebrow: 'Fresh', title: 'Fresh Stories'),
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.wifi_off_rounded, size: 40, color: c.textFaint),
                  const SizedBox(height: AppSpace.md),
                  Text("Couldn't load these stories.",
                      textAlign: TextAlign.center,
                      style: AppText.headline.copyWith(color: c.text)),
                  const SizedBox(height: AppSpace.sm),
                  Text('Check your connection and try again.',
                      textAlign: TextAlign.center,
                      style: AppText.body.copyWith(color: c.textSecondary)),
                  const SizedBox(height: AppSpace.lg),
                  FilledButton(
                    onPressed: _load,
                    style: FilledButton.styleFrom(backgroundColor: c.brand),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _empty(NewsSignalColors c) {
    return CustomScrollView(
      slivers: [
        landingHeader(context, eyebrow: 'Fresh', title: 'Fresh Stories'),
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.history_toggle_off, size: 40, color: c.textFaint),
                  const SizedBox(height: AppSpace.md),
                  Text('These stories have left the fresh window.',
                      textAlign: TextAlign.center,
                      style: AppText.body.copyWith(color: c.textSecondary)),
                  const SizedBox(height: AppSpace.sm),
                  TextButton(
                    onPressed: () => context.go('/'),
                    child: const Text('Open the feed'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
