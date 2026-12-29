import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../modelos.dart';

/// Error de la IA con un mensaje apto para mostrar al usuario.
class ErrorIA implements Exception {
  ErrorIA(this.mensaje, {this.codigo});
  final String mensaje;

  /// Código estable del servidor: saturada | limite_minuto | cuota_dia | respuesta_incompleta (o null).
  final String? codigo;

  /// Vale la pena reintentar en unos segundos (Google saturado o al límite por minuto, no la cuota del día).
  bool get pasajero => codigo == 'saturada' || codigo == 'limite_minuto' || codigo == 'respuesta_incompleta';
  @override
  String toString() => mensaje;
}

/// Llamadas a las funciones de IA de Supabase (que a su vez usan Gemini con la clave guardada en el servidor).
class ServicioIA {
  ServicioIA._();
  static final instancia = ServicioIA._();

  Future<Map<String, dynamic>> _llamar(String funcion, Map<String, dynamic> cuerpo) async {
    try {
      final r = await Supabase.instance.client.functions.invoke(funcion, body: cuerpo);
      final datos = r.data;
      if (datos is! Map) throw ErrorIA('La IA respondió algo inesperado. Intenta de nuevo.');
      return Map<String, dynamic>.from(datos);
    } on ErrorIA {
      rethrow;
    } on FunctionException catch (e) {
      final detalle = e.details;
      final mensaje = detalle is Map && detalle['error'] != null ? detalle['error'].toString() : null;
      final codigo = detalle is Map ? detalle['codigo']?.toString() : null;
      throw ErrorIA(mensaje ?? 'La IA no respondió (código ${e.status}). Intenta de nuevo.', codigo: codigo);
    } on TimeoutException {
      throw ErrorIA('La IA tardó demasiado en responder. Intenta de nuevo.', codigo: 'saturada');
    } catch (e) {
      debugPrint('IA $funcion: $e');
      throw ErrorIA('Sin conexión con el servidor. Revisa tu internet e intenta de nuevo.');
    }
  }

  /// Convierte la respuesta; si llega con otra forma, avisa como error de la IA (no como «sin conexión» ni en silencio).
  T _leer<T>(String funcion, T Function() f) {
    try {
      return f();
    } catch (e) {
      debugPrint('IA $funcion: respuesta con otra forma: $e');
      throw ErrorIA('La IA respondió algo inesperado. Intenta de nuevo.', codigo: 'respuesta_incompleta');
    }
  }

  /// Ficha automática de una prenda a partir de su foto (JPEG ya reducido).
  /// Ficha de la prenda. Si hay varias fotos (frente, espalda, detalle), la IA las ve todas juntas.
  Future<Map<String, dynamic>> clasificar(List<Uint8List> jpegs) => _llamar('clasificar-prenda', {
        'imagenes': [for (final j in jpegs.take(4)) 'data:image/jpeg;base64,${base64Encode(j)}'],
      });

  /// «¿Me sirve esta prenda?»: veredicto de compra comparando la foto con el armario y la colorimetría.
  Future<AnalisisCompra> meSirve(Uint8List jpeg, {String? precio}) async {
    final r = await _llamar('me-sirve', {
      'imagen': 'data:image/jpeg;base64,${base64Encode(jpeg)}',
      if (precio != null && precio.trim().isNotEmpty) 'precio': precio.trim(),
    });
    return AnalisisCompra.desdeMapa(r);
  }

  /// «Lo que me falta»: piezas que más combinaciones abrirían y lo que sobra. Devuelve el JSON tal cual
  /// (la pantalla lo guarda en el dispositivo para no repetir la consulta).
  Future<Map<String, dynamic>> loQueFalta() => _llamar('lo-que-falta', {});

  /// Maleta inteligente: la IA arma la maleta y los looks por día; el servidor la guarda y la devuelve.
  Future<Maleta> maleta({
    required String destino,
    required DateTime desde,
    required DateTime hasta,
    required List<String> planes,
    required String equipaje,
    String? notas,
  }) async =>
      Maleta.desdeMapa(await _llamar('maleta', {
        'destino': destino,
        'desde': fechaIso(desde),
        'hasta': fechaIso(hasta),
        'planes': planes,
        'equipaje': equipaje,
        if (notas != null && notas.trim().isNotEmpty) 'notas': notas.trim(),
      }));

  /// Análisis de estilo personal; la foto es opcional.
  Future<Map<String, dynamic>> analizarPerfil(Uint8List? jpegCuerpo) => _llamar('analizar-perfil', {
        if (jpegCuerpo != null) 'imagen': 'data:image/jpeg;base64,${base64Encode(jpegCuerpo)}',
      });

  /// Propuestas de conjuntos armadas sólo con las prendas del armario.
  /// `clima` = 'auto' usa el clima real de hoy en la ciudad del perfil; devuelve también ese clima en texto.
  Future<({List<Conjunto> conjuntos, String? clima})> sugerirConjuntos({
    String? ancla,
    required String ocasion,
    required String clima,
    int cantidad = 6,
  }) async {
    final r = await _llamar('sugerir-conjuntos', {'ancla': ancla, 'ocasion': ocasion, 'clima': clima, 'cantidad': cantidad});
    return _leer('sugerir-conjuntos', () => (
      conjuntos: (r['conjuntos'] as List).map((c) => Conjunto.desdeMapa(Map<String, dynamic>.from(c as Map))..origen = 'ia').toList(),
      clima: r['clima'] as String?,
    ));
  }

