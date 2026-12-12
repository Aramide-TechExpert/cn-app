import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/article.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/tokens.dart';
import '../../../utils/format.dart';
import '../../../utils/link_out.dart';
import '../../../utils/remote_settings.dart';
import 'article_actions.dart';
import 'card_extras.dart';
import 'inline_video.dart';
import 'signal_badges.dart';

// ── shared image cover (network image or branded fallback), square corners ──
// The fallback is a DELIBERATE branded placeholder — a source-tinted gradient
// with the publisher monogram + name — not a bare colour box. It shows both
// when an article has no image AND when the thumbnail URL fails to load (some
// publishers, e.g. Bloomberg / Fox, hotlink-protect their CDN images so they
// 403 in-app). Making it look intentional keeps the feed/landing templates
// coherent regardless of which sources' images load. Proper fix (a server-side
// image proxy) is deferred — it would add Supabase/Vercel egress, which is the
// metric currently over budget (2026-11-27).
Widget _brandedCover(BuildContext context, Article a) {
  final hue = hueFromString(a.source).toDouble();
  final top = HSLColor.fromAHSL(1, hue, 0.45, 0.42).toColor();
  final bottom = HSLColor.fromAHSL(1, hue, 0.5, 0.28).toColor();
  return DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [top, bottom],
      ),
    ),
    child: Stack(fit: StackFit.expand, children: [
      // soft corner sheen so the tile reads as designed, not empty
      // (mirrors the web OptimizedImage fallback for cross-platform parity)
      DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.topLeft,
            radius: 1.1,
            colors: [Colors.white.withValues(alpha: 0.16), Colors.transparent],
            stops: const [0.0, 0.6],
          ),
        ),
      ),
      Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
          Text(initialOf(a.source),
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 38,
                  fontWeight: FontWeight.w800,
                  height: 1.0)),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(a.source,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.3)),
          ),
        ],
        ),
      ),
    ]),
  );
}

Widget _cover(BuildContext context, Article a, {BoxFit fit = BoxFit.cover}) {
  final c = context.colors;
  if (!a.hasImage) return _brandedCover(context, a);
  return CachedNetworkImage(
    imageUrl: a.image,
    fit: fit,
    placeholder: (_, __) => Container(color: c.bgInset),
    errorWidget: (_, __, ___) => _brandedCover(context, a),
  );
}

// Animated pulsing BREAKING badge (see card_extras.dart).
Widget _breaking(BuildContext context) => const LiveBadge();

/// Reading-time pill positioned at the image's bottom-right (feed cards).
Widget _readTimeOverlay(Article a) => Positioned(
      right: AppSpace.sm,
      bottom: AppSpace.sm,
      child: ReadingTimeBadge(minutes: a.readingMinutes),
    );

/// Optional "Gaining attention" line shown under the signal row.
Widget _attention(Article a) => GainingAttention.qualifies(a)
    ? const Padding(
        padding: EdgeInsets.only(top: 6),
        child: GainingAttention(),
      )
    : const SizedBox.shrink();

/// SPLIT — horizontal magazine card: a landscape image on one side, text on the
/// other. The side alternates (web "magazine-alternating") so consecutive split
/// cards mirror each other — a distinct shape from the vertical image-top cards.
class SplitCard extends ConsumerWidget {
  const SplitCard(
      {super.key,
      required this.article,
      this.imageRight = false,
      this.flushBelow = false});
  final Article article;
  final bool imageRight;
  /// When true (two stacked big image cards) nothing is drawn below this card so
  /// they sit edge to edge. Otherwise the grey band separates it from the next.
  final bool flushBelow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final image = ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 132,
        height: 112,
        child: Stack(fit: StackFit.expand, children: [
          _cover(context, article),
          if (article.isBreaking)
            Positioned(top: 0, left: 0, child: _breaking(context)),
        ]),
      ),
    );
    final text = Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SignalRow(article: article),
          const SizedBox(height: 6),
          Text(article.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppText.bodyStrong.copyWith(color: c.text, height: 1.3)),
          if (article.blurb != null) ...[
            const SizedBox(height: 4),
            Text(article.blurb!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.body.copyWith(color: c.textSecondary)),
          ],
          const SizedBox(height: 6),
          SourceLine(article: article),
        ],
      ),
    );
    return Column(children: [
      InkWell(
        onTap: () => openArticle(article.sourceUrl, track: article),
        onLongPress: () => showArticleActions(context, ref, article),
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.lg, vertical: AppSpace.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: imageRight
                ? [text, const SizedBox(width: AppSpace.md), image]
                : [image, const SizedBox(width: AppSpace.md), text],
          ),
        ),
      ),
      _sep(context, flushBelow),
    ]);
  }
}

