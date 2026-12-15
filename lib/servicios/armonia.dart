import 'dart:math' as math;

import '../modelos.dart';

/// Reglas de color sin IA (no gasta cuota y responde al instante):
/// - «¿Ya tengo algo así?»: misma categoría y tipo, mismo patrón y color casi igual.
/// - «Combina con»: armonías clásicas del círculo cromático (neutros, análogos, complementarios, triádicos).

/// Color en espacio HSL (tono 0–360, saturación y luminosidad 0–1) y CIELAB (para distancias que se perciben igual).
class ColorPrenda {
  ColorPrenda._(this.h, this.s, this.l, this.lab);
  final double h, s, l;
  final (double, double, double) lab;

  static ColorPrenda? de(String? hex) {
    final v = hex == null ? null : int.tryParse(hex.replaceAll('#', ''), radix: 16);
    if (v == null || hex!.replaceAll('#', '').length != 6) return null;
    final r = ((v >> 16) & 255) / 255, g = ((v >> 8) & 255) / 255, b = (v & 255) / 255;
    final mx = math.max(r, math.max(g, b)), mn = math.min(r, math.min(g, b)), d = mx - mn;
    final l = (mx + mn) / 2;
    final s = d == 0 ? 0.0 : d / (1 - (2 * l - 1).abs());
    double h = 0;
    if (d != 0) {
      if (mx == r) {
        h = 60 * (((g - b) / d) % 6);
      } else if (mx == g) {
        h = 60 * ((b - r) / d + 2);
      } else {
        h = 60 * ((r - g) / d + 4);
      }
    }
    return ColorPrenda._((h + 360) % 360, s, l, _lab(r, g, b));
  }

  /// Neutros: combinan con todo. Incluye blancos/hueso/negros/grises, beige-camel-café y azul marino (como el denim oscuro).
  bool get neutro => s < .18 || l > .88 || l < .14 || (h >= 18 && h <= 50 && s < .5 && l < .8) || (h >= 200 && h <= 245 && l < .28);

  double distancia(ColorPrenda o) {
    final (a1, a2, a3) = lab;
    final (b1, b2, b3) = o.lab;
    return math.sqrt(math.pow(a1 - b1, 2) + math.pow(a2 - b2, 2) + math.pow(a3 - b3, 2));
  }
}

(double, double, double) _lab(double r, double g, double b) {
  double lin(double c) => c <= .04045 ? c / 12.92 : math.pow((c + .055) / 1.055, 2.4).toDouble();
  final rl = lin(r), gl = lin(g), bl = lin(b);
  final x = (rl * .4124 + gl * .3576 + bl * .1805) / .95047;
  final y = rl * .2126 + gl * .7152 + bl * .0722;
  final z = (rl * .0193 + gl * .1192 + bl * .9505) / 1.08883;
  double f(double t) => t > .008856 ? math.pow(t, 1 / 3).toDouble() : 7.787 * t + 16 / 116;
  return (116 * f(y) - 16, 500 * (f(x) - f(y)), 200 * (f(y) - f(z)));
}

String _normal(String? s) => (s ?? '')
    .toLowerCase()
    .trim()
    .replaceAll(RegExp('[áà]'), 'a')
    .replaceAll(RegExp('[éè]'), 'e')
    .replaceAll(RegExp('[íì]'), 'i')
    .replaceAll(RegExp('[óò]'), 'o')
    .replaceAll(RegExp('[úù]'), 'u')
    .replaceAll(RegExp(r's$'), '');

bool _liso(String? patron) {
  final p = _normal(patron);
  return p.isEmpty || p == 'liso' || p == 'liso/a' || p == 'solido';
}

/// Prendas del armario que se parecen mucho a [nueva] (para avisar antes de guardarla o comprarla). Más parecida primero.
List<Prenda> parecidas(Prenda nueva, Iterable<Prenda> armario) {
  final c = ColorPrenda.de(nueva.coloresHex.firstOrNull);
  if (c == null) return [];
  final tipo = _normal(nueva.subcategoria);
  final res = <(Prenda, double)>[];
  for (final p in armario) {
    if (p.id != null && p.id == nueva.id) continue;
    if (p.categoria != nueva.categoria) continue;
    final otroTipo = _normal(p.subcategoria);
    if (tipo.isNotEmpty && otroTipo.isNotEmpty && tipo != otroTipo) continue;
    if (_liso(p.patron) != _liso(nueva.patron)) continue;
    if (!_liso(nueva.patron) && _normal(p.patron) != _normal(nueva.patron)) continue;
    final o = ColorPrenda.de(p.coloresHex.firstOrNull);
    if (o == null) continue;
    final d = c.distancia(o);
    if (d <= 14) res.add((p, d));
  }
  res.sort((a, b) => a.$2.compareTo(b.$2));
  return [for (final r in res.take(4)) r.$1];
}

/// Una prenda que combina con otra y por qué (en palabras sencillas).
class Combinacion {
  const Combinacion(this.prenda, this.motivo, this.puntaje);
  final Prenda prenda;
  final String motivo;
  final double puntaje;
}

