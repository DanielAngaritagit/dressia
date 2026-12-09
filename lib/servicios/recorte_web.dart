import 'dart:js_interop';
import 'dart:typed_data';

/// Definida en web/index.html: usa @imgly/background-removal (modelo que corre en el navegador).
@JS('armarioQuitarFondo')
external JSPromise<JSUint8Array> _quitarFondo(JSUint8Array bytes);

Future<Uint8List?> quitarFondo(Uint8List bytes) async {
  try {
    final r = await _quitarFondo(bytes.toJS).toDart;
    return r.toDart;
  } catch (_) {
    return null;
  }
}
