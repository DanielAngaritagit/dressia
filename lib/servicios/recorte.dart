import 'dart:typed_data';

import '../modelos.dart';
import 'imagenes.dart';
import 'repositorio.dart';

import 'recorte_stub.dart'
    if (dart.library.js_interop) 'recorte_web.dart'
    if (dart.library.io) 'recorte_movil.dart' as impl;

/// Quita el fondo de la foto de una prenda EN EL DISPOSITIVO (sin enviarla a ningún servidor):
/// Android usa ML Kit; la web usa un modelo que corre en el navegador.
/// Devuelve un PNG con transparencia, o null si no se pudo (se usa entonces la foto original).
Future<Uint8List?> quitarFondo(Uint8List bytes) async {
  impl.motivoFallo = null; // que no quede el motivo de otra foto
  final png = await impl.quitarFondo(bytes);
  if (png == null || png.isEmpty) {
    impl.motivoFallo ??= 'No encontré una prenda clara en la foto: prueba con una foto sobre fondo liso.';
    return null;
  }
  return png;
}

/// Quita el fondo y deja el PNG listo para subir (recortado a la prenda). null si no se pudo, con el motivo en [motivoFalloRecorte].
Future<Uint8List?> recortarFoto(Uint8List bytes) async {
  final png = await quitarFondo(bytes);
  if (png == null) return null;
  try {
    return await Imagenes.pngRecorte(png);
  } catch (e) {
    impl.motivoFallo = 'El recorte salió dañado ($e). Se usa la foto completa.';
    return null;
  }
}

/// Deja listo el modelo (en Android lo descarga Google Play la primera vez). false si no se pudo.
Future<bool> prepararRecorte() => impl.preparar();

/// Motivo legible del último recorte fallido (o null).
String? get motivoFalloRecorte => impl.motivoFallo;

/// Quita el fondo de una prenda YA guardada (se guardó con la foto completa) y guarda el recorte.
/// Devuelve false si el modelo no logró separar la prenda del fondo; lanza si falla la conexión.
Future<bool> recortarPrendaGuardada(Prenda p) async {
  final repo = Repositorio.instancia;
  final recorte = await recortarFoto(await repo.bajarFoto(p.foto));
  if (recorte == null) return false;
  final ruta = await repo.subirFoto(recorte, carpeta: 'prendas', extension: 'png');
  p.fotoRecorte = ruta;
  try {
    await repo.guardarRecorte(p);
  } catch (_) {
    p.fotoRecorte = null;
    repo.borrarFoto(ruta).ignore();
    rethrow;
  }
  try {
    await repo.crearMiniatura(p, recorte); // la miniatura vieja aún tenía el fondo
  } catch (_) {}
  return true;
}

/// Quita el fondo a las fotos extra YA guardadas que aún lo tienen (las .jpg). Devuelve cuántas se lograron.
Future<int> recortarFotosExtra(Prenda p) async {
  final repo = Repositorio.instancia;
  final nuevas = [...p.fotosExtra];
  final viejas = <String>[], subidas = <String>[];
  try {
    for (var i = 0; i < nuevas.length; i++) {
      if (!nuevas[i].endsWith('.jpg')) continue;
      final recorte = await recortarFoto(await repo.bajarFoto(nuevas[i]));
      if (recorte == null) continue;
      final ruta = await repo.subirFoto(recorte, carpeta: 'prendas', extension: 'png');
      subidas.add(ruta);
      viejas.add(nuevas[i]);
      nuevas[i] = ruta;
    }
  } catch (_) {
    for (final r in subidas) {
      repo.borrarFoto(r).ignore(); // no dejar fotos huérfanas ocupando el espacio gratis
    }
    rethrow;
  }
  if (subidas.isEmpty) return 0;
  final antes = p.fotosExtra;
  p.fotosExtra = nuevas;
  try {
    await repo.guardarFotosExtra(p);
  } catch (_) {
    p.fotosExtra = antes;
    for (final r in subidas) {
      repo.borrarFoto(r).ignore();
    }
    rethrow;
  }
  for (final v in viejas) {
    repo.borrarFoto(v).ignore();
  }
  return subidas.length;
}