/// Qué categorías se ponen juntas en un look.
bool _vanJuntas(Categoria a, Categoria b) {
  if (a == b) return false;
  const complementos = {Categoria.bolso, Categoria.accesorio, Categoria.joyeria};
  if (complementos.contains(a) && complementos.contains(b)) return false;
  final vestido = a == Categoria.vestido ? b : (b == Categoria.vestido ? a : null);
  if (vestido == Categoria.superior || vestido == Categoria.inferior) return false;
  return true;
}

double _difTono(double a, double b) {
  final d = (a - b).abs() % 360;
  return d > 180 ? 360 - d : d;
}

/// Motivo y puntaje de la combinación de dos colores, o null si no armonizan.
(String, double)? armonia(ColorPrenda a, ColorPrenda b) {
  if (a.neutro && b.neutro) return ('Neutros', .7);
  if (a.neutro || b.neutro) return ('Con un neutro', .8);
  final dt = _difTono(a.h, b.h);
  if (dt <= 15) return (((a.l - b.l).abs() >= .15) ? ('Tono sobre tono', .85) : ('Mismo color', .55));
  if (dt <= 40) return ('Análogos', .85);
  if (dt >= 140) return ('Complementarios', .9); // en HSL el opuesto real de rojo/verde cae ~140–180°
  if (dt >= 100) return ('Triádicos', .65);
  return null;
}

/// Prendas que combinan con [base] según teoría del color. Sólo las disponibles; mejor puntaje primero.
List<Combinacion> combinaciones(Prenda base, Iterable<Prenda> armario) {
  final c = ColorPrenda.de(base.coloresHex.firstOrNull);
  if (c == null) return [];
  final res = <Combinacion>[];
  for (final p in armario) {
    if (p.id == base.id || !p.disponible || !_vanJuntas(base.categoria, p.categoria)) continue;
    final o = ColorPrenda.de(p.coloresHex.firstOrNull);
    if (o == null) continue;
    final a = armonia(c, o);
    if (a == null) continue;
    var puntaje = a.$2;
    // Dos estampados compiten entre sí; la diferencia grande de formalidad tampoco ayuda.
    if (!_liso(base.patron) && !_liso(p.patron)) puntaje -= .3;
    final fa = base.formalidad, fb = p.formalidad;
    if (fa != null && fb != null && (fa - fb).abs() >= 3) puntaje -= .25;
    if (p.favorita) puntaje += .03;
    if (puntaje >= .5) res.add(Combinacion(p, a.$1, puntaje));
  }
  res.sort((x, y) => y.puntaje.compareTo(x.puntaje));
  return res;
}

/// Opinión rápida sobre un look armado a mano: si los colores armonizan y qué le falta.
class EvaluacionLook {
  const EvaluacionLook({required this.bien, required this.texto, this.falta});
  final bool bien;
  final String texto;
  final String? falta;
}

EvaluacionLook evaluarLook(List<Prenda> prendas) {
  final cats = prendas.map((p) => p.categoria).toSet();
  final faltan = [
    if (!cats.contains(Categoria.vestido) && !cats.contains(Categoria.superior)) 'parte de arriba',
    if (!cats.contains(Categoria.vestido) && !cats.contains(Categoria.inferior)) 'parte de abajo',
    if (!cats.contains(Categoria.calzado)) 'calzado',
  ];
  final falta = faltan.isEmpty ? null : 'Falta: ${faltan.join(', ')}';
  if (prendas.length < 2) {
    return EvaluacionLook(bien: false, texto: 'Elige al menos 2 prendas para ver si combinan.', falta: falta);
  }
  final conColor = [
    for (final p in prendas)
      if (ColorPrenda.de(p.coloresHex.firstOrNull) case final c?) (p, c),
  ];
  final motivos = <String>{};
  for (var i = 0; i < conColor.length; i++) {
    for (var j = i + 1; j < conColor.length; j++) {
      final a = armonia(conColor[i].$2, conColor[j].$2);
      if (a == null) {
        return EvaluacionLook(
          bien: false,
          texto: '«${conColor[i].$1.titulo}» y «${conColor[j].$1.titulo}» no armonizan mucho. Prueba cambiar una por un neutro.',
          falta: falta,
        );
      }
      motivos.add(a.$1);
    }
  }
  final fuertes = conColor.where((x) => !x.$2.neutro).length;
  if (fuertes >= 3) {
    return EvaluacionLook(bien: false, texto: 'Hay $fuertes colores fuertes: baja uno a un neutro (blanco, negro, beige, denim).', falta: falta);
  }
  final estampadas = prendas.where((p) => !_liso(p.patron) && p.categoria != Categoria.joyeria && p.categoria != Categoria.accesorio).length;
  if (estampadas >= 2) return EvaluacionLook(bien: false, texto: 'Dos estampados compiten entre sí: deja uno y acompáñalo con lisas.', falta: falta);
  final fuertesMotivos = [
    for (final m in motivos)
      if (m != 'Neutros' && m != 'Con un neutro') m.toLowerCase(),
  ];
  final partes = [...fuertesMotivos, if (motivos.contains('Neutros') || motivos.contains('Con un neutro')) 'base neutra'];
  final porque = partes.isEmpty ? '' : ': ${partes.length == 1 ? partes.first : '${partes.sublist(0, partes.length - 1).join(', ')} y ${partes.last}'}';
  return EvaluacionLook(bien: true, texto: 'Los colores combinan$porque.', falta: falta);
}
