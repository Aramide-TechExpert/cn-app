/// Reader-rewards summary from `GET /api/v1/rewards` (authenticated).
/// Mirrors the backend response in the `Cluster` repo
/// (`src/app/api/v1/rewards/route.ts`). Earning is currently disabled
/// server-side, so balances read 0 and missions/offers arrive empty until
/// the owner enables the AdMob rewarded-ad flow.
class RewardsSummary {
  const RewardsSummary({
    required this.balance,
    required this.lifetimeEarned,
    required this.missions,
    required this.offers,
    required this.redemptions,
  });

  final int balance;
  final int lifetimeEarned;
  final List<RewardMission> missions;
  final List<RewardOffer> offers;
  final List<RewardRedemption> redemptions;

  static int _int(dynamic v) => (v is num) ? v.toInt() : 0;

  factory RewardsSummary.fromJson(Map<String, dynamic> j) {
    List<T> list<T>(String key, T Function(Map<String, dynamic>) f) =>
        ((j[key] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(f)
            .toList();
    return RewardsSummary(
      balance: _int(j['balance']),
      lifetimeEarned: _int(j['lifetimeEarned']),
      missions: list('missions', RewardMission.fromJson),
      offers: list('offers', RewardOffer.fromJson),
      redemptions: list('redemptions', RewardRedemption.fromJson),
    );
  }
}

class RewardMission {
  const RewardMission({
    required this.id,
    required this.title,
    required this.progress,
    required this.goal,
    required this.status,
  });

  final String id;
  final String title;
  final int progress;
  final int goal;
  final String status; // 'in_progress' | 'complete'

  bool get complete => status == 'complete';
  double get fraction => goal <= 0 ? 0 : (progress / goal).clamp(0, 1).toDouble();

  factory RewardMission.fromJson(Map<String, dynamic> j) => RewardMission(
        id: j['id']?.toString() ?? '',
        title: j['title']?.toString() ?? '',
        progress: RewardsSummary._int(j['progress']),
        goal: RewardsSummary._int(j['goal']),
        status: j['status']?.toString() ?? 'in_progress',
      );
}

class RewardOffer {
  const RewardOffer({
    required this.id,
    required this.title,
    required this.pointsCost,
    required this.available,
  });

  final String id;
  final String title;
  final int pointsCost;
  final bool available;

  factory RewardOffer.fromJson(Map<String, dynamic> j) => RewardOffer(
        id: j['id']?.toString() ?? '',
        title: j['title']?.toString() ?? '',
        pointsCost: RewardsSummary._int(j['pointsCost']),
        available: j['available'] == true,
      );
}

class RewardRedemption {
  const RewardRedemption({
    required this.id,
    required this.offerId,
    required this.title,
    required this.pointsCost,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final String offerId;
  final String title;
  final int pointsCost;
  final String status; // 'pending' | 'fulfilled' | 'rejected'
  final String createdAt;

  factory RewardRedemption.fromJson(Map<String, dynamic> j) => RewardRedemption(
        id: j['id']?.toString() ?? '',
        offerId: j['offerId']?.toString() ?? '',
        title: j['title']?.toString() ?? '',
        pointsCost: RewardsSummary._int(j['pointsCost']),
        status: j['status']?.toString() ?? 'pending',
        createdAt: j['createdAt']?.toString() ?? '',
      );
}
