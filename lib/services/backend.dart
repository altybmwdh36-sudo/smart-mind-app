import 'package:supabase_flutter/supabase_flutter.dart';

class SmartMindBackend {
  static bool initialized = false;

  static Future<void> initialize() async {
    const url = String.fromEnvironment('SUPABASE_URL');
    const key = String.fromEnvironment('SUPABASE_ANON_KEY');
    if (url.isEmpty || key.isEmpty) return;
    await Supabase.initialize(url: url, anonKey: key);
    initialized = true;
  }
}