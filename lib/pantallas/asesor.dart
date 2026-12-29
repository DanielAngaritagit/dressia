import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_card_swiper/flutter_card_swiper.dart';

import '../estado.dart';
import '../modelos.dart';
import '../servicios/ia.dart';
import '../servicios/repositorio.dart';
import '../widgets/comunes.dart';
import '../widgets/verme.dart';
import 'crear_look.dart';


/// Asesor de moda: la IA propone conjuntos con TU ropa y los recorres en un carrusel
/// (derecha = guardar, izquierda = descartar). También puedes armar uno a mano.
class PantallaAsesor extends StatefulWidget {
  const PantallaAsesor({super.key, this.ancla, required this.alLimpiarAncla, this.titulo});
  final String? ancla;
  final VoidCallback alLimpiarAncla;

  /// Lo que va en la barra superior (en el inicio: el selector Ideas/Chat).
  final Widget? titulo;

  @override
  State<PantallaAsesor> createState() => _PantallaAsesorState();
}

class _PantallaAsesorState extends State<PantallaAsesor> {
  String _ocasion = ocasiones.first;
  String? _clima; // null = automático: clima real de hoy si hay ciudad en el perfil
  String? _climaHoy; // texto del clima real que usó la IA
  String? _ancla;
  bool _pensando = false;
  List<Conjunto> _propuestas = [];
  int _guardados = 0;
  final _swiper = CardSwiperController();

  @override
  void initState() {
    super.initState();
    _ancla = widget.ancla;
  }

  @override
  void didUpdateWidget(covariant PantallaAsesor old) {
    super.didUpdateWidget(old);
    if (widget.ancla != old.ancla && widget.ancla != null) {
      setState(() {
        _ancla = widget.ancla;
        _propuestas = [];
      });
    }
  }

  @override
  void dispose() {
    _swiper.dispose();
    super.dispose();
  }

  Future<void> _sugerir() async {
    setState(() {
      _pensando = true;
      _propuestas = [];
      _guardados = 0;
    });
    try {
      final r = await ServicioIA.instancia.sugerirConjuntos(ancla: _ancla, ocasion: _ocasion, clima: _climaEfectivo);
      if (!mounted) return;
      setState(() {
        _propuestas = r.conjuntos;
        _climaHoy = r.clima;
      });
    } on ErrorIA catch (e) {
      if (mounted) avisar(context, e.mensaje, error: true);
    } catch (e) {
      if (mounted) avisar(context, 'No se pudieron armar conjuntos. ${causaError(e)}', error: true);
    } finally {
      if (mounted) setState(() => _pensando = false);
    }
  }

  String get _climaEfectivo => _clima ?? ((Armario.de(context).perfil?.ciudad?.isNotEmpty ?? false) ? 'auto' : 'templado');

  String get _climaTitulo =>
      _climaEfectivo == 'auto' ? (_climaHoy ?? 'Clima de hoy') : (climasDisponibles[_climaEfectivo] ?? _climaEfectivo);

  /// Aprendizaje: lo que guardas y lo que descartas se anota para que el asesor no repita lo que no te gustó.
  void _valorar(Conjunto c, {required bool gusta}) =>
      Repositorio.instancia.valorar(c.prendas, gusta: gusta, ocasion: _ocasion).catchError((_) {});

  Future<void> _guardar(Conjunto c) async {
    try {
      await Repositorio.instancia.guardarConjunto(c..ocasion = _ocasion);
      setState(() => _guardados++);
      if (mounted) avisar(context, '«${c.nombre}» guardado en tus conjuntos.');
    } catch (_) {
      if (mounted) avisar(context, 'No se pudo guardar el conjunto.', error: true);
    }
  }

