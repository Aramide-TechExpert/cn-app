import 'package:flutter/material.dart';

import '../../../models/article.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/tokens.dart';
import 'card_extras.dart' show FadeSlideIn;
import 'card_variants.dart';
import 'magazine_card.dart';

/// The feed layout modes, shared by the Feed tab, Home, AND the push landings.
/// (Lives here, not in discover_page, so the landings can reuse it without
/// importing DiscoverPage — the locked-landing rule forbids that import.)
enum FeedView { mixed, magazine, grid, list }

IconData feedViewIcon(FeedView v) => switch (v) {
      FeedView.mixed => Icons.dashboard_outlined,
      FeedView.magazine => Icons.view_agenda_outlined,
      FeedView.grid => Icons.grid_view,
      FeedView.list => Icons.view_headline,
    };

/// Renders [items] in a NON-mixed view (list / magazine / grid) as ONE sliver.
/// FeedView.mixed is handled by each surface's own cadence (the Feed rhythm or
/// a landing's locked slider+pairs), so it returns an empty sliver here.
Widget feedViewSliver(FeedView view, List<Article> items) {
  switch (view) {
    case FeedView.list:
      return SliverList.builder(
        itemCount: items.length,
        itemBuilder: (context, i) => FadeSlideIn(
            key: ValueKey(items[i].id), child: ListCard(article: items[i])),
      );
    case FeedView.magazine:
      return SliverList.builder(
        itemCount: items.length,
        itemBuilder: (context, i) => FadeSlideIn(
            key: ValueKey(items[i].id), child: MagazineCard(article: items[i])),
      );
    case FeedView.grid:
      return SliverPadding(
        padding: const EdgeInsets.all(AppSpace.lg),
        sliver: SliverGrid(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: AppSpace.lg,
            crossAxisSpacing: AppSpace.lg,
            childAspectRatio: 0.6,
          ),
          delegate: SliverChildBuilderDelegate(
            (context, i) => FadeSlideIn(
                key: ValueKey(items[i].id),
                child: CompactCard(article: items[i], width: double.infinity)),
            childCount: items.length,
          ),
        ),
      );
    case FeedView.mixed:
      return const SliverToBoxAdapter(child: SizedBox.shrink());
  }
}

/// The "view layout" app-bar popup (Mixed · Magazine · Grid · List).
class FeedViewButton extends StatelessWidget {
  const FeedViewButton(
      {super.key, required this.current, required this.onSelected});
  final FeedView current;
  final ValueChanged<FeedView> onSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    PopupMenuItem<FeedView> item(FeedView v, String label) {
      final sel = current == v;
      return PopupMenuItem(
        value: v,
        child: Row(children: [
          Icon(feedViewIcon(v),
              size: 18, color: sel ? c.brand : c.textSecondary),
          const SizedBox(width: AppSpace.md),
          Text(label,
              style: AppText.body.copyWith(
                  color: sel ? c.brand : c.text,
                  fontWeight: sel ? FontWeight.w700 : FontWeight.w500)),
        ]),
      );
    }

    return PopupMenuButton<FeedView>(
      tooltip: 'View',
      icon: Icon(feedViewIcon(current), color: c.text),
      onSelected: onSelected,
      itemBuilder: (_) => [
        item(FeedView.mixed, 'Mixed'),
        item(FeedView.magazine, 'Magazine'),
        item(FeedView.grid, 'Grid'),
        item(FeedView.list, 'List'),
      ],
    );
  }
}

/// The "time period" app-bar popup (Any time · Past hour · Past 24h · Past week).
/// The value is the `since` token ('' | '1h' | '24h' | '7d'); '' → null (Any time).
class FeedTimeButton extends StatelessWidget {
  const FeedTimeButton(
      {super.key, required this.since, required this.onChanged});
  final String? since;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    PopupMenuItem<String> item(String value, String label) {
      final sel = (since ?? '') == value;
      return PopupMenuItem(
        value: value,
        child: Row(children: [
          Icon(sel ? Icons.check : Icons.schedule,
              size: 18, color: sel ? c.brand : c.textSecondary),
          const SizedBox(width: AppSpace.md),
          Text(label,
              style: AppText.body.copyWith(
                  color: sel ? c.brand : c.text,
                  fontWeight: sel ? FontWeight.w700 : FontWeight.w500)),
        ]),
      );
    }

    return PopupMenuButton<String>(
      tooltip: 'Time period',
      icon: Icon(Icons.history, color: since != null ? c.brand : c.text),
      onSelected: (v) => onChanged(v.isEmpty ? null : v),
      itemBuilder: (_) => [
        item('', 'Any time'),
        item('1h', 'Past hour'),
        item('24h', 'Past 24 hours'),
        item('7d', 'Past week'),
      ],
    );
  }
}
