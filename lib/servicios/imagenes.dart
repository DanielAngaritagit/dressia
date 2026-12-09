import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// Reduce y comprime fotos antes de subirlas: ahorra datos móviles y espacio del plan gratuito.
class Imagenes {
  /// JPEG de lado mayor [lado] px (para la foto original y para enviar a la IA).
  static Future<Uint8List> jpeg(Uint8List bytes, {int lado = 1280, int calidad = 82}) =>
      compute(_jpeg, (bytes, lado, calidad));

  /// PNG con transparencia, recortado a su contenido visible y reducido (prenda sin fondo).
  static Future<Uint8List> pngRecorte(Uint8List bytes, {int lado = 1024}) => compute(_png, (bytes, lado));
}

img.Image _orientada(Uint8List bytes) {
  final i = img.decodeImage(bytes);
  if (i == null) throw const FormatException('Formato de imagen no soportado.');
  return img.bakeOrientation(i); // respeta la rotación EXIF de las fotos del celular
}

img.Image _reducir(img.Image i, int lado) {
  if (i.width <= lado && i.height <= lado) return i;
  return i.width >= i.height ? img.copyResize(i, width: lado) : img.copyResize(i, height: lado);
}

Uint8List _jpeg((Uint8List, int, int) a) => img.encodeJpg(_reducir(_orientada(a.$1), a.$2), quality: a.$3);

Uint8List _png((Uint8List, int) a) {
  var i = _orientada(a.$1);
  // Recorta los bordes totalmente transparentes para que la prenda ocupe todo el cuadro
  final recortada = img.trim(i, mode: img.TrimMode.transparent);
  if (recortada.width > 8 && recortada.height > 8) i = recortada;
  return img.encodePng(_reducir(i, a.$2), level: 6);
}