  /// Chat con el estilista: recibe la conversación y devuelve la respuesta, las prendas que menciona
  /// y, si forman un conjunto completo, ese conjunto listo para guardar.
  Future<RespuestaEstilista> estilista(List<MensajeChat> conversacion) async {
    final r = await _llamar('estilista', {
      'mensajes': [for (final m in conversacion) {'rol': m.deUsuario ? 'user' : 'model', 'texto': m.texto}],
    });
    return _leer('estilista', () {
      final c = r['conjunto'] as Map?;
      return RespuestaEstilista(
        texto: r['respuesta'] as String? ?? '',
        prendas: [for (final id in (r['prendas'] as List? ?? [])) id.toString()],
        conjunto: c == null ? null : Conjunto(nombre: c['nombre'] as String? ?? 'Idea del estilista', prendas: [for (final id in c['prendas'] as List) id.toString()], origen: 'ia'),
      );
    });
  }
}

class MensajeChat {
  MensajeChat({required this.texto, required this.deUsuario, this.prendas = const [], this.conjunto});
  final String texto;
  final bool deUsuario;
  final List<String> prendas;
  final Conjunto? conjunto;
}

class RespuestaEstilista {
  RespuestaEstilista({required this.texto, required this.prendas, this.conjunto});
  final String texto;
  final List<String> prendas;
  final Conjunto? conjunto;
}

/// Resultado de «¿Me sirve esta prenda?».
class AnalisisCompra {
  AnalisisCompra({
    required this.nombre,
    required this.categoria,
    required this.veredicto,
    required this.puntaje,
    required this.resumen,
    required this.razones,
    required this.leFavorece,
    required this.parecidas,
    required this.combinaCon,
    required this.conjuntos,
  });

  final String nombre;
  final Categoria categoria;
  final String veredicto; // comprala | piensalo | no_la_necesitas
  final int puntaje; // 1–10
  final String resumen, leFavorece;
  final List<String> razones, parecidas, combinaCon; // ids de prendas del armario
  final List<({String nombre, String explicacion, List<String> prendas})> conjuntos; // sin contar la prenda nueva

  factory AnalisisCompra.desdeMapa(Map<String, dynamic> m) {
    List<String> lista(Object? v) => (v as List? ?? const []).map((e) => e.toString()).toList();
    final p = Map<String, dynamic>.from(m['prenda'] as Map? ?? const {});
    return AnalisisCompra(
      nombre: p['nombre']?.toString() ?? 'Prenda',
      categoria: Categoria.de(p['categoria'] as String?),
      veredicto: m['veredicto']?.toString() ?? 'piensalo',
      puntaje: (m['puntaje'] as num?)?.toInt() ?? 5,
      resumen: m['resumen']?.toString() ?? '',
      razones: lista(m['razones']),
      leFavorece: m['le_favorece']?.toString() ?? '',
      parecidas: lista(m['parecidas']),
      combinaCon: lista(m['combina_con']),
      conjuntos: [
        for (final c in (m['conjuntos'] as List? ?? const []))
          (
            nombre: (c as Map)['nombre']?.toString() ?? 'Conjunto',
            explicacion: c['explicacion']?.toString() ?? '',
            prendas: lista(c['prendas']),
          ),
      ],
    );
  }
}

/// Resultado de «Lo que me falta».
class AnalisisArmario {
  AnalisisArmario({required this.resumen, required this.fortalezas, required this.faltan, required this.sobra});

  final String resumen;
  final List<String> fortalezas;
  final List<({String nombre, Categoria categoria, List<String> colores, String porQue, List<String> combinaCon, int prioridad, String busqueda})>
      faltan;
  final List<({String texto, List<String> prendas})> sobra;

  factory AnalisisArmario.desdeMapa(Map<String, dynamic> m) {
    List<String> lista(Object? v) => (v as List? ?? const []).map((e) => e.toString()).toList();
    return AnalisisArmario(
      resumen: m['resumen']?.toString() ?? '',
      fortalezas: lista(m['fortalezas']),
      faltan: [
        for (final f in (m['faltan'] as List? ?? const []))
          (
            nombre: (f as Map)['nombre']?.toString() ?? 'Prenda',
            categoria: Categoria.de(f['categoria'] as String?),
            colores: lista(f['colores']),
            porQue: f['por_que']?.toString() ?? '',
            combinaCon: lista(f['combina_con']),
            prioridad: (f['prioridad'] as num?)?.toInt() ?? 2,
            busqueda: f['busqueda']?.toString() ?? f['nombre']?.toString() ?? '',
          ),
      ],
      sobra: [
        for (final s in (m['sobra'] as List? ?? const [])) (texto: (s as Map)['texto']?.toString() ?? '', prendas: lista(s['prendas'])),
      ],
    );
  }
}
