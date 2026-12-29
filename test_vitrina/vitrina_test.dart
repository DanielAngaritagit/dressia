// Vitrina de diseño: dibuja las pantallas principales con datos inventados (sin Supabase) y las
// guarda como PNG para revisar el diseño en celular, tablet y PC. No forma parte de los tests normales.
//   flutter test test_vitrina --update-goldens   → imágenes en test_vitrina/capturas/
// ignore_for_file: invalid_use_of_visible_for_testing_member

import 'dart:convert';
import 'dart:io';

import 'package:armario/estado.dart';
import 'package:armario/modelos.dart';
import 'package:armario/pantallas/crear_look.dart';
import 'package:armario/pantallas/inicio.dart';
import 'package:armario/pantallas/prenda.dart';
import 'package:armario/servicios/armonia.dart';
import 'package:armario/widgets/sugerencias_color.dart';
import 'package:armario/pantallas/sesion.dart';
import 'package:armario/tema.dart';
import 'package:armario/widgets/selector_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> _fuentes() async {
  Future<void> cargar(String familia, List<String> archivos) async {
    final f = FontLoader(familia);
    for (final a in archivos) {
      f.addFont(Future.value(ByteData.sublistView(File(a).readAsBytesSync())));
    }
    await f.load();
  }

  await cargar('Inter', [for (final w in [400, 500, 600, 700]) 'assets/fonts/Inter-$w.ttf']);
  await cargar('Bricolage', [for (final w in [600, 700, 800]) 'assets/fonts/BricolageGrotesque-$w.ttf']);
  final sdk = Platform.environment['FLUTTER_ROOT'] ?? 'C:/src/flutter';
  await cargar('MaterialIcons', ['$sdk/bin/cache/artifacts/material_fonts/materialicons-regular.otf']);
}

DatosArmario _demo() {
  Prenda p(String id, Categoria c, String nombre, List<String> hex, {String estado = 'disponible', bool favorita = false, String? sub}) =>
      Prenda(id: id, categoria: c, nombre: nombre, subcategoria: sub, coloresHex: hex, foto: 'demo/$id.jpg', fotoRecorte: 'demo/$id.png', estado: estado, favorita: favorita);
  final prendas = [
    p('1', Categoria.superior, 'Camiseta blanca logo', ['#F5F5F0'], sub: 'Camiseta', favorita: true),
    p('2', Categoria.superior, 'Polo terracota', ['#B5543A'], sub: 'Polo', estado: 'cesto'),
    p('3', Categoria.inferior, 'Jean oscuro recto', ['#2F3A56'], sub: 'Jean'),
    p('4', Categoria.abrigo, 'Chaqueta oliva', ['#7A8C6E'], sub: 'Chaqueta'),
    p('5', Categoria.calzado, 'Tenis blancos', ['#FFFFFF', '#222222'], sub: 'Tenis'),
    p('6', Categoria.inferior, 'Pantalón beige', ['#C9B79C'], sub: 'Chino', estado: 'prestada'),
    p('7', Categoria.superior, 'Camisa lino azul', ['#9DB4D6'], sub: 'Camisa'),
    p('8', Categoria.accesorio, 'Gorra negra', ['#1A1A1A'], sub: 'Gorra'),
  ];
  return DatosArmario.demo(
    prendas: prendas,
    conjuntos: [
      Conjunto(id: 'c1', nombre: 'Casual de jueves', prendas: ['4', '1', '3', '5'], ocasion: 'Día a día', origen: 'ia'),
      Conjunto(id: 'c2', nombre: 'Cena tranquila', prendas: ['7', '3', '5'], ocasion: 'Cita'),
    ],
    perfil: Perfil(id: 'u', nombre: 'dani', ciudad: 'Bogotá'),
  );
}

Future<void> _capturar(WidgetTester t, String nombre, Size tamano, Widget pantalla, {String? tocar, double letra = 1}) async {
  t.view.physicalSize = tamano;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: temaArmario(),
    // letra > 1: texto agrandado desde la accesibilidad del teléfono (WCAG 1.4.4, hasta 200 %).
    builder: (c, hijo) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(letra)), child: hijo!),
    home: pantalla,
  ));
  await t.pump(const Duration(milliseconds: 600));
  if (tocar != null) {
    await t.tap(find.bySemanticsLabel(tocar).last);
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
  }
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('capturas/$nombre.png'));
}

