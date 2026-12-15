import 'package:armario/modelos.dart';
import 'package:armario/servicios/armonia.dart';
import 'package:flutter_test/flutter_test.dart';

Prenda _p(String id, Categoria c, String tipo, String hex, {String patron = 'liso', String estado = 'disponible'}) =>
    Prenda(id: id, categoria: c, subcategoria: tipo, coloresHex: [hex], patron: patron, foto: '', estado: estado);

void main() {
  final blanca = _p('1', Categoria.superior, 'camisa', '#F7F7F5');
  final hueso = _p('2', Categoria.superior, 'camisa', '#EDE6D6');
  final negra = _p('3', Categoria.superior, 'camisa', '#1A1A1A');
  final camisetaBlanca = _p('4', Categoria.superior, 'camiseta', '#F5F5F5');
  final jean = _p('5', Categoria.inferior, 'jean', '#1F2A44');
  final pantalonRojo = _p('6', Categoria.inferior, 'pantalón', '#C62828');
  final verde = _p('7', Categoria.inferior, 'pantalón', '#2E8B57');
  final tenisCesto = _p('8', Categoria.calzado, 'tenis', '#F7F7F5', estado: 'cesto');
  final armario = [blanca, hueso, negra, camisetaBlanca, jean, pantalonRojo, verde, tenisCesto];

  test('una camisa blanca nueva se parece a la blanca y la hueso, no a la negra ni a la camiseta', () {
    final nueva = _p('n', Categoria.superior, 'camisas', '#F4F4F2');
    expect(parecidas(nueva, armario).map((p) => p.id), ['1', '2']);
  });

  test('un estampado no se confunde con una lisa del mismo color', () {
    final nueva = _p('n', Categoria.superior, 'camisa', '#F7F7F5', patron: 'rayas');
    expect(parecidas(nueva, armario), isEmpty);
  });

  test('combinaciones: neutros con todo, complementarios, excluye misma categoría y prendas en el cesto', () {
    final ids = combinaciones(blanca, armario).map((c) => c.prenda.id).toSet();
    expect(ids, {'5', '6', '7'});
    final verdeRojo = armonia(ColorPrenda.de('#2E8B57')!, ColorPrenda.de('#C62828')!);
    expect(verdeRojo?.$1, 'Complementarios');
    expect(ColorPrenda.de('#1F2A44')!.neutro, isTrue); // azul marino
    expect(ColorPrenda.de('#EDE6D6')!.neutro, isTrue); // hueso
    expect(ColorPrenda.de('#C62828')!.neutro, isFalse);
  });

  test('evaluarLook: combina, avisa choques y lo que falta', () {
    final ok = evaluarLook([blanca, jean]);
    expect(ok.bien, isTrue);
    expect(ok.falta, 'Falta: calzado');
    final choque = evaluarLook([
      _p('a', Categoria.superior, 'camisa', '#C62828'),
      _p('b', Categoria.inferior, 'pantalón', '#E8772E'),
      _p('c', Categoria.calzado, 'tenis', '#2F5DA8'),
    ]);
    expect(choque.bien, isFalse);
    expect(choque.falta, isNull);
    final rojoMorado = evaluarLook([_p('a', Categoria.superior, 'camisa', '#C62828'), _p('b', Categoria.inferior, 'pantalón', '#6B3FA0')]);
    expect(rojoMorado.texto, contains('no armonizan'));
    expect(evaluarLook([blanca]).bien, isFalse);
  });
}
