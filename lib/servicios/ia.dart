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

  /// Generaciones en Hugging Face (tardan de 15 s a 1 min):
  /// `prenda` → modelo 3D de la prenda · `prueba` → foto realista con el conjunto · `figura` → figura 3D.
  Future<Map<String, dynamic>> generar3d(String tipo, String id) => _llamar('generar-3d', {'tipo': tipo, 'id': id});

  /// Propuestas de conjuntos armadas sólo con las prendas del armario.
  Future<List<Conjunto>> sugerirConjuntos({String? ancla, required String ocasion, required String clima, int cantidad = 6}) async {
    final r = await _llamar('sugerir-conjuntos', {'ancla': ancla, 'ocasion': ocasion, 'clima': clima, 'cantidad': cantidad});
    return (r['conjuntos'] as List)
        .map((c) => Conjunto.desdeMapa(Map<String, dynamic>.from(c as Map))..origen = 'ia')
        .toList();
  }
}
