/// Configuración que llega al compilar con `--dart-define-from-file=config.json` (fuera del repositorio).
class Config {
  static const _supabaseUrlCruda = String.fromEnvironment('SUPABASE_URL');

  /// Sólo el origen (https://xxxx.supabase.co): tolera que se haya copiado con /rest/v1/ u otra ruta.
  static String get supabaseUrl {
    final u = Uri.tryParse(_supabaseUrlCruda.trim());
    return (u == null || !u.hasScheme) ? _supabaseUrlCruda.trim() : u.origin;
  }
  static const supabasePublishableKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  /// Único correo que puede usar la versión web (PC).
  static const correoDueno = String.fromEnvironment('CORREO_DUENO');

  /// Dirección pública de la versión web: de aquí sale el enlace de «¿Cuál me pongo?».
  static const urlWeb = String.fromEnvironment('URL_WEB', defaultValue: 'https://dress3d.onrender.com');

  static bool get completa => supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;
}