Widget _divider(BuildContext context) =>
    Divider(height: 1, thickness: 1, color: context.colors.border);

/// Separator below a big IMAGE card: the grey band (a section break after the
/// substantial image cards), unless [flush] (two stacked big image cards) — then
/// nothing, so they sit edge to edge. Compact/text cards use the thin hairline.
Widget _sep(BuildContext context, bool flush) =>
    flush ? const SizedBox.shrink() : const BlockDivider();

const _bodyPad =
    EdgeInsets.fromLTRB(AppSpace.lg, AppSpace.md, AppSpace.lg, AppSpace.lg);

/// DEFAULT — full-width square card: full-bleed image, signals, title, source.
class DefaultCard extends ConsumerWidget {
  const DefaultCard({super.key, required this.article, this.flushBelow = false});
  final Article article;
  /// When true (two stacked big image cards) nothing is drawn below this card so
  /// they sit edge to edge. Otherwise the grey band separates it from the next.
  final bool flushBelow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    return Column(children: [
      InkWell(
        onTap: () => openArticle(article.sourceUrl, track: article),
        onLongPress: () => showArticleActions(context, ref, article),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(fit: StackFit.expand, children: [
                _cover(context, article),
                _readTimeOverlay(article),
                if (article.isBreaking)
                  Positioned(top: 0, left: 0, child: _breaking(context)),
              ]),
            ),
            Padding(
              padding: _bodyPad,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SignalRow(article: article),
                  _attention(article),
                  const SizedBox(height: AppSpace.sm),
                  Text(article.title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.headline
                          .copyWith(color: c.text, fontSize: 16)),
                  if (article.blurb != null) ...[
                    const SizedBox(height: 6),
                    Text(article.blurb!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.body.copyWith(color: c.textSecondary)),
                  ],
                  const SizedBox(height: AppSpace.sm),
                  SourceLine(article: article),
                ],
              ),
            ),
          ],
        ),
      ),
      _sep(context, flushBelow),
    ]);
  }
}

/// WIDE — prominent feature: short 2:1 image, larger title + summary.
class WideCard extends ConsumerWidget {
  const WideCard({super.key, required this.article, this.flushBelow = false});
  final Article article;
  /// When true (two stacked big image cards) nothing is drawn below this card so
  /// they sit edge to edge. Otherwise the grey band separates it from the next.
  final bool flushBelow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    return Column(children: [
      InkWell(
        onTap: () => openArticle(article.sourceUrl, track: article),
        onLongPress: () => showArticleActions(context, ref, article),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 2 / 1,
              child: Stack(fit: StackFit.expand, children: [
                _cover(context, article),
                _readTimeOverlay(article),
                if (article.isBreaking)
                  Positioned(top: 0, left: 0, child: _breaking(context)),
              ]),
            ),
            Padding(
              padding: _bodyPad,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SignalRow(article: article),
                  _attention(article),
                  const SizedBox(height: AppSpace.sm),
                  Text(article.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.title
                          .copyWith(color: c.text, fontSize: 20, height: 1.2)),
                  if (article.blurb != null) ...[
                    const SizedBox(height: 6),
                    Text(article.blurb!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.body.copyWith(color: c.textSecondary)),
                  ],
                  const SizedBox(height: AppSpace.sm),
                  SourceLine(article: article),
                ],
              ),
            ),
          ],
        ),
      ),
      _sep(context, flushBelow),
    ]);
  }
}

