import 'package:armario/modelos.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('el usuario del correo no cuenta como nombre', () {
    expect(nombreParaSaludar('juanperezgomez', 'juanperezgomez@correo.com'), '');
    expect(nombreParaSaludar('daniel', 'juanperezgomez@correo.com'), 'Daniel');
    expect(nombreParaSaludar('Keiner Daniel', 'x@y.com'), 'Keiner');
    expect(nombreParaSaludar(null, 'x@y.com'), '');
  });
}
