import 'dart:developer';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AppBootstrap {
  static bool _initialized = false;
  static bool get initialized => _initialized;
  static bool get supabaseEnabled =>
      (dotenv.env['SUPABASE_URL'] ?? '').isNotEmpty &&
      (dotenv.env['SUPABASE_ANON_KEY'] ?? '').isNotEmpty;

  static Future<void> init() async {
    if (_initialized) return;
    await dotenv.load(fileName: '.env');

    if (supabaseEnabled) {
      try {
await Supabase.initialize(
          url: dotenv.env['SUPABASE_URL']!,
          anonKey: dotenv.env['SUPABASE_ANON_KEY']!,
authOptions: const FlutterAuthClientOptions(
            autoRefreshToken: true,
          ),
        );
      } catch (e, st) {
        // Fails open: app still runs in offline/mock mode
        log('Supabase init failed: $e', stackTrace: st);
      }
    }

    _initialized = true;
  }

  static SupabaseClient? get client {
    if (!supabaseEnabled) return null;
    return Supabase.instance.client;
  }
}
