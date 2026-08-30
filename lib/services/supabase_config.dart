/// Supabase connection details.
///
/// The publishable key is **public by design** - it ships in every
/// Supabase web app's JavaScript bundle. It is not a secret and putting
/// it here is the documented way to use it.
///
/// What actually protects the data is Row Level Security on the
/// database: every policy on `profiles` is scoped to `auth.uid()`, so
/// this key alone cannot read anyone else's row.
///
/// Never put the **service_role** key here. That one bypasses RLS
/// entirely and belongs only on the Node backend.
///
/// Both values can be overridden at build time without editing source:
///
///   flutter build apk --dart-define=SUPABASE_URL=... \
///                     --dart-define=SUPABASE_KEY=...
class SupabaseConfig {
  SupabaseConfig._();

  static const String url = String.fromEnvironment(
    "SUPABASE_URL",
    defaultValue: "https://iglnnsbtdbipkgiijbjg.supabase.co",
  );

  static const String publishableKey = String.fromEnvironment(
    "SUPABASE_KEY",
    defaultValue: "sb_publishable_d4IDrICpKPFSHUz0MaUnZg_jRrrPUht",
  );

  /// False when someone has stripped the values out, so the app can say
  /// so plainly instead of failing with a network error.
  static bool get isConfigured =>
      url.startsWith("https://") && publishableKey.isNotEmpty;
}
