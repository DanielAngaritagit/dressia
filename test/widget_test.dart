import 'package:armario/modelos.dart';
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
}
