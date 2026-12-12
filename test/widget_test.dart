import 'package:image/image.dart' as img;
import 'package:armario/modelos.dart';
import 'package:armario/servicios/ia.dart';
import 'package:armario/servicios/imagenes.dart';
import 'package:armario/servicios/instruccion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Prenda: aplica la ficha de la IA y la convierte a mapa', () {
    final p = Prenda(categoria: Categoria.superior, foto: 'u/prendas/1.jpg')
      ..aplicarFicha({
        'categoria': 'calzado',
        'subcategoria': 'tenis',
        'nombre': 'Tenis blancos',
        'colores': ['blanco'],
        'colores_hex': ['#FFFFFF'],
        'estilos': ['urbano'],
        'formalidad': 2,
        'temporadas': ['calido'],
      });
    expect(p.categoria, Categoria.calzado);
    expect(p.titulo, 'Tenis blancos');
    expect(p.aMapa()['categoria'], 'calzado');
    expect(p.fotoVisible, 'u/prendas/1.jpg');
  });

  test('Colores hex inválidos caen en gris', () {
    expect(colorDeHex('#FF0000'), const Color(0xFFFF0000));
    expect(colorDeHex('rojo'), Colors.grey);
  });

  test('Categoría desconocida cae en accesorio', () {
    expect(Categoria.de('sombrero-raro'), Categoria.accesorio);
  });

  test('Ficha: material y corte válidos se guardan; valores inventados se descartan', () {
    final p = Prenda(categoria: Categoria.superior, foto: 'f.jpg')..aplicarFicha({'categoria': 'superior', 'material': 'lino', 'ajuste': 'holgado'});
    expect(p.aMapa()['material'], 'lino');
    expect(p.aMapa()['ajuste'], 'holgado');
    p.aplicarFicha({'categoria': 'superior', 'material': 'kevlar', 'ajuste': 'gigante'});
    expect(p.material, isNull);
    expect(p.ajuste, isNull);
  });

  test('Colores: el hex de la IA se cambia por el color medido más cercano', () {
    final medidos = [('#1F2A44', .7), ('#F2F2F2', .25), ('#B00020', .02)];
    // Azul marino aproximado → azul medido; blanco → blanco medido; rojo lejano y poco presente → se conserva.
    expect(Imagenes.ajustarColores(['#000080', '#FFFFFF', '#FF0000'], medidos), ['#1F2A44', '#F2F2F2', '#FF0000']);
    expect(Imagenes.ajustarColores(['#000080'], []), ['#000080']);
  });

  test('instrucción para Gemini/ChatGPT: incluye todas las prendas, de arriba abajo, numeradas con su foto', () {
    final t = instruccionImagen([
      Prenda(categoria: Categoria.calzado, foto: 'c.jpg', nombre: 'Tenis negros', colores: ['negro', 'rojo']),
      Prenda(categoria: Categoria.superior, foto: 's.jpg', nombre: 'Camisa oliva', material: 'algodon', ajuste: 'regular'),
      Prenda(categoria: Categoria.inferior, foto: 'i.jpg', nombre: 'Chino beige'),
    ]);
    expect(t, contains('Te adjunto 4 fotos'));
    expect(t, contains('TODAS estas 3 prendas'));
    expect(t, contains('1. Camisa oliva (parte de arriba; algodón; ajuste regular) → foto 2'));
    expect(t, contains('2. Chino beige (parte de abajo) → foto 3'));
    expect(t, contains('3. Tenis negros (calzado, en ambos pies; color negro, rojo) → foto 4'));
  });

  test('instrucción: las fotos extra de una prenda se numeran seguidas', () {
    final t = instruccionImagen([
      Prenda(categoria: Categoria.superior, foto: 's.jpg', nombre: 'Camiseta blanca estampado tigre', fotosExtra: ['a.jpg', 'b.jpg']),
      Prenda(categoria: Categoria.inferior, foto: 'i.jpg', nombre: 'Jean azul'),
    ]);
    expect(t, contains('Te adjunto 5 fotos'));
    expect(t, contains('→ fotos 2, 3 y 4'));
    expect(t, contains('Jean azul (parte de abajo) → foto 5'));
    expect(t, contains('son la misma prenda'));
  });

  test('miniatura: PNG si tiene transparencia, JPEG si no, y lado máximo 420', () async {
    final conAlfa = img.Image(width: 1000, height: 800, numChannels: 4)..clear(img.ColorRgba8(0, 0, 0, 0));
    final m1 = await Imagenes.miniatura(img.encodePng(conAlfa));
    expect(m1.extension, 'png');
    final d1 = img.decodeImage(m1.bytes)!;
    expect(d1.width, 420);

    final sinAlfa = img.Image(width: 600, height: 1200)..clear(img.ColorRgb8(200, 30, 30));
    final m2 = await Imagenes.miniatura(img.encodeJpg(sinAlfa));
    expect(m2.extension, 'jpg');
    expect(img.decodeImage(m2.bytes)!.height, 420);
  });

  test('¿Me sirve?: lee la respuesta del servidor y tolera campos faltantes', () {
    final a = AnalisisCompra.desdeMapa({
      'prenda': {'nombre': 'Chaqueta verde oliva', 'categoria': 'abrigo'},
      'veredicto': 'comprala',
      'puntaje': 8,
      'resumen': 'Suma mucho a tu armario.',
      'razones': ['Combina con 7 prendas'],
      'combina_con': ['a', 'b'],
      'conjuntos': [
        {'nombre': 'Casual', 'explicacion': 'Neutros', 'prendas': ['a', 'b']},
      ],
    });
    expect(a.categoria, Categoria.abrigo);
    expect(a.puntaje, 8);
    expect(a.parecidas, isEmpty);
    expect(a.conjuntos.single.prendas, ['a', 'b']);
    expect(AnalisisCompra.desdeMapa({}).veredicto, 'piensalo');
  });

  test('historial: reconoce el mismo look y dice hace cuánto', () {
    final u = Uso(fecha: DateTime(2026, 12, 1), prendas: ['a', 'b', 'c'], conjunto: 'k1');
    expect(u.mismoQue(conjuntoId: 'k1', prendasLook: ['x']), isTrue);
    expect(u.mismoQue(prendasLook: ['c', 'b', 'a']), isTrue);
    expect(u.mismoQue(prendasLook: ['a', 'b']), isFalse);
    expect(Uso.desdeMapa({'id': 3, 'fecha': '2026-12-01', 'prendas': ['a']}).aMapa()['fecha'], '2026-12-01');
    final hoy = DateTime.now();
    expect(haceCuanto(hoy), 'hoy');
    expect(haceCuanto(hoy.subtract(const Duration(days: 1))), 'ayer');
    expect(haceCuanto(hoy.subtract(const Duration(days: 5))), 'hace 5 días');
    expect(haceCuanto(hoy.subtract(const Duration(days: 21))), 'hace 3 semanas');
  });

  test('lo que me falta: lee piezas y sobrantes con valores por defecto', () {
    final a = AnalisisArmario.desdeMapa({
      'resumen': 'Mucho casual oscuro.',
      'fortalezas': ['Buenos básicos'],
      'faltan': [
        {'nombre': 'Pantalón beige', 'categoria': 'inferior', 'colores': ['beige'], 'por_que': 'Aclara', 'combina_con': ['a'], 'prioridad': 1, 'busqueda': 'pantalón chino beige'},
        {'nombre': 'Blazer'},
      ],
      'sobra': [
        {'texto': 'Muchas camisetas negras', 'prendas': ['b', 'c']},
      ],
    });
    expect(a.faltan.first.categoria, Categoria.inferior);
    expect(a.faltan.first.prioridad, 1);
    expect(a.faltan.last.prioridad, 2);
    expect(a.faltan.last.busqueda, 'Blazer');
    expect(a.sobra.single.prendas, ['b', 'c']);
    expect(AnalisisArmario.desdeMapa({}).faltan, isEmpty);
  });

  test('¿Cuál me pongo?: lee la votación, cuenta votos y sabe si cerró', () {
    final v = Votacion.desdeMapa({
      'id': 'v1',
      'pregunta': '¿Para la cita?',
      'opciones': [
        {'nombre': 'Look A', 'prendas': ['a', 'b'], 'conjunto': 'k1'},
        {'nombre': 'Look B', 'prendas': ['c']},
      ],
      'cierra': DateTime.now().add(const Duration(hours: 3)).toUtc().toIso8601String(),
    });
    expect(v.opciones.last.conjunto, isNull);
    expect(v.cerrada, isFalse);
    Voto voto(String votacion, int opcion) => Voto(votacion: votacion, opcion: opcion, creado: DateTime.now());
    expect(v.conteo([voto('v1', 0), voto('v1', 1), voto('v1', 1), voto('otra', 0), voto('v1', 7)]), [1, 2]);
    expect(v.aMapa()['opciones'], hasLength(2));
    expect(Votacion.desdeMapa({...v.aMapa(), 'elegida': 1}).cerrada, isTrue);
  });

  test('maleta: lee el plan del servidor y cuenta lo empacado', () {
    final m = Maleta.desdeMapa({
      'id': 'm1',
      'destino': 'Cartagena',
      'desde': '2026-12-20',
      'hasta': '2026-12-23',
      'equipaje': 'mochila',
      'marcadas': ['a', 'extra:Pijama', 'zz'],
      'plan': {
        'lugar': 'Cartagena de Indias, Colombia',
        'clima': [
          {'fecha': '2026-12-20', 'tmin': 26, 'tmax': 32, 'lluvia': '20 %', 'estimado': false},
        ],
        'llevar': ['a', 'b'],
        'dias': [
          {'fecha': '2026-12-20', 'plan': 'Viaje', 'prendas': ['a', 'b'], 'nota': ''},
        ],
        'extras': ['Pijama', 'Bloqueador'],
      },
    });
    expect(m.noches, 3);
    expect(m.lugar, startsWith('Cartagena de Indias'));
    expect(m.totalPorEmpacar, 4);
    expect(m.empacadas, 2); // 'zz' ya no está en la lista: no cuenta
    expect(m.clima.single.tmax, 32);
    expect(m.dias.single.prendas, ['a', 'b']);
    expect(m.faltan, isEmpty);
  });
}
