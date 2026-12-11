import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/rewards.dart';
import 'auth_controller.dart';
import 'feed_controller.dart' show apiClientProvider;

/// The signed-in reader's rewards summary.
///
/// `null` means signed out (the screen then prompts sign-in). Rebuilds on any
/// auth change; pull-to-refresh / actions call `ref.invalidate(rewardsProvider)`.
final rewardsProvider = FutureProvider.autoDispose<RewardsSummary?>((ref) async {
  ref.watch(authStateProvider); // rebuild on sign-in/out/refresh
  final jwt = Supabase.instance.client.auth.currentSession?.accessToken;
  if (jwt == null) return null;
  return ref.read(apiClientProvider).rewards(jwt);
});
