import 'dart:io';

import 'package:flutter/services.dart';
import 'package:google_mlkit_subject_segmentation/google_mlkit_subject_segmentation.dart';

const _canal = MethodChannel('dressia/recorte');
Future<bool>? _preparando;

/// Si una foto ya esperó la descarga del modelo sin éxito, las siguientes no vuelven a esperar 45 s cada una
/// (en un lote de 10 serían 7 minutos): se guardan con fondo y se quita después.
bool _esperaAgotada = false;

/// Por qué falló el último recorte (para mostrarlo en vez de un «no se pudo» genérico).
String? motivoFallo;

/// Android: pide a Google Play Services que instale el modelo de ML Kit (sólo baja la primera vez,
/// ~unos MB) y espera a que termine. Instalada por Firebase (no por Play Store) no se baja sola.
Future<bool> preparar() {
  if (!Platform.isAndroid) return Future.value(false);
  return _preparando ??= _canal
      .invokeMethod<String>('prepararModelo')
      .timeout(const Duration(minutes: 3), onTimeout: () => 'error:la descarga tardó demasiado')
      .then((r) {
    if (r == 'listo') return true;
    motivoFallo = _legible(r ?? 'error:sin respuesta');
    _preparando = null; // reintentar la próxima vez
    return false;
  }, onError: (Object e) {
    motivoFallo = _legible('error:$e');
    _preparando = null;
    return false;
  });
}

String _legible(String r) {
  final t = r.toLowerCase();
  if (t.contains('network') || t.contains('red') || t.contains('connect')) {
    return 'No se pudo descargar el modelo para quitar fondos: revisa tu conexión.';
  }
  if (t.contains('tardó')) return 'El modelo para quitar fondos aún se está descargando. Intenta en unos minutos (mejor con WiFi).';
  if (t.contains('download') || t.contains('instalacion')) {
    return 'Google Play aún no termina de bajar el modelo para quitar fondos. Revisa que Google Play esté actualizado e intenta en unos minutos.';
  }
  return 'No se pudo quitar el fondo (${r.replaceFirst('error:', '').trim()}).';
}

/// Android: ML Kit Subject Segmentation (gratis, en el teléfono, sin enviar la foto a ningún servidor).
Future<Uint8List?> quitarFondo(Uint8List bytes) async {
  if (!Platform.isAndroid) return null;
  // Al agregar una prenda no se espera la descarga completa: si tarda, se guarda con fondo y se quita después.
  final listo = await preparar().timeout(Duration(seconds: _esperaAgotada ? 2 : 45), onTimeout: () {
    _esperaAgotada = true;
    motivoFallo = 'El modelo para quitar fondos aún se está descargando. Quítalo después desde el armario.';
    return false;
  });
  if (listo) _esperaAgotada = false;
  if (!listo) return null;
  final archivo = File('${Directory.systemTemp.path}/armario_${DateTime.now().microsecondsSinceEpoch}.jpg');
  final segmentador = SubjectSegmenter(
    options: SubjectSegmenterOptions(
      enableForegroundBitmap: true,
      enableForegroundConfidenceMask: false,
      enableMultipleSubjects: SubjectResultOptions(enableConfidenceMask: false, enableSubjectBitmap: false),
    ),
  );
  try {
    await archivo.writeAsBytes(bytes);
    // Recién instalado, ML Kit a veces aún responde «waiting … to be downloaded»: se espera y se reintenta.
    for (var intento = 0; ; intento++) {
      try {
        final resultado = await segmentador
            .processImage(InputImage.fromFilePath(archivo.path))
            .timeout(const Duration(seconds: 30)); // que una foto colgada no bloquee todo el lote
        final png = resultado.foregroundBitmap; // PNG con transparencia
        if (png == null || png.isEmpty) {
          motivoFallo = 'No encontré una prenda clara en la foto: prueba con una foto sobre fondo liso.';
          return null;
        }
        return png;
      } catch (e) {
        final descargando = e.toString().toLowerCase().contains('download');
        if (!descargando || intento >= 5) rethrow;
        await Future<void>.delayed(const Duration(seconds: 5));
      }
    }
  } catch (e) {
    motivoFallo = _legible('error:$e');
    return null;
  } finally {
    await segmentador.close();
    if (await archivo.exists()) await archivo.delete();
  }
}
