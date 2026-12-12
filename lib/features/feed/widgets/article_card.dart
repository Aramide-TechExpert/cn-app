import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/article.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/tokens.dart';
import '../../../utils/format.dart';
import '../../../utils/link_out.dart';
import 'article_actions.dart';
import 'signal_badges.dart';

/// Compact, edge-to-edge row card (mirrors the web `row` variant): square
/// thumbnail + title + meta, full-width with a hairline divider. Tap link-outs;
/// long-press opens the native action sheet.
class ArticleCard extends ConsumerWidget {
  const ArticleCard({super.key, required this.article, this.showDivider = true});

  final Article article;
  final bool showDivider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;

    return Column(
      children: [
        InkWell(
          onTap: () => openArticle(article.sourceUrl, track: article),
          onLongPress: () => showArticleActions(context, ref, article),
          child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.lg, vertical: AppSpace.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Thumb(article: article),
                const SizedBox(width: AppSpace.md),
                // Right column: source · title · excerpt · signals · engagement,
                // all left-aligned. Thumbnail keeps a fixed height (top-aligned).
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SourceLine(article: article),
                      const SizedBox(height: 6),
                      Text(article.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.bodyStrong
                              .copyWith(color: c.text, height: 1.3)),
                      if (article.blurb != null) ...[
                        const SizedBox(height: 4),
                        Text(article.blurb!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.body
                                .copyWith(color: c.textSecondary)),
                      ],
                      const SizedBox(height: 8),
                      SignalRow(article: article),
                      const SizedBox(height: 8),
                      Text(readTime(article.readingMinutes),
                          style: AppText.caption.copyWith(color: c.textFaint)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (showDivider) Divider(height: 1, thickness: 1, color: c.border),
      ],
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.article});
  final Article article;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      width: 112,
      height: 104, // fixed, top-aligned — no longer stretched to the text height
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (article.hasImage)
            CachedNetworkImage(
              imageUrl: article.image,
              fit: BoxFit.cover,
              placeholder: (_, __) => Container(color: c.bgInset),
              errorWidget: (_, __, ___) => _Monogram(source: article.source),
            )
          else
            _Monogram(source: article.source),
          if (article.isBreaking)
            Positioned(
              top: 4,
              left: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                color: c.breaking,
                child: const Text('LIVE',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w800)),
              ),
            ),
        ],
      ),
    );
  }
}

class _Monogram extends StatelessWidget {
  const _Monogram({required this.source});
  final String source;

  @override
  Widget build(BuildContext context) {
    final hue = hueFromString(source).toDouble();
    return Container(
      color: HSLColor.fromAHSL(1, hue, 0.5, 0.4).toColor(),
      alignment: Alignment.center,
      child: Text(initialOf(source),
          style: const TextStyle(
              color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
    );
  }
}
