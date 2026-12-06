import 'package:supabase_flutter/supabase_flutter.dart';

class SmartMindBackend {
  static bool initialized = false;

  static Future<void> recordActivity() async {
    if (!initialized) return;
    final client = Supabase.instance.client;
    if (client.auth.currentUser == null) return;
    try {
      await client.rpc('touch_smart_mind_activity');
    } catch (_) {
      // Activity tracking is optional until the matching database migration is applied.
    }
  }

  static Future<void> initialize() async {
    const url = String.fromEnvironment('SUPABASE_URL');
    const key = String.fromEnvironment('SUPABASE_ANON_KEY');
    if (url.isEmpty || key.isEmpty) {
      throw StateError('Supabase URL or publishable key is missing from the release configuration.');
    }
    await Supabase.initialize(url: url, publishableKey: key);
    initialized = true;
  }
}