void main() {
  setUpAll(() async {
    final hoy = DateTime.now();
    SharedPreferences.setMockInitialValues({
      'conjunto_hoy_demo': jsonEncode({
        'fecha': '${hoy.year}-${hoy.month}-${hoy.day}',
        'nombre': 'Capas para un día fresco',
        'prendas': ['4', '1', '3', '5'],
        'explicacion': 'La chaqueta oliva abriga en la mañana y el blanco ilumina el jean oscuro.',
        'clima': 'Bogotá: 9–19 °C',
      }),
    });
    await _fuentes();
    // Supabase «vacío»: sin sesión y sin red (las pantallas que lo consultan muestran su estado sin datos).
    await Supabase.initialize(
      url: 'https://demo.supabase.co',
      publishableKey: 'demo',
      authOptions: const FlutterAuthClientOptions(localStorage: EmptyLocalStorage(), detectSessionInUri: false),
    );
  });

  const celular = Size(390, 844), tablet = Size(900, 1100), pc = Size(1440, 900);

  for (final (nombre, tamano) in [('celular', celular), ('tablet', tablet), ('pc', pc)]) {
    testWidgets('armario · $nombre', (t) async {
      await _capturar(t, 'armario_$nombre', tamano, Inicio(datosDePrueba: _demo()));
    });
  }

  for (final seccion in ['Looks', 'Asesor', 'Tú']) {
    testWidgets('$seccion · celular', (t) async {
      await _capturar(t, 'seccion_${seccion.toLowerCase()}', celular, Inicio(datosDePrueba: _demo()), tocar: seccion);
    });
  }

  testWidgets('Looks · pc', (t) async {
    await _capturar(t, 'seccion_looks_pc', pc, Inicio(datosDePrueba: _demo()), tocar: 'Looks');
  });

  testWidgets('inicio de sesión · celular', (t) async {
    await _capturar(t, 'sesion_celular', celular, const PantallaSesion());
  });

  for (final (nombre, tamano) in [('celular', celular), ('pc', pc)]) {
    testWidgets('selector de color · $nombre', (t) async {
      final boton = Builder(
        builder: (c) => Scaffold(body: Center(child: FilledButton(onPressed: () => elegirColor(c, actual: 'Blanco', sePuedeQuitar: true), child: const Text('abrir')))),
      );
      await _capturar(t, 'selector_color_$nombre', tamano, boton, tocar: 'abrir');
    });
  }

  for (final (nombre, tamano) in [('celular', const Size(390, 2300)), ('pc', const Size(1440, 2300))]) {
    testWidgets('detalle con «Combina con» · $nombre', (t) async {
      final datos = _demo();
      final camisa = datos.prendas.firstWhere((p) => p.id == '7');
      await _capturar(t, 'detalle_combina_$nombre', tamano, Armario(datos: datos, child: PantallaDetallePrenda(prenda: camisa, alArmarCon: (_) {})));
    });
  }

  testWidgets('aviso ¿ya tienes algo así? · celular', (t) async {
    final datos = _demo();
    final nueva = Prenda(categoria: Categoria.superior, subcategoria: 'camiseta', coloresHex: ['#F2F1EC'], foto: '');
    await _capturar(
      t,
      'aviso_parecidas_celular',
      const Size(390, 400),
      Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: AvisoParecidas(prendas: parecidas(nueva, datos.prendas)))),
    );
  });

  for (final (nombre, tamano, sel) in [('celular', celular, ['7', '3']), ('pc', pc, ['7', '3', '5']), ('celular_vacio', celular, <String>[])]) {
    testWidgets('crear look · $nombre', (t) async {
      final datos = _demo();
      final editar = sel.isEmpty ? null : Conjunto(id: 'x', nombre: 'Prueba', prendas: sel);
      await _capturar(t, 'crear_look_$nombre', tamano, Armario(datos: datos, child: PantallaCrearLook(editar: editar)));
    });
  }

  // Letra grande (200 %) en un celular pequeño: nada debe cortarse ni desbordarse.
  const pequeno = Size(360, 780);
  group('letra al 200 %', () {
    testWidgets('armario', (t) async => _capturar(t, 'letra200_armario', pequeno, Inicio(datosDePrueba: _demo()), letra: 2));
    for (final seccion in ['Looks', 'Asesor', 'Tú']) {
      testWidgets(seccion, (t) async => _capturar(t, 'letra200_${seccion.toLowerCase()}', pequeno, Inicio(datosDePrueba: _demo()), tocar: seccion, letra: 2));
    }
    testWidgets('sesión', (t) async => _capturar(t, 'letra200_sesion', pequeno, const PantallaSesion(), letra: 2));
    testWidgets('detalle', (t) async {
      final datos = _demo();
      await _capturar(t, 'letra200_detalle', const Size(360, 2600),
          Armario(datos: datos, child: PantallaDetallePrenda(prenda: datos.prendas.firstWhere((p) => p.id == '7'), alArmarCon: (_) {})), letra: 2);
    });
    testWidgets('crear look', (t) async {
      final datos = _demo();
      await _capturar(t, 'letra200_crear_look', pequeno,
          Armario(datos: datos, child: PantallaCrearLook(editar: Conjunto(id: 'x', nombre: 'Prueba', prendas: ['7', '3']))), letra: 2);
    });
  });
}
