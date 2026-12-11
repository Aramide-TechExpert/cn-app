import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'config.dart';
import 'data/api_client.dart';
import 'data/push_service.dart';
import 'data/reading_history.dart';
import 'data/refresh.dart';
import 'utils/remote_settings.dart';

/// Replace Flutter's default error box (a blank grey/white void in release) with
/// a readable card. A render exception in any screen — notably the push-landing
/// templates (StoryPage/DigestPage) — used to paint a white blank screen with no
/// signal; now it shows a friendly message AND the error text so it can be
/// screenshotted and diagnosed. Self-contained: it must NOT depend on the app
/// theme/providers, since the theme may be exactly what failed.
Widget _readableErrorWidget(FlutterErrorDetails details) {
  return Directionality(
    textDirection: TextDirection.ltr,
    child: Container(
      color: const Color(0xFF111418),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.report_gmailerrorred_rounded,
                color: Color(0xFFE5484D), size: 40),
            const SizedBox(height: 12),
            const Text('This screen hit a snag.',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            const Text('Pull down to retry, or go back and reopen it.',
                style: TextStyle(color: Color(0xFFB4BCC6), fontSize: 14)),
            const SizedBox(height: 16),
            SelectableText(
              details.exceptionAsString(),
              style: const TextStyle(
                  color: Color(0xFF8A929C), fontSize: 11, height: 1.4),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Never show a blank white/grey screen on a render exception — render a
  // readable error card instead (see _readableErrorWidget).
  ErrorWidget.builder = _readableErrorWidget;

  await ReadingHistory.init();

  // Supabase = channel 1 (auth + direct RLS data). Only the anon key is used
  // here; RLS is the security boundary. Skipped gracefully if unconfigured.
  if (Config.hasSupabase) {
    await Supabase.initialize(
      url: Config.supabaseUrl,
      anonKey: Config.supabaseAnonKey,
    );
    // Breaking-news push (FCM): fire and forget — never blocks startup.
    unawaited(PushService.instance.start());
  }

  // Merge Control-panel classifier deltas + remote product settings over
  // the compiled-in defaults — fire and forget; offline keeps defaults.
  // (Also re-fetched on every foreground resume — see app.dart.)
  final api = ApiClient();
  // Cold start loads the feed fresh — seed the staleness clock so the first
  // resume doesn't refetch needlessly (see refreshContentIfStale).
  markContentFresh();
  unawaited(fetchAndApplyRemoteConfig(api));
  // Version telemetry for the Control panel's min-version gate.
  api.reportVersion(
    appVersion,
    defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
  );

  runApp(const ProviderScope(child: NewsSignalApp()));
}