/// FEATURED — text-only square card with a "Why it matters" callout.
class FeaturedCard extends ConsumerWidget {
  const FeaturedCard({super.key, required this.article});
  final Article article;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    return Column(children: [
      InkWell(
        onTap: () => openArticle(article.sourceUrl, track: article),
        onLongPress: () => showArticleActions(context, ref, article),
        child: Container(
          width: double.infinity,
          color: c.bgInset,
          padding: _bodyPad,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                  color: c.brand,
                  child: const Text('FEATURED',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4)),
                ),
                const SizedBox(width: 6),
                Expanded(child: SignalRow(article: article)),
              ]),
              const SizedBox(height: AppSpace.sm),
              Text(article.title,
                  style: AppText.headline.copyWith(color: c.text, fontSize: 16)),
              if (article.blurb != null) ...[
                const SizedBox(height: 6),
                Text(article.blurb!,
                    style: AppText.body.copyWith(color: c.textSecondary)),
              ],
              if ((article.whyItMatters ?? '').isNotEmpty) ...[
                const SizedBox(height: AppSpace.md),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpace.md),
                  color: c.brandSoft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('WHY IT MATTERS',
                          style: TextStyle(
                              color: c.brand,
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4)),
                      const SizedBox(height: 4),
                      Text(article.whyItMatters!,
                          style: AppText.body.copyWith(color: c.text)),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpace.md),
              SourceLine(article: article),
            ],
          ),
        ),
      ),
      _divider(context),
    ]);
  }
}

/// VIDEO — full-width square card with a play overlay + VIDEO tag.
class VideoCard extends ConsumerWidget {
  const VideoCard({super.key, required this.article, this.flushBelow = false});
  final Article article;
  /// When true (two stacked big image cards) nothing is drawn below this card so
  /// they sit edge to edge. Otherwise the grey band separates it from the next.
  final bool flushBelow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    return Column(children: [
      // Media: stream inline when the source carries a self-hosted video,
      // otherwise a link-out poster with the VIDEO tag + play overlay.
      // Remote videos switch is strict: off = no playback anywhere, poster only.
      if (article.hasPlayableVideo && remote.videos)
        // News-video preview: 4s once, then the "Watch on <source>" end
        // card that links out to the publisher story.
        InlineVideo(
            article: article,
            previewLoop: const Duration(seconds: 4),
            endCard: true)
      else
        InkWell(
          onTap: () => openArticle(article.sourceUrl, track: article),
          onLongPress: () => showArticleActions(context, ref, article),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(fit: StackFit.expand, children: [
              _cover(context, article),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.center,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Colors.black45],
                  ),
                ),
              ),
              const Center(
                  child: Icon(Icons.play_circle_fill,
                      size: 52, color: Colors.white)),
              Positioned(
                top: 0,
                left: 0,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  color: Colors.black.withValues(alpha: 0.6),
                  child: const Text('VIDEO',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4)),
                ),
              ),
            ]),
          ),
        ),
      InkWell(
        onTap: () => openArticle(article.sourceUrl, track: article),
        onLongPress: () => showArticleActions(context, ref, article),
        child: Padding(
          padding: _bodyPad,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SignalRow(article: article),
              _attention(article),
              const SizedBox(height: AppSpace.sm),
              Text(article.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style:
                      AppText.headline.copyWith(color: c.text, fontSize: 16)),
              if (article.blurb != null) ...[
                const SizedBox(height: 6),
                Text(article.blurb!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.body.copyWith(color: c.textSecondary)),
              ],
              const SizedBox(height: AppSpace.sm),
              SourceLine(article: article),
            ],
          ),
        ),
      ),
      _sep(context, flushBelow),
    ]);
  }
}

/// LIST — the T1 text card for a no-photo story: real source logo + name on the
/// left, impact + trust badges pinned to the RIGHT, title, (blurb), meta.
/// [compact] = the dense 2-up grid cell (no blurb, no divider, fills its column)
/// used by the pooled "More headlines" block; the full variant is full-width.
class ListCard extends ConsumerWidget {
  const ListCard({super.key, required this.article, this.compact = false});
  final Article article;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final card = InkWell(
      onTap: () => openArticle(article.sourceUrl, track: article),
      onLongPress: () => showArticleActions(context, ref, article),
      child: Padding(
        padding: EdgeInsets.symmetric(
            horizontal: compact ? AppSpace.md : AppSpace.lg,
            vertical: AppSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: the REAL publisher logo (favicon, monogram fallback) +
            // name on the left; impact + trust pinned to the right.
            Row(children: [
              SourceFavicon(
                  url: article.sourceUrl, source: article.source, size: 18),
              const SizedBox(width: 7),
              Expanded(
                child: Text(article.source,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.bodyStrong
                        .copyWith(color: c.text, fontSize: 12.5)),
              ),
              const SizedBox(width: 6),
              ImpactBadge(impact: article.impact),
              if ((article.trustScore ?? 0) > 0) ...[
                const SizedBox(width: 4),
                TrustPill(score: article.trustScore),
              ],
            ]),
            const SizedBox(height: 8),
            Text(article.title,
                maxLines: compact ? 3 : 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.bodyStrong.copyWith(color: c.text)),
            if (!compact && article.blurb != null) ...[
              const SizedBox(height: 4),
              Text(article.blurb!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.body.copyWith(color: c.textSecondary)),
            ],
            const SizedBox(height: 6),
            SourceLine(article: article, showReadTime: true, showSource: false),
          ],
        ),
      ),
    );
    // Compact grid cell: no divider/outer column — the 2-up grid draws its own.
    if (compact) return card;
    return Column(children: [card, _divider(context)]);
  }
}

