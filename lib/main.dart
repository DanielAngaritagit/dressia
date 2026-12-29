import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'pantallas/sesion.dart';
import 'servicios/recordatorio.dart';
import 'servicios/recorte.dart';
import 'tema.dart';

/// Para avisar de errores sin capturar desde fuera de cualquier pantalla.
final avisosGlobales = GlobalKey<ScaffoldMessengerState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Si algo falla al dibujarse, mostrar un aviso legible (con el detalle para reportarlo)
  // en vez del recuadro gris que Flutter pone en modo publicado.
  ErrorWidget.builder = (detalles) => _Fallo(detalles.exceptionAsString());
  // Errores que nadie capturó (p. ej. en un botón): antes se perdían en silencio en la versión publicada.
  PlatformDispatcher.instance.onError = (error, pila) {
    debugPrint('Error sin capturar: $error\n$pila');
    avisosGlobales.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Algo falló: $error'), behavior: SnackBarBehavior.floating));
    return true;
  };
  // Licencias de las tipografías incluidas (aparecen en «Licencias» de la app).
  LicenseRegistry.addLicense(() async* {
    for (final (paquete, archivo) in [('Inter', 'OFL-Inter.txt'), ('Bricolage Grotesque', 'OFL-BricolageGrotesque.txt')]) {
      yield LicenseEntryWithLineBreaks([paquete], await rootBundle.loadString('assets/fonts/$archivo'));
    }
  });
  if (Config.completa) {
    await Supabase.initialize(url: Config.supabaseUrl, publishableKey: Config.supabasePublishableKey);
  }
  // Notificaciones locales del recordatorio diario (Android). Si falla, la app sigue normal.
  Recordatorio.iniciar().catchError((_) {});
  // Android: que Google Play vaya bajando el modelo para quitar fondos desde ya (sólo la primera vez).
  prepararRecorte().ignore();
  runApp(const AppArmario());
}

class AppArmario extends StatelessWidget {
  const AppArmario({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      scaffoldMessengerKey: avisosGlobales,
      title: 'DRESSIA',
      debugShowCheckedModeBanner: false,
      // Calendarios, selectores de fecha y textos del sistema en español
      locale: const Locale('es'),
      supportedLocales: const [Locale('es')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: temaArmario(),
      themeMode: ThemeMode.dark,
      home: Config.completa
          ? const PuertaSesion()
          : const Scaffold(
              body: Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Falta la configuración: compila con --dart-define-from-file=config.json', textAlign: TextAlign.center),
                ),
              ),
            ),
    );
  }
}

class _Fallo extends StatelessWidget {
  const _Fallo(this.detalle);
  final String detalle;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFFFF4F4),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          const Row(children: [
            Icon(Icons.error_outline, color: Color(0xFFB3261E)),
            SizedBox(width: 8),
            Flexible(child: Text('Algo falló al mostrar esta parte.', style: TextStyle(color: Color(0xFF410E0B), fontWeight: FontWeight.w600))),
          ]),
          const SizedBox(height: 8),
          SelectableText(detalle, style: const TextStyle(color: Color(0xFF410E0B), fontSize: 12)),
        ]),
      ),
    );
  }
}
