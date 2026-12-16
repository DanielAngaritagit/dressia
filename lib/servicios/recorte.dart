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
Future<Uint8List?> quitarFondo(Uint8List bytes) => impl.quitarFondo(bytes);

/// Deja listo el modelo (en Android lo descarga Google Play la primera vez). false si no se pudo.
Future<bool> prepararRecorte() => impl.preparar();

/// Motivo legible del último recorte fallido (o null).
String? get motivoFalloRecorte => impl.motivoFallo;

/// Quita el fondo de una prenda YA guardada (se guardó con la foto completa) y guarda el recorte.
/// Devuelve false si el modelo no logró separar la prenda del fondo; lanza si falla la conexión.
Future<bool> recortarPrendaGuardada(Prenda p) async {
  final repo = Repositorio.instancia;
  final png = await quitarFondo(await repo.bajarFoto(p.foto));
  if (png == null) return false;
  final recorte = await Imagenes.pngRecorte(png);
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
  for (var i = 0; i < nuevas.length; i++) {
    if (!nuevas[i].endsWith('.jpg')) continue;
    final png = await quitarFondo(await repo.bajarFoto(nuevas[i]));
    if (png == null) continue;
    final ruta = await repo.subirFoto(await Imagenes.pngRecorte(png), carpeta: 'prendas', extension: 'png');
    subidas.add(ruta);
    viejas.add(nuevas[i]);
    nuevas[i] = ruta;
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
