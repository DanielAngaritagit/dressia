import 'package:flutter/material.dart';

import '../estado.dart';
import '../modelos.dart';
import '../servicios/armonia.dart';
import '../servicios/repositorio.dart';
import '../widgets/comunes.dart';

/// Abre el editor de looks: vacío, a partir de una prenda ([ancla]) o para cambiar uno guardado ([editar]).
Future<void> abrirCrearLook(BuildContext context, {Conjunto? editar, String? ancla, String? ocasion}) {
  final datos = Armario.de(context);
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => Armario(
        datos: datos,
        child: PantallaCrearLook(editar: editar, ancla: ancla, ocasion: ocasion),
      ),
    ),
  );
}

/// Armar un look a mano: se tocan prendas por categoría y la app dice al momento si los colores combinan y qué falta.
class PantallaCrearLook extends StatefulWidget {
  const PantallaCrearLook({super.key, this.editar, this.ancla, this.ocasion});
  final Conjunto? editar;
  final String? ancla;
  final String? ocasion;

  @override
  State<PantallaCrearLook> createState() => _PantallaCrearLookState();
}

class _PantallaCrearLookState extends State<PantallaCrearLook> {
  late final List<String> _sel = [...?widget.editar?.prendas, if (widget.editar == null && widget.ancla != null) widget.ancla!];
  Categoria? _filtro;
  bool _guardando = false;

  /// Reglas de un look: una prenda por categoría (salvo accesorios y joyas) y vestido ↔ superior/inferior se excluyen.
  void _alternar(Prenda p, List<Prenda> todas) {
    setState(() {
      if (_sel.remove(p.id)) return;
      Categoria? de(String id) => todas.where((x) => x.id == id).firstOrNull?.categoria;
      final multiple = p.categoria == Categoria.joyeria || p.categoria == Categoria.accesorio;
      if (!multiple) _sel.removeWhere((id) => de(id) == p.categoria);
      if (p.categoria == Categoria.vestido) _sel.removeWhere((id) => de(id) == Categoria.superior || de(id) == Categoria.inferior);
      if (p.categoria == Categoria.superior || p.categoria == Categoria.inferior) _sel.removeWhere((id) => de(id) == Categoria.vestido);
      _sel.add(p.id!);
    });
  }

  Future<void> _guardar(List<Prenda> elegidas) async {
    final editar = widget.editar;
    final datos = await showModalBottomSheet<(String, String)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (_) => _HojaGuardar(nombre: editar?.nombre ?? '', ocasion: editar?.ocasion ?? widget.ocasion ?? ocasiones.first),
    );
    if (datos == null || !mounted) return;
    setState(() => _guardando = true);
    try {
      final ids = [for (final p in elegidas) p.id!];
      // Si cambiaron las prendas, la explicación de la IA y la imagen «verme con este look» ya no corresponden.
      final cambio = editar != null && (editar.prendas.length != ids.length || !editar.prendas.every(ids.contains));
      final c = Conjunto(
        id: editar?.id,
        nombre: datos.$1,
        ocasion: datos.$2,
        prendas: ids,
        explicacion: cambio ? null : editar?.explicacion,
        origen: editar?.origen ?? 'manual',
        pruebaFoto: cambio ? null : editar?.pruebaFoto,
      );
      final repo = Repositorio.instancia;
      await repo.guardarConjunto(c);
      if (cambio && editar.pruebaFoto != null) repo.borrarFoto(editar.pruebaFoto!).ignore();
      if (!mounted) return;
      avisar(context, editar == null ? '«${datos.$1}» está en tus looks.' : 'Look actualizado.');
      Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() => _guardando = false);
        avisar(context, 'No se pudo guardar. Revisa tu conexión.', error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final todas = Armario.de(context).prendas;
    final elegidas = [for (final id in _sel) ?todas.where((p) => p.id == id).firstOrNull];
    final evaluacion = evaluarLook(elegidas);
    final categorias = Categoria.values.where((c) => todas.any((p) => p.categoria == c)).toList();

    // Con algo elegido, primero las prendas que armonizan con todo lo elegido.
    double afinidad(Prenda p) {
      final c = ColorPrenda.de(p.coloresHex.firstOrNull);
      if (c == null || elegidas.isEmpty) return 0;
      var total = 0.0;
      for (final e in elegidas) {
        final o = ColorPrenda.de(e.coloresHex.firstOrNull);
        if (o != null) total += armonia(c, o)?.$2 ?? -1;
      }
      return total;
    }

    final visibles = todas.where((p) => _filtro == null || p.categoria == _filtro).toList()
      ..sort((a, b) {
        if (a.disponible != b.disponible) return a.disponible ? -1 : 1;
        return afinidad(b).compareTo(afinidad(a));
      });

    final filtros = SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(label: const Text('Todas'), selected: _filtro == null, onSelected: (_) => setState(() => _filtro = null)),
          ),
          for (final c in categorias)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                avatar: Icon(c.icono, size: 18),
                label: Text(c.titulo),
                selected: _filtro == c,
                onSelected: (_) => setState(() => _filtro = _filtro == c ? null : c),
              ),
            ),
        ],
      ),
    );

    final cuadricula = todas.isEmpty
        ? const Vacio(icono: Icons.checkroom_outlined, titulo: 'Tu armario está vacío', texto: 'Agrega prendas con el botón + para armar tus looks.')
        : GridView.builder(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 150,
              childAspectRatio: .78,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
            ),
            itemCount: visibles.length,
            itemBuilder: (_, i) {
              final p = visibles[i];
              return TarjetaPrenda(key: ValueKey(p.id), prenda: p, seleccionada: _sel.contains(p.id), alTocar: () => _alternar(p, todas));
            },
          );

    final botonGuardar = FilledButton.icon(
      onPressed: elegidas.isEmpty || _guardando ? null : () => _guardar(elegidas),
      icon: _guardando ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.check),
      label: Text(widget.editar == null ? 'Guardar look' : 'Guardar cambios'),
    );

    return Scaffold(
      appBar: AppBar(title: Text(widget.editar == null ? 'Crear look' : 'Editar look')),
      body: LayoutBuilder(
        builder: (context, c) {
          if (c.maxWidth >= 840) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Column(
                    children: [
                      filtros,
                      Expanded(child: cuadricula),
                    ],
                  ),
                ),
                const VerticalDivider(width: 1),
                SizedBox(
                  width: c.maxWidth >= 1180 ? 420 : 360,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Tu look · ${elegidas.length}', style: t.textTheme.titleMedium),
                        const SizedBox(height: 12),
                        _Lienzo(prendas: elegidas, alQuitar: (p) => _alternar(p, todas), grande: true),
                        const SizedBox(height: 16),
                        _Opinion(evaluacion: evaluacion, vacio: elegidas.isEmpty),
                        const SizedBox(height: 20),
                        botonGuardar,
                      ],
                    ),
                  ),
                ),
              ],
            );
          }
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Lienzo(prendas: elegidas, alQuitar: (p) => _alternar(p, todas)),
                        const SizedBox(height: 10),
                        _Opinion(evaluacion: evaluacion, vacio: elegidas.isEmpty),
                      ],
                    ),
                  ),
                ),
              ),
              filtros,
              Expanded(child: cuadricula),
              Material(
                color: t.colorScheme.surfaceContainer,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                    child: SizedBox(width: double.infinity, child: botonGuardar),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Prendas elegidas, en fila (celular) o en mosaico (pantallas anchas). Cada una se quita con la X.
class _Lienzo extends StatelessWidget {
  const _Lienzo({required this.prendas, required this.alQuitar, this.grande = false});
  final List<Prenda> prendas;
  final void Function(Prenda) alQuitar;
  final bool grande;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    if (prendas.isEmpty) {
      return Container(
        height: grande ? 160 : 84,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: t.colorScheme.outline),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Text(
          'Toca prendas de abajo para armar tu look',
          textAlign: TextAlign.center,
          style: TextStyle(color: t.colorScheme.onSurfaceVariant),
        ),
      );
    }
    final lado = grande ? 116.0 : 76.0;
    Widget pieza(Prenda p) => SizedBox.square(
      dimension: lado,
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(color: t.colorScheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(14)),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Tooltip(message: p.titulo, child: FotoPrivada(p.fotoMiniatura)),
              ),
            ),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: IconButton(
              tooltip: 'Quitar ${p.titulo}',
              visualDensity: VisualDensity.compact,
              style: IconButton.styleFrom(
                backgroundColor: t.colorScheme.surface.withValues(alpha: .85),
                minimumSize: const Size(28, 28),
                padding: EdgeInsets.zero,
              ),
              iconSize: 16,
              icon: const Icon(Icons.close),
              onPressed: () => alQuitar(p),
            ),
          ),
        ],
      ),
    );
    if (grande) return Wrap(spacing: 8, runSpacing: 8, children: [for (final p in prendas) pieza(p)]);
    return SizedBox(
      height: lado,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: prendas.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) => pieza(prendas[i]),
      ),
    );
  }
}