  Future<void> _elegirAncla() async {
    final datos = Armario.de(context);
    final id = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => Armario(datos: datos, child: const _SelectorPrenda(titulo: 'Elige la prenda que quieres usar')),
    );
    if (id != null) setState(() => _ancla = id);
  }

  @override
  Widget build(BuildContext context) {
    final datos = Armario.de(context);
    final t = Theme.of(context);
    final ancla = _ancla == null ? null : datos.prendaPorId(_ancla!);
    final ciudad = datos.perfil?.ciudad;
    final tieneCiudad = ciudad != null && ciudad.isNotEmpty;

    final filtros = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Ocasión', style: t.textTheme.titleSmall),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final o in ocasiones) ChoiceChip(label: Text(o), selected: _ocasion == o, onSelected: (_) => setState(() => _ocasion = o)),
      ]),
      const SizedBox(height: 16),
      Text('Clima', style: t.textTheme.titleSmall),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (tieneCiudad)
          ChoiceChip(
            avatar: const Icon(Icons.wb_sunny_outlined, size: 18),
            label: Text('Hoy en $ciudad'),
            selected: _climaEfectivo == 'auto',
            onSelected: (_) => setState(() => _clima = 'auto'),
          ),
        for (final c in climasDisponibles.entries)
          ChoiceChip(label: Text(c.value), selected: _climaEfectivo == c.key, onSelected: (_) => setState(() => _clima = c.key)),
      ]),
      if (!tieneCiudad)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('Agrega tu ciudad en Perfil y usaré el clima real de hoy.',
              style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
        ),
      const SizedBox(height: 16),
      Text('Prenda que quiero usar (opcional)', style: t.textTheme.titleSmall),
      const SizedBox(height: 8),
      ancla == null
          ? OutlinedButton.icon(onPressed: _elegirAncla, icon: const Icon(Icons.add), label: const Text('Elegir prenda'))
          : InputChip(
              avatar: SizedBox.square(dimension: 28, child: FotoPrivada(ancla.fotoMiniatura)),
              label: Text(ancla.titulo),
              onPressed: _elegirAncla,
              onDeleted: () {
                setState(() => _ancla = null);
                widget.alLimpiarAncla();
              },
            ),
      const SizedBox(height: 20),
      SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: _pensando ? null : _sugerir,
          icon: _pensando ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.style_outlined),
          label: Text(_pensando ? 'Combinando tu ropa…' : 'Proponme looks'),
        ),
      ),
      if (datos.perfil?.analisis == null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text('Consejo: haz el análisis de estilo en tu Perfil para recomendaciones más personales.',
              style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
        ),
    ]);

    final carrusel = _propuestas.isEmpty
        ? (_pensando
            ? const Center(child: CircularProgressIndicator())
            : const Vacio(
                icono: Icons.style_outlined,
                titulo: 'Tu asesor de moda',
                texto: 'Elige la ocasión y el clima. Te propondré conjuntos con tu propia ropa: desliza a la derecha para guardar y a la izquierda para descartar.',
              ))
        : Column(children: [
            if (_climaHoy != null && _climaEfectivo == 'auto')
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Chip(avatar: const Icon(Icons.wb_sunny_outlined, size: 18), label: Text(_climaHoy!), visualDensity: VisualDensity.compact),
              ),
            Expanded(
              child: CardSwiper(
                controller: _swiper,
                cardsCount: _propuestas.length,
                numberOfCardsDisplayed: math.min(2, _propuestas.length),
                isLoop: false,
                allowedSwipeDirection: const AllowedSwipeDirection.symmetric(horizontal: true),
                onSwipe: (anterior, _, direccion) {
                  final c = _propuestas[anterior];
                  _valorar(c, gusta: direccion == CardSwiperDirection.right);
                  if (direccion == CardSwiperDirection.right) {
                    _guardar(c);
                  } else if (c.pruebaFoto != null) {
                    Repositorio.instancia.borrarFoto(c.pruebaFoto!).ignore(); // propuesta descartada: su imagen sobra
                  }
                  return true;
                },
                onEnd: () => setState(() => _propuestas = []),
                cardBuilder: (context, i, dx, _) => _TarjetaPropuesta(
                  conjunto: _propuestas[i],
                  inclinacion: dx,
                  alCambiarPieza: () => _cambiarPieza(_propuestas[i]),
                  alVerme: () => _verme(_propuestas[i]),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                IconButton.filledTonal(
                  tooltip: 'Descartar',
                  iconSize: 32,
                  onPressed: () => _swiper.swipe(CardSwiperDirection.left),
                  icon: const Icon(Icons.close),
                ),
                const SizedBox(width: 28),
                IconButton.filled(
                  tooltip: 'Guardar conjunto',
                  iconSize: 32,
                  onPressed: () => _swiper.swipe(CardSwiperDirection.right),
                  icon: const Icon(Icons.favorite),
                ),
              ]),
            ),
            if (_guardados > 0) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('Guardaste $_guardados en esta ronda')),
          ]);

    return Scaffold(
      appBar: AppBar(
        title: widget.titulo ?? const Text('Asesor'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: IconButton(
              tooltip: 'Armar un look a mano',
              icon: const Icon(Icons.pan_tool_alt_outlined),
              onPressed: () => abrirCrearLook(context, ancla: _ancla, ocasion: _ocasion),
            ),
          ),
        ],
      ),
      body: LayoutBuilder(builder: (context, c) {
              if (c.maxWidth >= 840) {
                return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 360, child: SingleChildScrollView(padding: const EdgeInsets.all(20), child: filtros)),
                  const VerticalDivider(width: 1),
                  Expanded(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: carrusel))),
                ]);
              }
              // Celular: filtros arriba; cuando hay propuestas, el carrusel ocupa la pantalla
              return _propuestas.isNotEmpty
                  ? Column(children: [
                      ListTile(
                        title: Text('$_ocasion · $_climaTitulo', maxLines: 1, overflow: TextOverflow.ellipsis),
                        trailing: TextButton(onPressed: () => setState(() => _propuestas = []), child: const Text('Cambiar')),
                      ),
                      Expanded(child: carrusel),
                    ])
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(children: [filtros, const SizedBox(height: 24), SizedBox(height: 260, child: carrusel)]),
                    );
            }),
    );
  }

  /// Fotos + instrucción para pedir la imagen a otra IA; si el usuario sube el resultado, queda en la propuesta.
  Future<void> _verme(Conjunto c) async {
    final ruta = await abrirVerme(context, c);
    if (ruta != null && mounted) setState(() => c.pruebaFoto = ruta);
  }

  /// Reemplaza una pieza del conjunto por otra de la misma categoría ("este, pero con los tenis blancos").
  Future<void> _cambiarPieza(Conjunto c) async {
    final datos = Armario.de(context);
    final piezas = datos.prendasDe(c);
    final quitar = await showModalBottomSheet<Prenda>(
      context: context,
      showDragHandle: true,
      builder: (_) => ListView(shrinkWrap: true, children: [
        const ListTile(title: Text('¿Qué pieza quieres cambiar?')),
        for (final p in piezas)
          ListTile(
            leading: SizedBox.square(dimension: 44, child: FotoPrivada(p.fotoMiniatura)),
            title: Text(p.titulo),
            subtitle: Text(p.categoria.titulo),
            onTap: () => Navigator.pop(context, p),
          ),
      ]),
    );
    if (quitar == null || !mounted) return;
    final nueva = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => Armario(
        datos: datos,
        child: _SelectorPrenda(titulo: 'Reemplazar «${quitar.titulo}»', categoria: quitar.categoria, excluir: c.prendas.toSet()),
      ),
    );
    if (nueva == null) return;
    if (c.pruebaFoto != null) Repositorio.instancia.borrarFoto(c.pruebaFoto!).ignore(); // ya no corresponde
    setState(() {
      c.prendas = [for (final id in c.prendas) id == quitar.id ? nueva : id];
      c.explicacion = 'Versión ajustada por ti.';
      c.pruebaFoto = null;
    });
  }
}

