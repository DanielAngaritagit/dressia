import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'pantallas/sesion.dart';
import 'tema.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Config.completa) {
    await Supabase.initialize(url: Config.supabaseUrl, publishableKey: Config.supabasePublishableKey);
  }
  runApp(const AppArmario());
}

class AppArmario extends StatelessWidget {
  const AppArmario({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DRESS3D',
      debugShowCheckedModeBanner: false,
      theme: temaArmario(Brightness.light),
      darkTheme: temaArmario(Brightness.dark),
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
