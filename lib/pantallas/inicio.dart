import 'package:flutter/material.dart';

import '../estado.dart';
import 'armario.dart';
import 'asesor.dart';
import 'conjuntos.dart';
import 'estilista.dart';
import 'perfil.dart';

/// Contenedor principal: barra inferior en el celular y riel lateral en pantallas anchas (tablet/PC).
class Inicio extends StatefulWidget {
  const Inicio({super.key});

  @override
  State<Inicio> createState() => _InicioState();
}

class _InicioState extends State<Inicio> {
  final _datos = DatosArmario();
  int _seccion = 0;
  String? _ancla; // prenda elegida para "armar conjuntos con esta"

  static const _destinos = [
    (Icons.checkroom_outlined, Icons.checkroom, 'Armario'),
    (Icons.auto_awesome_outlined, Icons.auto_awesome, 'Asesor'),
    (Icons.forum_outlined, Icons.forum, 'Estilista'),
    (Icons.style_outlined, Icons.style, 'Conjuntos'),
    (Icons.person_outline, Icons.person, 'Perfil'),
  ];

  void _irAlAsesor(String idPrenda) => setState(() {
        _ancla = idPrenda;
        _seccion = 1;
      });

  @override
  void dispose() {
    _datos.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final paginas = [
      PantallaArmario(alArmarCon: _irAlAsesor),
      PantallaAsesor(ancla: _ancla, alLimpiarAncla: () => setState(() => _ancla = null)),
      const PantallaEstilista(),
      const PantallaConjuntos(),
      const PantallaPerfil(),
    ];
    return Armario(
      datos: _datos,
      child: LayoutBuilder(builder: (context, c) {
        final ancho = c.maxWidth >= 840;
        final contenido = IndexedStack(index: _seccion, children: paginas);
        if (!ancho) {
          return Scaffold(
            body: contenido,
            bottomNavigationBar: NavigationBar(
              selectedIndex: _seccion,
              onDestinationSelected: (i) => setState(() => _seccion = i),
              destinations: [
                for (final d in _destinos) NavigationDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: d.$3),
              ],
            ),
          );
        }
        return Scaffold(
          body: Row(children: [
            NavigationRail(
              selectedIndex: _seccion,
              onDestinationSelected: (i) => setState(() => _seccion = i),
              labelType: NavigationRailLabelType.all,
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Icon(Icons.checkroom_rounded, size: 32, color: Theme.of(context).colorScheme.primary),
              ),
              destinations: [
                for (final d in _destinos) NavigationRailDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: Text(d.$3)),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: contenido),
          ]),
        );
      }),
    );
  }
}
