import 'package:flutter_dotenv/flutter_dotenv.dart';

class Env {
  const Env({
    required this.supabaseUrl,
    required this.supabaseAnonKey,
    required this.deepseekKey,
  });

  final String supabaseUrl;
  final String supabaseAnonKey;
  final String deepseekKey;

  static Future<Env> load() async {
    await dotenv.load(fileName: '.env');
    return Env(
      supabaseUrl: _read('SUPABASE_URL'),
      supabaseAnonKey: _read('SUPABASE_ANON_KEY'),
      deepseekKey: _read('DEMOAPP_DEEPSEEK_API_KEY'),
    );
  }

  static String _read(String name) {
    final value = dotenv.env[name];
    if (value == null || value.isEmpty) {
      throw StateError('Missing $name in .env');
    }
    return value;
  }
}
