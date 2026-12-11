import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SmartMindBackend {
  static bool initialized = false;
  static bool hasPersistentSession = false;
  static String? sessionInitializationError;

  static Future<void> initialize() async {
    const url = String.fromEnvironment('SUPABASE_URL');
    const key = String.fromEnvironment('SUPABASE_ANON_KEY');
    if (url.isEmpty || key.isEmpty) {
      throw StateError('Supabase URL or publishable key is missing from the release configuration.');
    }

    await Supabase.initialize(
      url: url,
      publishableKey: key,
      authOptions: FlutterAuthClientOptions(
        // Accept only SMART MIND's own magic-link callback. This makes the
        // app-link handoff deterministic instead of relying on generic URI
        // detection, while leaving unrelated app links untouched.
        detectSessionInUriPredicate: (uri) =>
            uri.scheme == 'smartmind' && uri.host == 'login-callback',
      ),
    );
    final auth = Supabase.instance.client.auth;

    // Supabase Flutter persists its auth session locally across normal app
    // restarts and app updates. Reuse it; create an anonymous identity only
    // once when this installation has no saved session.
    try {
      if (auth.currentSession == null) {
        await auth.signInAnonymously();
      }
      hasPersistentSession = auth.currentSession != null;
      sessionInitializationError = null;
    } catch (error) {
      // Keep public browsing available if anonymous sign-in is disabled or
      // temporarily unavailable. Publishing/channel actions still require
      // a real authenticated session and must be rejected by backend RLS.
      hasPersistentSession = false;
      sessionInitializationError = error.toString();
      debugPrint('SMART MIND auth session initialization failed: $error');
    }

    initialized = true;
    // Best-effort activity telemetry. A missing migration or network failure
    // must never block app startup or affect browsing.
    unawaited(
      Supabase.instance.client.rpc('touch_smart_mind_activity')
          .then<void>((_) {})
          .catchError((Object _) {}),
    );
  }
}