/// Opinión del look: si los colores armonizan y qué le falta.
class _Opinion extends StatelessWidget {
  const _Opinion({required this.evaluacion, required this.vacio});
  final EvaluacionLook evaluacion;
  final bool vacio;

  @override
  Widget build(BuildContext context) {
    if (vacio) return const SizedBox.shrink();
    final t = Theme.of(context);
    final color = evaluacion.bien ? t.colorScheme.secondary : t.colorScheme.tertiary;
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(evaluacion.bien ? Icons.check_circle_outline : Icons.info_outline, size: 18, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(evaluacion.texto, style: t.textTheme.bodySmall?.copyWith(color: color)),
              ),
            ],
          ),
          if (evaluacion.falta != null)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 26),
              child: Text(evaluacion.falta!, style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
            ),
        ],
      ),
    );
  }
}

/// Último paso: nombre y ocasión. Devuelve (nombre, ocasión).
class _HojaGuardar extends StatefulWidget {
  const _HojaGuardar({required this.nombre, required this.ocasion});
  final String nombre;
  final String ocasion;

  @override
  State<_HojaGuardar> createState() => _HojaGuardarState();
}

class _HojaGuardarState extends State<_HojaGuardar> {
  late final _nombre = TextEditingController(text: widget.nombre);
  late String _ocasion = widget.ocasion;

  void _listo() {
    final n = _nombre.text.trim();
    Navigator.pop(context, (n.isEmpty ? 'Look de ${_ocasion.toLowerCase()}' : n, _ocasion));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Guardar look', style: t.textTheme.titleLarge),
            const SizedBox(height: 16),
            TextField(
              controller: _nombre,
              autofocus: widget.nombre.isEmpty,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: 'Nombre', hintText: 'Look de ${_ocasion.toLowerCase()}'),
              onSubmitted: (_) => _listo(),
            ),
            const SizedBox(height: 16),
            Text('¿Para qué ocasión?', style: t.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final o in ocasiones) ChoiceChip(label: Text(o), selected: _ocasion == o, onSelected: (_) => setState(() => _ocasion = o))],
            ),
            const SizedBox(height: 20),
            FilledButton.icon(onPressed: _listo, icon: const Icon(Icons.check), label: const Text('Guardar')),
          ],
        ),
      ),
    );
  }
}
