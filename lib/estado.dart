import 'dart:async';

import 'package:flutter/widgets.dart';

import 'modelos.dart';
import 'servicios/repositorio.dart';

/// Estado en vivo del armario: escucha los cambios de Supabase (también los hechos desde otro dispositivo).
class DatosArmario extends ChangeNotifier {
  DatosArmario() {
    final r = Repositorio.instancia;
    _subs = [
      r.prendas().listen((v) {
        _cambiar(() {
          prendas = v;
          cargado = true;
        });
        if (!_miniaturasRevisadas) {
          _miniaturasRevisadas = true;
          r.completarMiniaturas(v).ignore();
        }
      }, onError: (Object e) => _falloEnVivo('prendas', e)),
      r.conjuntos().listen((v) => _cambiar(() => conjuntos = v), onError: (Object e) => _falloEnVivo('conjuntos', e)),
      r.perfil().listen((v) => _cambiar(() => perfil = v), onError: (Object e) => _falloEnVivo('perfiles', e)),
      r.usos().listen((v) => _cambiar(() => usos = v), onError: (Object e) => _falloEnVivo('usos', e)),
      // Lo que cambia desde este dispositivo se relee al instante.
      r.cambios.listen(_releer),
    ];
  }

  /// Datos fijos sin conexión: sólo para la vitrina de diseño (test_vitrina/), nunca en la app.
  @visibleForTesting
  DatosArmario.demo({this.prendas = const [], this.conjuntos = const [], this.perfil, this.usos = const []}) {
    cargado = true;
    _subs = [];
  }

  Future<void> _releer(String tabla) async {
    final r = Repositorio.instancia;
    try {
      switch (tabla) {
        case 'prendas':
          // Varias relecturas pueden ir a la vez (lote): sólo vale la última, para que una respuesta vieja no pise a la nueva.
          final n = ++_lecturaPrendas;
          final v = await r.leerPrendas();
          if (n != _lecturaPrendas) return;
          _cambiar(() {
            prendas = v;
            cargado = true;
          });
        case 'conjuntos':
          final v = await r.leerConjuntos();
          _cambiar(() => conjuntos = v);
        case 'usos':
          final v = await r.leerUsos();
          _cambiar(() => usos = v);
        case 'perfiles':
          final v = await r.leerPerfil();
          _cambiar(() => perfil = v);
      }
    } catch (e) {
      // La lectura directa también falló: ahora sí no hay conexión. Realtime lo pondrá al día cuando vuelva.
      debugPrint('releer $tabla: $e');
      error = 'Sin conexión: muestro lo último guardado.';
      notifyListeners();
    }
  }

  /// La conexión en vivo (Realtime) se corta a ratos, p. ej. al volver de segundo plano, y se recupera sola.
  /// No se avisa por eso: se lee la tabla directamente y sólo si ESO falla se muestra «sin conexión».
  void _falloEnVivo(String tabla, Object e) {
    debugPrint('en vivo $tabla: $e');
    _releer(tabla);
  }

  /// Botón «Reintentar» de la franja de sin conexión.
  Future<void> reintentar() => Future.wait([for (final t in ['prendas', 'conjuntos', 'perfiles', 'usos']) _releer(t)]);

  List<Prenda> prendas = [];
  List<Conjunto> conjuntos = [];
  Perfil? perfil;
  List<Uso> usos = []; // historial, del más reciente al más antiguo
  /// true cuando ya llegaron las prendas (no basta con que llegue el perfil u otra tabla).
  bool cargado = false;
  String? error;
  int _lecturaPrendas = 0;
  late final List<StreamSubscription<dynamic>> _subs;
  bool _miniaturasRevisadas = false;

  Prenda? prendaPorId(String id) {
    for (final p in prendas) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Última vez que usaste este look (mismo conjunto o mismas prendas), o null si nunca.
  Uso? ultimoUso({String? conjuntoId, required List<String> prendas}) {
    for (final u in usos) {
      if (u.mismoQue(conjuntoId: conjuntoId, prendasLook: prendas)) return u;
    }
    return null;
  }

  /// Prendas de un conjunto, ordenadas de arriba abajo (abrigo, superior… calzado, accesorios).
  List<Prenda> prendasDe(Conjunto c) {
    final lista = c.prendas.map(prendaPorId).whereType<Prenda>().toList();
    lista.sort((a, b) => a.categoria.index.compareTo(b.categoria.index));
    return lista;
  }

  void _cambiar(VoidCallback f) {
    f();
    error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}

/// Da acceso a [DatosArmario] desde cualquier pantalla: `Armario.de(context)`.
class Armario extends InheritedNotifier<DatosArmario> {
  const Armario({super.key, required DatosArmario datos, required super.child}) : super(notifier: datos);

  static DatosArmario de(BuildContext context) => context.dependOnInheritedWidgetOfExactType<Armario>()!.notifier!;
}