class _TarjetaPropuesta extends StatelessWidget {
  const _TarjetaPropuesta({required this.conjunto, required this.inclinacion, required this.alCambiarPieza, required this.alVerme});
  final Conjunto conjunto;
  final int inclinacion;
  final VoidCallback alCambiarPieza;
  final VoidCallback alVerme;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final guardar = inclinacion > 20, descartar = inclinacion < -20;
    return Card(
      elevation: 4,
      color: t.colorScheme.surfaceContainerLowest,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: Stack(children: [
            Positioned.fill(
              child: conjunto.pruebaFoto != null
                  ? FotoPrivada(conjunto.pruebaFoto!, ajuste: BoxFit.contain)
                  : CollageConjunto(conjunto: conjunto),
            ),
            if (guardar || descartar)
              Positioned(
                top: 16,
                left: guardar ? 16 : null,
                right: descartar ? 16 : null,
                child: Chip(
                  label: Text(guardar ? 'GUARDAR' : 'DESCARTAR'),
                  backgroundColor: guardar ? t.colorScheme.primaryContainer : t.colorScheme.errorContainer,
                ),
              ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(conjunto.nombre, style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
              if (conjunto.puntuacion != null)
                Chip(avatar: const Icon(Icons.star_rounded, size: 18), label: Text('${conjunto.puntuacion}/10'), visualDensity: VisualDensity.compact),
            ]),
            if (conjunto.armonia != null && armonias[conjunto.armonia] != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(children: [
                  Icon(Icons.palette_outlined, size: 16, color: t.colorScheme.primary),
                  const SizedBox(width: 4),
                  Text('Armonía ${armonias[conjunto.armonia]!.toLowerCase()}', style: t.textTheme.labelMedium?.copyWith(color: t.colorScheme.primary)),
                ]),
              ),
            if (conjunto.explicacion != null)
              Text(conjunto.explicacion!, maxLines: 4, overflow: TextOverflow.ellipsis, style: t.textTheme.bodyMedium),
            Wrap(alignment: WrapAlignment.end, spacing: 4, children: [
              TextButton.icon(onPressed: alCambiarPieza, icon: const Icon(Icons.swap_horiz), label: const Text('Cambiar pieza')),
              FilledButton.tonalIcon(
                onPressed: alVerme,
                icon: const Icon(Icons.person_outline),
                label: Text(conjunto.pruebaFoto == null ? 'Verme con esto' : 'Ver mi imagen'),
              ),
            ]),
          ]),
        ),
      ]),
    );
  }
}

