import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/feed_controller.dart' show apiClientProvider;
import '../../data/rewards_controller.dart';
import '../../models/rewards.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// Reader Rewards tab — the reader's points balance, missions, redeemable
/// offers, and redemption history. Earning (AdMob rewarded ads) is disabled
/// server-side for now, so this shows a zeroed balance + "opens soon" note
/// until the owner turns it on; the screen is otherwise fully wired.
class RewardsPage extends ConsumerWidget {
  const RewardsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final async = ref.watch(rewardsProvider);
    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        surfaceTintColor: Colors.transparent,
        title: Text('Rewards', style: AppText.title.copyWith(color: c.text)),
      ),
      body: RefreshIndicator.adaptive(
        onRefresh: () async {
          ref.invalidate(rewardsProvider);
          await ref.read(rewardsProvider.future).catchError((_) => null);
        },
        child: async.when(
          loading: () => const _Fill(child: Center(child: CircularProgressIndicator())),
          error: (_, __) => _Fill(child: _error(context, ref, c)),
          data: (summary) => summary == null
              ? _Fill(child: _signedOut(context, c))
              : _content(context, ref, c, summary),
        ),
      ),
    );
  }

  // ── States ────────────────────────────────────────────────────────────────

  Widget _signedOut(BuildContext context, NewsSignalColors c) => _notice(
        context,
        c,
        icon: Icons.card_giftcard_outlined,
        title: 'Sign in to earn rewards',
        body: 'Create a free account to collect points and redeem them.',
        actionLabel: 'Sign in',
        onAction: () => context.push('/sign-in'),
      );

  Widget _error(BuildContext context, WidgetRef ref, NewsSignalColors c) => _notice(
        context,
        c,
        icon: Icons.wifi_off_outlined,
        title: "Couldn't load rewards",
        body: 'Check your connection and try again.',
        actionLabel: 'Retry',
        onAction: () => ref.invalidate(rewardsProvider),
      );

  // ── Main content ────────────────────────────────────────────────────────────

  Widget _content(BuildContext context, WidgetRef ref, NewsSignalColors c,
      RewardsSummary s) {
    final earningLive = s.missions.isNotEmpty || s.offers.isNotEmpty;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
          AppSpace.lg, AppSpace.lg, AppSpace.lg, AppSpace.x4),
      children: [
        _balanceCard(c, s),
        if (!earningLive) ...[
          const SizedBox(height: AppSpace.lg),
          _comingSoon(c),
        ],
        if (s.missions.isNotEmpty) ...[
          const SizedBox(height: AppSpace.x2),
          _sectionLabel(c, 'MISSIONS'),
          const SizedBox(height: AppSpace.md),
          for (final m in s.missions) _missionTile(c, m),
        ],
        if (s.offers.isNotEmpty) ...[
          const SizedBox(height: AppSpace.x2),
          _sectionLabel(c, 'REDEEM'),
          const SizedBox(height: AppSpace.md),
          for (final o in s.offers)
            _offerTile(context, ref, c, o, s.balance),
        ],
        if (s.redemptions.isNotEmpty) ...[
          const SizedBox(height: AppSpace.x2),
          _sectionLabel(c, 'YOUR REDEMPTIONS'),
          const SizedBox(height: AppSpace.md),
          for (final r in s.redemptions) _redemptionTile(c, r),
        ],
      ],
    );
  }

  Widget _balanceCard(NewsSignalColors c, RewardsSummary s) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.x2),
      decoration: BoxDecoration(
        color: c.brandSoft,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: Border.all(color: c.brand.withValues(alpha: .25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.stars_rounded, color: c.brand, size: 20),
              const SizedBox(width: AppSpace.sm),
              Text('POINTS BALANCE',
                  style: AppText.micro.copyWith(color: c.brand)),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          Text('${s.balance}',
              style: AppText.display.copyWith(color: c.text, fontSize: 40)),
          const SizedBox(height: AppSpace.xs),
          Text('${s.lifetimeEarned} earned all-time',
              style: AppText.caption.copyWith(color: c.textSecondary)),
        ],
      ),
    );
  }

  Widget _comingSoon(NewsSignalColors c) {
    return Container(
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: BoxDecoration(
        color: c.bgInset,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: c.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.auto_awesome_outlined, color: c.textSecondary, size: 20),
          const SizedBox(width: AppSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Earning opens soon',
                    style: AppText.bodyStrong.copyWith(color: c.text)),
                const SizedBox(height: 2),
                Text(
                  'Soon you’ll earn points for engaging with the app and redeem '
                  'them for gift cards, airtime, data and more.',
                  style: AppText.caption.copyWith(color: c.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(NewsSignalColors c, String text) => Text(
        text,
        style: AppText.micro.copyWith(color: c.textFaint),
      );

  Widget _missionTile(NewsSignalColors c, RewardMission m) {
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpace.sm),
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: BoxDecoration(
        color: c.bgElevated,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(m.title,
                    style: AppText.bodyStrong.copyWith(color: c.text)),
              ),
              if (m.complete)
                Icon(Icons.check_circle, color: c.success, size: 20)
              else
                Text('${m.progress}/${m.goal}',
                    style: AppText.caption.copyWith(color: c.textSecondary)),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.pill),
            child: LinearProgressIndicator(
              value: m.complete ? 1 : m.fraction,
              minHeight: 6,
              backgroundColor: c.bgInset,
              valueColor: AlwaysStoppedAnimation(m.complete ? c.success : c.brand),
            ),
          ),
        ],
      ),
    );
  }

  Widget _offerTile(BuildContext context, WidgetRef ref, NewsSignalColors c,
      RewardOffer o, int balance) {
    final affordable = balance >= o.pointsCost;
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpace.sm),
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: BoxDecoration(
        color: c.bgElevated,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(o.title, style: AppText.bodyStrong.copyWith(color: c.text)),
                const SizedBox(height: 2),
                Text('${o.pointsCost} points',
                    style: AppText.caption.copyWith(color: c.textSecondary)),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.md),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: affordable ? c.brand : c.bgInset,
              foregroundColor: affordable ? c.onBrand : c.textFaint,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadii.sm)),
            ),
            onPressed: affordable ? () => _redeem(context, ref, o) : null,
            child: const Text('Redeem'),
          ),
        ],
      ),
    );
  }

  Widget _redemptionTile(NewsSignalColors c, RewardRedemption r) {
    final (label, color) = switch (r.status) {
      'fulfilled' => ('Fulfilled', c.success),
      'rejected' => ('Rejected', c.critical),
      _ => ('Pending', c.textSecondary),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpace.sm),
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: BoxDecoration(
        color: c.bgElevated,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(r.title,
                style: AppText.body.copyWith(color: c.text)),
          ),
          const SizedBox(width: AppSpace.md),
          Text(label, style: AppText.caption.copyWith(color: color)),
        ],
      ),
    );
  }

  Future<void> _redeem(
      BuildContext context, WidgetRef ref, RewardOffer o) async {
    final messenger = ScaffoldMessenger.of(context);
    final jwt = Supabase.instance.client.auth.currentSession?.accessToken;
    if (jwt == null) {
      messenger.showSnackBar(
          const SnackBar(content: Text('Please sign in to redeem.')));
      return;
    }
    final err = await ref.read(apiClientProvider).requestRedemption(jwt, o.id);
    if (err == null) {
      ref.invalidate(rewardsProvider);
      messenger.showSnackBar(SnackBar(content: Text('Requested “${o.title}”.')));
    } else {
      final msg = switch (err) {
        'insufficient_points' => 'Not enough points yet.',
        'offer_unavailable' => 'That reward is no longer available.',
        _ => "Couldn't request that reward. Try again.",
      };
      messenger.showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Widget _notice(
    BuildContext context,
    NewsSignalColors c, {
    required IconData icon,
    required String title,
    required String body,
    required String actionLabel,
    required VoidCallback onAction,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.x2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: c.textFaint),
            const SizedBox(height: AppSpace.md),
            Text(title,
                textAlign: TextAlign.center,
                style: AppText.headline.copyWith(color: c.text)),
            const SizedBox(height: AppSpace.sm),
            Text(body,
                textAlign: TextAlign.center,
                style: AppText.body.copyWith(color: c.textSecondary)),
            const SizedBox(height: AppSpace.lg),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: c.brand,
                foregroundColor: c.onBrand,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadii.sm)),
              ),
              onPressed: onAction,
              child: Text(actionLabel),
            ),
          ],
        ),
      ),
    );
  }
}

/// Makes a single child fill the viewport so pull-to-refresh still works on
/// the loading / empty states.
class _Fill extends StatelessWidget {
  const _Fill({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: child,
        ),
      ),
    );
  }
}
