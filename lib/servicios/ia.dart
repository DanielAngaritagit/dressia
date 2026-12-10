import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../modelos.dart';

/// Error de la IA con un mensaje apto para mostrar al usuario.
class ErrorIA implements Exception {
  ErrorIA(this.mensaje);
  final String mensaje;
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
      return Map<String, dynamic>.from(r.data as Map);
    } on FunctionException catch (e) {
      final detalle = e.details;
      final mensaje = detalle is Map && detalle['error'] != null ? detalle['error'].toString() : null;
      throw ErrorIA(mensaje ?? 'La IA no respondió (código ${e.status}). Intenta de nuevo.');
    } catch (e) {
      throw ErrorIA('Sin conexión con el servidor. Revisa tu internet e intenta de nuevo.');
    }
  }

  /// Ficha automática de una prenda a partir de su foto (JPEG ya reducido).
  Future<Map<String, dynamic>> clasificar(Uint8List jpeg) =>
      _llamar('clasificar-prenda', {'imagen': 'data:image/jpeg;base64,${base64Encode(jpeg)}'});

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
    return (
      conjuntos: (r['conjuntos'] as List).map((c) => Conjunto.desdeMapa(Map<String, dynamic>.from(c as Map))..origen = 'ia').toList(),
      clima: r['clima'] as String?,
    );
  }

  /// Imagen realista del usuario con TODAS las prendas (tarda ~1–2 min). Si se pasa [conjuntoId],
  /// la imagen queda guardada en ese conjunto. Devuelve la ruta de la imagen en el bucket.
  Future<String> verme(List<String> prendas, {String? conjuntoId}) async {
    final r = await _llamar('verme', {'prendas': prendas, 'conjunto_id': ?conjuntoId});
    return r['prueba_foto'] as String;
  }

  /// Chat con el estilista: recibe la conversación y devuelve la respuesta, las prendas que menciona
  /// y, si forman un conjunto completo, ese conjunto listo para guardar.
  Future<RespuestaEstilista> estilista(List<MensajeChat> conversacion) async {
    final r = await _llamar('estilista', {
      'mensajes': [for (final m in conversacion) {'rol': m.deUsuario ? 'user' : 'model', 'texto': m.texto}],
    });
    final c = r['conjunto'] as Map?;
    return RespuestaEstilista(
      texto: r['respuesta'] as String? ?? '',
      prendas: [for (final id in (r['prendas'] as List? ?? [])) id.toString()],
      conjunto: c == null ? null : Conjunto(nombre: c['nombre'] as String? ?? 'Idea del estilista', prendas: [for (final id in c['prendas'] as List) id.toString()], origen: 'ia'),
    );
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
