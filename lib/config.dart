/// Dane połączenia z Supabase. Wpisywane przy budowaniu
/// (--dart-define), żeby nie trzymać ich w kodzie na GitHubie.
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  /// Nazwa wyświetlana w aplikacji – zmień, gdy wybierzesz docelową.
  static const appName = 'Kibice Żużla';
}
