import 'dart:js_interop';
import 'dart:typed_data';

/// Definida en web/index.html: usa @imgly/background-removal (modelo que corre en el navegador).
@JS('armarioQuitarFondo')
external JSPromise<JSUint8Array> _quitarFondo(JSUint8Array bytes);

/// Por qué falló el último recorte.
String? motivoFallo;

/// En el navegador el modelo se descarga al usarlo por primera vez: no hay nada que preparar.
Future<bool> preparar() async => true;

Future<Uint8List?> quitarFondo(Uint8List bytes) async {
  try {
    final r = await _quitarFondo(bytes.toJS).toDart;
    return r.toDart;
  } catch (e) {
    motivoFallo = 'No se pudo quitar el fondo en el navegador ($e).';
    return null;
  }
}
