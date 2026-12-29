import 'package:supabase_flutter/supabase_flutter.dart';

/// The online game's Supabase, given when the app is built or run (never
/// in git): `--dart-define=OPENPROVINCES_SUPABASE_ANON_KEY=...`, and
/// `OPENPROVINCES_SUPABASE_URL` if it isn't the SSH tunnel's
/// `http://localhost:8001`. Or both in a JSON file with
/// `--dart-define-from-file=online.json` (app/online.json is ignored by
/// git). Without the key, the app plays locally only.
const supabaseUrl = String.fromEnvironment(
  'OPENPROVINCES_SUPABASE_URL',
  defaultValue: 'http://localhost:8001',
);
const supabaseAnonKey = String.fromEnvironment(
  'OPENPROVINCES_SUPABASE_ANON_KEY',
);

/// Whether this build can play online.
const onlineConfigured = supabaseAnonKey != '';

/// Connects to the online game's Supabase, if this build can play online
/// (a signed-in session is kept between runs).
Future<void> startOnline() async {
  if (!onlineConfigured) return;
  // The anon key is what Supabase now calls the publishable key.
  await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseAnonKey);
}

/// The online game's Supabase client; null if this build plays locally
/// only.
SupabaseClient? get onlineClient =>
    onlineConfigured ? Supabase.instance.client : null;