/// Hoja para elegir una prenda (opcionalmente de una categoría).
class _SelectorPrenda extends StatelessWidget {
  const _SelectorPrenda({required this.titulo, this.categoria, this.excluir = const {}});
  final String titulo;
  final Categoria? categoria;
  final Set<String> excluir;

  @override
  Widget build(BuildContext context) {
    final prendas = Armario.de(context)
        .prendas
        .where((p) => p.disponible && (categoria == null || p.categoria == categoria) && !excluir.contains(p.id))
        .toList();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .75,
      child: Column(children: [
        Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text(titulo, style: Theme.of(context).textTheme.titleMedium)),
        const SizedBox(height: 8),
        Expanded(
          child: prendas.isEmpty
              ? const Vacio(icono: Icons.checkroom, titulo: 'Nada para elegir', texto: 'No tienes otras prendas de esta categoría.')
              : GridView.builder(
                  padding: const EdgeInsets.all(12),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 160, childAspectRatio: .78, mainAxisSpacing: 8, crossAxisSpacing: 8),
                  itemCount: prendas.length,
                  itemBuilder: (_, i) => TarjetaPrenda(key: ValueKey(prendas[i].id), prenda: prendas[i], alTocar: () => Navigator.pop(context, prendas[i].id)),
                ),
        ),
      ]),
    );
  }
}
