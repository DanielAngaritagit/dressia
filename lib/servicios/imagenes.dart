import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// Reduce y comprime fotos antes de subirlas: ahorra datos móviles y espacio del plan gratuito.
class Imagenes {
  /// JPEG de lado mayor [lado] px (para la foto original y para enviar a la IA).
  static Future<Uint8List> jpeg(Uint8List bytes, {int lado = 1280, int calidad = 82}) =>
      compute(_jpeg, (bytes, lado, calidad));

  /// PNG con transparencia, recortado a su contenido visible y reducido (prenda sin fondo).
  static Future<Uint8List> pngRecorte(Uint8List bytes, {int lado = 1024}) => compute(_png, (bytes, lado));

  /// Miniatura liviana (lado máx. 420 px) para la cuadrícula y los collages.
  /// Si la foto tiene transparencia (recorte sin fondo) queda en PNG; si no, en JPEG (mucho más liviano).
  static Future<({Uint8List bytes, String extension})> miniatura(Uint8List bytes) => compute(_miniatura, bytes);

  /// Colores dominantes REALES de la prenda (sólo píxeles visibles del recorte sin fondo):
  /// lista de (hex, proporción) ordenada de mayor a menor.
  static Future<List<(String, double)>> coloresDominantes(Uint8List png) => compute(_dominantes, png);

  /// La IA nombra bien los colores pero su hex es aproximado: cada hex se cambia por el color medido
  /// más parecido de la foto (si es razonablemente cercano). Así las bolitas de color coinciden con la prenda.
  static List<String> ajustarColores(List<String> hexIA, List<(String, double)> medidos) {
    final utiles = medidos.where((m) => m.$2 >= .04).toList();
    if (utiles.isEmpty) return hexIA;
    return [
      for (final h in hexIA)
        () {
          final c = _rgb(h);
          if (c == null) return h;
          (String, double)? mejor;
          var distMin = double.infinity;
          for (final m in utiles) {
            final d = _distancia(c, _rgb(m.$1)!);
            if (d < distMin) {
              distMin = d;
              mejor = m;
            }
          }
          return distMin <= 170 ? mejor!.$1 : h; // umbral "redmean": mismo color con otro tono o luz
        }(),
    ];
  }
}

(int, int, int)? _rgb(String hex) {
  final h = hex.replaceAll('#', '');
  final v = h.length == 6 ? int.tryParse(h, radix: 16) : null;
  return v == null ? null : ((v >> 16) & 255, (v >> 8) & 255, v & 255);
}

String _hex(int r, int g, int b) => '#${[r, g, b].map((x) => x.clamp(0, 255).toRadixString(16).padLeft(2, '0')).join().toUpperCase()}';

/// Distancia de color "redmean": aproxima la percepción humana mejor que la euclidiana simple.
double _distancia((int, int, int) a, (int, int, int) b) {
  final rm = (a.$1 + b.$1) / 2;
  final dr = (a.$1 - b.$1).toDouble(), dg = (a.$2 - b.$2).toDouble(), db = (a.$3 - b.$3).toDouble();
  return math.sqrt((2 + rm / 256) * dr * dr + 4 * dg * dg + (2 + (255 - rm) / 256) * db * db);
}

/// k-means (k=5) sobre una versión reducida de la prenda, ignorando el fondo transparente.
List<(String, double)> _dominantes(Uint8List png) {
  final i = img.decodeImage(png);
  if (i == null) return [];
  final p = img.copyResize(i, width: math.min(64, i.width));
  final pix = <(int, int, int)>[];
  for (final px in p) {
    if (!p.hasAlpha || px.a >= 200) pix.add((px.r.toInt(), px.g.toInt(), px.b.toInt()));
  }
  if (pix.length < 20) return [];
  const k = 5;
  // Centros iniciales repartidos a lo largo de los píxeles (determinista).
  var centros = [for (var j = 0; j < k; j++) pix[(j * pix.length) ~/ k]];
  var asign = List<int>.filled(pix.length, 0);
  for (var vuelta = 0; vuelta < 10; vuelta++) {
    for (var n = 0; n < pix.length; n++) {
      var mejor = 0;
      var dmin = double.infinity;
      for (var j = 0; j < k; j++) {
        final d = _distancia(pix[n], centros[j]);
        if (d < dmin) {
          dmin = d;
          mejor = j;
        }
      }
      asign[n] = mejor;
    }
    final suma = List.generate(k, (_) => [0, 0, 0, 0]);
    for (var n = 0; n < pix.length; n++) {
      final s = suma[asign[n]];
      s[0] += pix[n].$1;
      s[1] += pix[n].$2;
      s[2] += pix[n].$3;
      s[3]++;
    }
    centros = [for (var j = 0; j < k; j++) suma[j][3] == 0 ? centros[j] : (suma[j][0] ~/ suma[j][3], suma[j][1] ~/ suma[j][3], suma[j][2] ~/ suma[j][3])];
  }
  final cuenta = List<int>.filled(k, 0);
  for (final a in asign) {
    cuenta[a]++;
  }
  final res = [for (var j = 0; j < k; j++) if (cuenta[j] > 0) (_hex(centros[j].$1, centros[j].$2, centros[j].$3), cuenta[j] / pix.length)];
  res.sort((a, b) => b.$2.compareTo(a.$2));
  return res;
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

Uint8List _jpeg((Uint8List, int, int) a) {
  var i = _reducir(_orientada(a.$1), a.$2);
  if (i.hasAlpha) {
    // Prenda sin fondo (PNG): en JPEG lo transparente quedaría negro; se pone sobre blanco (mejor para la IA).
    final fondo = img.Image(width: i.width, height: i.height)..clear(img.ColorRgb8(255, 255, 255));
    i = img.compositeImage(fondo, i);
  }
  return img.encodeJpg(i, quality: a.$3);
}

Uint8List _png((Uint8List, int) a) {
  var i = _orientada(a.$1);
  // Recorta los bordes totalmente transparentes para que la prenda ocupe todo el cuadro
  final recortada = img.trim(i, mode: img.TrimMode.transparent);
  if (recortada.width > 8 && recortada.height > 8) i = recortada;
  return img.encodePng(_reducir(i, a.$2), level: 6);
}

({Uint8List bytes, String extension}) _miniatura(Uint8List bytes) {
  final i = _reducir(_orientada(bytes), 420);
  return i.hasAlpha
      ? (bytes: img.encodePng(i, level: 9), extension: 'png')
      : (bytes: img.encodeJpg(i, quality: 82), extension: 'jpg');
}
