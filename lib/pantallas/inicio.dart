import 'package:flutter/material.dart';

import '../estado.dart';
import '../tema.dart';
import '../widgets/comunes.dart';
import 'armario.dart';
import 'asesor.dart';
import 'conjuntos.dart';
import 'estilista.dart';
import 'perfil.dart';
import 'prenda.dart';

/// Contenedor principal. Celular: barra flotante abajo con el botón «+» al centro.
/// Tablet/PC: menú lateral (compacto en tablet, con textos en pantallas grandes).
class Inicio extends StatefulWidget {
  const Inicio({super.key, this.datosDePrueba});

  /// Sólo para la vitrina de diseño: datos fijos en lugar de Supabase.
  final DatosArmario? datosDePrueba;

  @override
  State<Inicio> createState() => _InicioState();
}

class _InicioState extends State<Inicio> {
  late final _datos = widget.datosDePrueba ?? DatosArmario();
  int _seccion = 0;
  int _modoAsesor = 0; // 0 = ideas (propuestas), 1 = chat con el estilista
  String? _ancla; // prenda elegida para "armar conjuntos con esta"

  static const _destinos = [
    (Icons.checkroom_outlined, Icons.checkroom, 'Armario'),
    (Icons.grid_view_outlined, Icons.grid_view_rounded, 'Looks'),
    (Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, 'Asesor'),
    (Icons.person_outline_rounded, Icons.person_rounded, 'Tú'),
  ];

  void _irAlAsesor(String idPrenda) => setState(() {
        _ancla = idPrenda;
        _seccion = 2;
        _modoAsesor = 0;
      });

  void _agregar(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => Armario(datos: _datos, child: const PantallaNuevaPrenda())));

  @override
  void initState() {
    super.initState();
    if (widget.datosDePrueba == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) recuperarFotoPerdida(context, _datos);
      });
    }
  }

  @override
  void dispose() {
    _datos.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selector = _SelectorAsesor(actual: _modoAsesor, alCambiar: (i) => setState(() => _modoAsesor = i));
    final paginas = [
      PantallaArmario(alArmarCon: _irAlAsesor),
      const PantallaConjuntos(),
      IndexedStack(index: _modoAsesor, children: [
        PantallaAsesor(ancla: _ancla, alLimpiarAncla: () => setState(() => _ancla = null), titulo: selector),
        PantallaEstilista(titulo: selector),
      ]),
      const PantallaPerfil(),
    ];
    return Armario(
      datos: _datos,
      child: LayoutBuilder(builder: (context, c) {
        final contenido = IndexedStack(index: _seccion, children: paginas);
        if (c.maxWidth < 840) {
          return Scaffold(
            body: contenido,
            bottomNavigationBar: _BarraFlotante(
              seccion: _seccion,
              destinos: _destinos,
              alElegir: (i) => setState(() => _seccion = i),
              alAgregar: () => _agregar(context),
            ),
          );
        }
        return Scaffold(
          body: Row(children: [
            _MenuLateral(
              extendido: c.maxWidth >= 1180,
              seccion: _seccion,
              destinos: _destinos,
              alElegir: (i) => setState(() => _seccion = i),
              alAgregar: () => _agregar(context),
            ),
            Expanded(child: contenido),
          ]),
        );
      }),
    );
  }
}

typedef _Destino = (IconData, IconData, String);

class _BarraFlotante extends StatelessWidget {
  const _BarraFlotante({required this.seccion, required this.destinos, required this.alElegir, required this.alAgregar});
  final int seccion;
  final List<_Destino> destinos;
  final ValueChanged<int> alElegir;
  final VoidCallback alAgregar;

