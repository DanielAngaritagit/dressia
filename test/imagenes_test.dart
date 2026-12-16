import 'package:armario/servicios/alta_prenda.dart';
import 'package:armario/servicios/imagenes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  test('un PNG sin fondo pasa a JPEG sobre blanco (no negro)', () async {
    final png = img.Image(width: 40, height: 40, numChannels: 4); // todo transparente
    for (var y = 15; y < 25; y++) {
      for (var x = 15; x < 25; x++) {
        png.setPixelRgba(x, y, 200, 30, 30, 255);
      }
    }
    final bytes = img.encodePng(png);
    expect(extensionDe(bytes), 'png');
    final jpeg = await Imagenes.jpeg(bytes);
    expect(extensionDe(jpeg), 'jpg');
    final esquina = img.decodeJpg(jpeg)!.getPixel(2, 2);
    expect(esquina.r, greaterThan(240));
    expect(esquina.g, greaterThan(240));
  });
}
