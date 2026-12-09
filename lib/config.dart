/// Configuración que llega al compilar con `--dart-define-from-file=config.json` (fuera del repositorio).
class Config {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Único correo que puede usar la versión web (PC).
  static const correoDueno = String.fromEnvironment('CORREO_DUENO');

  static bool get completa => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
