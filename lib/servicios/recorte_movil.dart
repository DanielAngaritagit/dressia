import 'dart:io';
import 'dart:typed_data';

import 'package:google_mlkit_subject_segmentation/google_mlkit_subject_segmentation.dart';

/// Android: ML Kit Subject Segmentation (gratis, sin internet una vez descargado el modelo por Play Services).
Future<Uint8List?> quitarFondo(Uint8List bytes) async {
  if (!Platform.isAndroid) return null;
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
    // Si Google Play aún está descargando el modelo, ML Kit falla con «waiting … to be downloaded»:
    // se espera y se reintenta un par de veces antes de rendirse.
    for (var intento = 0; ; intento++) {
      try {
        final resultado = await segmentador.processImage(InputImage.fromFilePath(archivo.path));
        return resultado.foregroundBitmap; // PNG con transparencia
      } catch (e) {
        final descargando = e.toString().toLowerCase().contains('download');
        if (!descargando || intento >= 4) rethrow;
        await Future<void>.delayed(const Duration(seconds: 4));
      }
    }
  } catch (_) {
    return null;
  } finally {
    await segmentador.close();
    if (await archivo.exists()) await archivo.delete();
  }
}