  @override
  Widget build(BuildContext context) {
    Widget item(int i) {
      final d = destinos[i];
      final activo = i == seccion;
      return Expanded(
        child: Semantics(
          selected: activo,
          button: true,
          label: d.$3,
          excludeSemantics: true,
          child: InkResponse(
            onTap: () => alElegir(i),
            radius: 32,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                width: activo ? 52 : 40,
                height: 32,
                decoration: BoxDecoration(
                  color: activo ? Paleta.durazno : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(activo ? d.$2 : d.$1, size: 22, color: activo ? Paleta.realce : Paleta.suave),
              ),
              const SizedBox(height: 3),
              Text(
                d.$3,
                style: TextStyle(fontSize: 11, fontWeight: activo ? FontWeight.w700 : FontWeight.w500, color: activo ? Paleta.texto : Paleta.suave),
              ),
            ]),
          ),
        ),
      );
    }

    // Como la barra de navegación de Material: las etiquetas crecen hasta 130 % (más no caben en 5 botones);
    // el lector de pantalla igual lee el nombre completo de cada sección.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: SafeArea(
      minimum: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Container(
        height: 70,
        decoration: BoxDecoration(
          color: Paleta.realce,
          borderRadius: BorderRadius.circular(35),
          boxShadow: const [BoxShadow(color: Color(0x73000000), blurRadius: 30, offset: Offset(0, 10))],
        ),
        child: Row(children: [
          item(0),
          item(1),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Tooltip(
              message: 'Agregar prenda',
              child: Material(
                color: Paleta.lila,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: alAgregar,
                  child: const SizedBox.square(
                    dimension: 52,
                    child: Icon(Icons.add_rounded, size: 28, color: Paleta.fondo, semanticLabel: 'Agregar prenda'),
                  ),
                ),
              ),
            ),
          ),
          item(2),
          item(3),
        ]),
      ),
      ),
    );
  }
}

class _MenuLateral extends StatelessWidget {
  const _MenuLateral({required this.extendido, required this.seccion, required this.destinos, required this.alElegir, required this.alAgregar});
  final bool extendido;
  final int seccion;
  final List<_Destino> destinos;
  final ValueChanged<int> alElegir;
  final VoidCallback alAgregar;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: extendido ? 248 : 96,
      color: Paleta.superficie,
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: extendido ? 16 : 12, vertical: 20),
          child: Column(crossAxisAlignment: extendido ? CrossAxisAlignment.stretch : CrossAxisAlignment.center, children: [
            Padding(
              padding: EdgeInsets.only(left: extendido ? 8 : 0, bottom: 28),
              child: extendido ? const MarcaDressia(tamano: 26) : const MarcaDressia(tamano: 18, compacta: true),
            ),
            if (extendido)
              FilledButton.icon(onPressed: alAgregar, icon: const Icon(Icons.add_rounded), label: const Text('Agregar prenda'))
            else
              Tooltip(
                message: 'Agregar prenda',
                child: IconButton.filled(
                  onPressed: alAgregar,
                  style: IconButton.styleFrom(minimumSize: const Size(56, 56)),
                  icon: const Icon(Icons.add_rounded, semanticLabel: 'Agregar prenda'),
                ),
              ),
            const SizedBox(height: 24),
            for (var i = 0; i < destinos.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: _ItemMenu(destino: destinos[i], activo: i == seccion, extendido: extendido, alTocar: () => alElegir(i)),
              ),
          ]),
        ),
      ),
    );
  }
}

class _ItemMenu extends StatelessWidget {
  const _ItemMenu({required this.destino, required this.activo, required this.extendido, required this.alTocar});
  final _Destino destino;
  final bool activo, extendido;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final icono = Icon(activo ? destino.$2 : destino.$1, color: activo ? Paleta.realce : Paleta.suave);
    return Semantics(
      selected: activo,
      button: true,
      label: destino.$3,
      excludeSemantics: true,
      child: Material(
        color: activo ? Paleta.durazno : Colors.transparent,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: alTocar,
          child: SizedBox(
            height: 52,
            child: extendido
                ? Row(children: [
                    const SizedBox(width: 18),
                    icono,
                    const SizedBox(width: 14),
                    Text(destino.$3,
                        style: TextStyle(fontSize: 15, fontWeight: activo ? FontWeight.w700 : FontWeight.w500, color: activo ? Paleta.realce : Paleta.texto)),
                  ])
                : Tooltip(message: destino.$3, child: SizedBox(width: 64, child: icono)),
          ),
        ),
      ),
    );
  }
}

/// Ideas (propuestas para deslizar) o Chat (conversar con el estilista), en la barra del Asesor.
class _SelectorAsesor extends StatelessWidget {
  const _SelectorAsesor({required this.actual, required this.alCambiar});
  final int actual;
  final ValueChanged<int> alCambiar;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: SegmentedButton<int>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: 0, label: Text('Ideas'), icon: Icon(Icons.style_outlined, size: 18)),
          ButtonSegment(value: 1, label: Text('Chat'), icon: Icon(Icons.chat_bubble_outline_rounded, size: 18)),
        ],
        selected: {actual},
        onSelectionChanged: (s) => alCambiar(s.first),
      ),
    );
  }
}
