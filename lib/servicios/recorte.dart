import 'dart:typed_data';

import 'recorte_stub.dart'
    if (dart.library.js_interop) 'recorte_web.dart'
    if (dart.library.io) 'recorte_movil.dart' as impl;

/// Quita el fondo de la foto de una prenda EN EL DISPOSITIVO (sin enviarla a ningún servidor):
/// Android usa ML Kit; la web usa un modelo que corre en el navegador.
/// Devuelve un PNG con transparencia, o null si no se pudo (se usa entonces la foto original).
Future<Uint8List?> quitarFondo(Uint8List bytes) => impl.quitarFondo(bytes);