/// COMPACT — fixed-width square rail card: image + title + source.
class CompactCard extends ConsumerWidget {
  const CompactCard({super.key, required this.article, this.width = 200});
  final Article article;
  final double width;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    return SizedBox(
      width: width,
      child: InkWell(
        onTap: () => openArticle(article.sourceUrl, track: article),
        onLongPress: () => showArticleActions(context, ref, article),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(fit: StackFit.expand, children: [
                _cover(context, article),
                if (article.isBreaking)
                  Positioned(top: 0, left: 0, child: _breaking(context)),
              ]),
            ),
            const SizedBox(height: 6),
            Text(article.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.bodyStrong.copyWith(color: c.text, fontSize: 14)),
            if (article.blurb != null) ...[
              const SizedBox(height: 3),
              Text(article.blurb!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.caption.copyWith(color: c.textSecondary)),
            ],
            const SizedBox(height: 4),
            SourceLine(article: article),
          ],
        ),
      ),
    );
  }
}

/// VERTICAL — 9:16 square reels card: full-bleed + overlay.
class VerticalCard extends ConsumerWidget {
  const VerticalCard(
      {super.key, required this.article, this.width = 150, this.onTap});
  final Article article;
  final double width;
  /// When set (Shorts rail), tapping the card runs this (open full reel) instead
  /// of toggling the inline preview's play/pause.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overlay = Positioned(
      left: AppSpace.sm,
      right: AppSpace.sm,
      bottom: AppSpace.sm,
      child: IgnorePointer(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(article.source,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.caption
                    .copyWith(color: Colors.white.withValues(alpha: 0.85))),
            const SizedBox(height: 2),
            Text(article.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.caption
                    .copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
            if (article.blurb != null) ...[
              const SizedBox(height: 2),
              Text(article.blurb!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.caption.copyWith(
                      color: Colors.white.withValues(alpha: 0.82),
                      fontSize: 11)),
            ],
          ],
        ),
      ),
    );
    // Real video → autoplaying inline player (Shorts); else link-out poster.
    // Same strict remote switch as the feed cards: off = poster, no playback.
    if (article.hasPlayableVideo && remote.videos) {
      return SizedBox(
        width: width,
        child: GestureDetector(
          onTap: onTap,
          child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Stack(children: [
            InlineVideo(
                article: article,
                aspectRatio: 9 / 16,
                tapToToggle: onTap == null,
                previewLoop: const Duration(seconds: 4)),
            const Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.center,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black87],
                      stops: [0.55, 1.0],
                    ),
                  ),
                ),
              ),
            ),
            overlay,
          ]),
          ),
        ),
      );
    }
    return SizedBox(
      width: width,
      child: InkWell(
        onTap: () => openArticle(article.sourceUrl, track: article),
        onLongPress: () => showArticleActions(context, ref, article),
        child: AspectRatio(
          aspectRatio: 9 / 16,
          child: Stack(fit: StackFit.expand, children: [
            _cover(context, article),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Colors.black87],
                  stops: [0.45, 1.0],
                ),
              ),
            ),
            const Center(
                child: Icon(Icons.play_circle_fill,
                    size: 38, color: Colors.white)),
            if (article.isBreaking)
              Positioned(top: 0, left: 0, child: _breaking(context)),
            overlay,
          ]),
        ),
      ),
    );
  }
}
