import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Centraliza acesso a variáveis de ambiente.
/// - Mobile/desktop: lê de .env via flutter_dotenv
/// - Web: lê de --dart-define (baked no build)
class AppConfig {
  // Valores injetados via --dart-define no build web
  static const _supabaseUrlDef = String.fromEnvironment('SUPABASE_URL');
  static const _supabaseKeyDef = String.fromEnvironment('SUPABASE_ANON_KEY');

  static String get supabaseUrl =>
      kIsWeb ? _supabaseUrlDef : (dotenv.env['SUPABASE_URL'] ?? '');

  static String get supabaseAnonKey =>
      kIsWeb ? _supabaseKeyDef : (dotenv.env['SUPABASE_ANON_KEY'] ?? '');

  // The OpenAI key is NOT read here on purpose: `.env` is bundled as an app
  // asset (readable by anyone who unzips the APK). It lives only as a Supabase
  // secret used by the `ai-proxy` Edge Function — see supabase/functions/.env.
}
