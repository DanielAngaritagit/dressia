import 'package:flutter/foundation.dart';

import '../modelos.dart';
import 'ia.dart';
import 'imagenes.dart';
import 'recorte.dart';
import 'repositorio.dart';

/// Pasos para dar de alta una prenda nueva a partir de una foto. Los usan «Nueva prenda» (una) y
/// «Agregar varias» (en lote), para que las dos hagan exactamente lo mismo.

/// Versión pequeña de la foto para la IA (menos datos, misma calidad de reconocimiento).
Future<Uint8List> fotoParaIA(Uint8List jpeg) => Imagenes.jpeg(jpeg, lado: 768, calidad: 80);

/// Prenda sin fondo (PNG recortado) o null si no se pudo.
Future<Uint8List?> recorteDe(Uint8List jpeg) => recortarFoto(jpeg);

/// Foto extra (espalda, detalle…) sin fondo si se puede; si no, la misma foto.
Future<Uint8List> fotoExtraSinFondo(Uint8List jpeg) async => await recorteDe(jpeg) ?? jpeg;

/// 'png' si los bytes son PNG (recorte con transparencia), si no 'jpg'.
String extensionDe(Uint8List b) => b.length > 3 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47 ? 'png' : 'jpg';

/// Pide la ficha a la IA y la aplica a la prenda. Devuelve null si salió bien o el aviso para mostrar.
/// Nunca lanza: la prenda se puede guardar aunque la IA falle.
/// Con [reintentar], si Google está saturado o al límite por minuto espera 20 s y prueba una vez más
/// (el servidor no descuenta de la cuota las consultas que fallan).
Future<String?> completarFicha(Prenda prenda, List<Uint8List> jpegsIA, {bool reintentar = false}) async {
  for (var intento = 0; ; intento++) {
    try {
      prenda.aplicarFicha(await ServicioIA.instancia.clasificar(jpegsIA));
      return null;
    } on ErrorIA catch (e) {
      if (reintentar && intento == 0 && e.pasajero) {
        await Future<void>.delayed(const Duration(seconds: 20));
        continue;
      }
      return e.mensaje;
    } catch (e) {
      debugPrint('completarFicha: $e');
      return 'No se pudo reconocer la prenda; completa la ficha a mano.';
    }
  }
}

/// Corrige los colores de la IA con los medidos en la prenda recortada (si falla, quedan los de la IA).
Future<void> medirColores(Prenda prenda, Uint8List? recorte) async {
  if (recorte == null || prenda.coloresHex.isEmpty) return;
  try {
    prenda.coloresHex = Imagenes.ajustarColores(prenda.coloresHex, await Imagenes.coloresDominantes(recorte));
  } catch (_) {}
}

/// Sube las fotos (original, recorte, miniatura y extras) y crea la prenda. Si algo falla, borra lo subido.
Future<void> guardarPrendaNueva(Prenda prenda, {required Uint8List original, Uint8List? recorte, List<Uint8List> extras = const []}) async {
  final repo = Repositorio.instancia;
  final subidas = <String>[];
  try {
    prenda.foto = await repo.subirFoto(original, carpeta: 'prendas', extension: 'jpg');
    subidas.add(prenda.foto);
    if (recorte != null) {
      prenda.fotoRecorte = await repo.subirFoto(recorte, carpeta: 'prendas', extension: 'png');
      subidas.add(prenda.fotoRecorte!);
    }
    await repo.crearMiniatura(prenda, recorte ?? original);
    if (prenda.miniatura != null) subidas.add(prenda.miniatura!);
    prenda.fotosExtra = [];
    for (final e in extras) {
      final ruta = await repo.subirFoto(e, carpeta: 'prendas', extension: extensionDe(e));
      subidas.add(ruta);
      prenda.fotosExtra = [...prenda.fotosExtra, ruta];
    }
    await repo.crearPrenda(prenda);
  } catch (_) {
    for (final r in subidas) {
      repo.borrarFoto(r).ignore(); // no dejar fotos huérfanas si falló el registro
    }
    prenda
      ..foto = ''
      ..fotoRecorte = null
      ..miniatura = null
      ..fotosExtra = [];
    rethrow;
  }
}
