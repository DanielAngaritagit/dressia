import '../modelos.dart';

/// Orden de arriba abajo y cómo se lleva cada categoría.
const _rol = {
  Categoria.abrigo: 'encima de todo (chaqueta/abrigo)',
  Categoria.superior: 'parte de arriba',
  Categoria.vestido: 'vestido',
  Categoria.inferior: 'parte de abajo',
  Categoria.calzado: 'calzado, en ambos pies',
  Categoria.bolso: 'bolso, llevado en la mano o al hombro',
  Categoria.accesorio: 'accesorio, donde corresponde (gorra en la cabeza, reloj en la muñeca, cinturón en la cintura, gafas en la cara)',
  Categoria.joyeria: 'joyería, donde corresponde',
};

/// Prendas ordenadas de arriba abajo (así se adjuntan las fotos y se numeran en la instrucción).
List<Prenda> ordenarParaFoto(List<Prenda> prendas) {
  final orden = _rol.keys.toList();
  return [...prendas]..sort((a, b) => orden.indexOf(a.categoria).compareTo(orden.indexOf(b.categoria)));
}

/// Instrucción para pegar en Gemini, ChatGPT u otra IA de imágenes junto con las fotos:
/// la foto 1 es la persona y las siguientes son las prendas, en el mismo orden de la lista.
String instruccionImagen(List<Prenda> prendas) {
  final orden = ordenarParaFoto(prendas);
  // Foto 1 = la persona; luego, por prenda, su foto principal y sus fotos extra (espalda, detalle…).
  var siguiente = 2;
  final lineas = <String>[];
  for (var i = 0; i < orden.length; i++) {
    final n = 1 + orden[i].fotosExtra.length;
    lineas.add('${i + 1}. ${_linea(orden[i], fotos: [for (var k = 0; k < n; k++) siguiente + k])}');
    siguiente += n;
  }
  final total = siguiente - 1;
  final lista = lineas.join('\n');
  final hayExtra = orden.any((p) => p.fotosExtra.isNotEmpty);
  return '''Te adjunto $total fotos. La foto 1 soy yo (cuerpo completo). Las fotos 2 a $total son prendas de mi armario${hayExtra ? ' (cuando una prenda tiene varias fotos, son la misma prenda: frente, espalda o detalle del estampado)' : ''}.

Genera una fotografía realista de cuerpo completo de mí —la misma persona de la foto 1: misma cara, peinado, tono de piel, complexión y estatura— vistiendo a la vez TODAS estas ${orden.length} prendas:
$lista

Reglas:
- Reemplaza por completo la ropa y los accesorios que llevo en la foto 1; no omitas ninguna prenda de la lista y no agregues otras.
- Copia cada prenda tal como se ve en sus fotos: mismo color, estampado (delante y detrás), logos, textura, largo y corte, con caída y arrugas naturales.
- No cambies mi cara ni mi cuerpo.
- De pie, de frente, en pose natural, de la cabeza a los pies (que se vea el calzado).
- Fondo de estudio gris claro, luz de día suave, estilo fotografía de moda, nítida, formato vertical 3:4.''';
}

String _linea(Prenda p, {required List<int> fotos}) {
  final detalles = [
    _rol[p.categoria],
    if (p.colores.isNotEmpty) 'color ${p.colores.take(3).join(', ')}',
    if (p.material != null && p.material != 'otro') materialesDisponibles[p.material]?.toLowerCase() ?? p.material,
    if (p.patron != null && p.patron != 'liso') 'estampado ${p.patron}',
    if (p.ajuste != null) 'ajuste ${p.ajuste}',
  ].whereType<String>().join('; ');
  final cuales = fotos.length == 1
      ? 'foto ${fotos.first}'
      : 'fotos ${fotos.sublist(0, fotos.length - 1).join(', ')} y ${fotos.last}';
  return '${p.titulo} ($detalles) → $cuales';
}
