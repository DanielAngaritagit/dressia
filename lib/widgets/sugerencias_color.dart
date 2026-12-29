import 'package:flutter/material.dart';

import '../modelos.dart';
import '../servicios/armonia.dart';
import 'comunes.dart';

/// Miniatura pequeña de una prenda con su nombre y una línea extra (p. ej. el motivo de la combinación).
class MiniPrenda extends StatelessWidget {
  const MiniPrenda({super.key, required this.prenda, this.detalle, this.onTap});
  final Prenda prenda;
  final String? detalle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return SizedBox(
      width: 104,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: t.colorScheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(14)),
                  child: Padding(padding: const EdgeInsets.all(6), child: FotoPrivada(prenda.fotoMiniatura)),
                ),
              ),
              const SizedBox(height: 6),
              Text(prenda.titulo, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.textTheme.labelMedium),
              if (detalle != null)
                Text(
                  detalle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.textTheme.labelSmall?.copyWith(color: t.colorScheme.secondary),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Alto de la fila: la foto es fija y los textos crecen con el tamaño de letra del teléfono (accesibilidad).
Widget _fila(BuildContext context, List<Widget> hijos) => SizedBox(
  height: 110 + MediaQuery.textScalerOf(context).scale(48),
  child: ListView.separated(
    scrollDirection: Axis.horizontal,
    itemCount: hijos.length,
    separatorBuilder: (_, _) => const SizedBox(width: 6),
    itemBuilder: (_, i) => hijos[i],
  ),
);

/// «¿Ya tienes esta?»: aviso al agregar una prenda muy parecida a otras del armario. No impide guardarla.
class AvisoParecidas extends StatelessWidget {
  const AvisoParecidas({super.key, required this.prendas, this.alAbrir});
  final List<Prenda> prendas;
  final void Function(Prenda)? alAbrir;

  @override
  Widget build(BuildContext context) {
    if (prendas.isEmpty) return const SizedBox.shrink();
    final t = Theme.of(context);
    final una = prendas.length == 1;
    return Card(
      color: t.colorScheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.content_copy_rounded, size: 20, color: t.colorScheme.onTertiaryContainer),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('¿Ya tienes algo así?', style: t.textTheme.titleSmall?.copyWith(color: t.colorScheme.onTertiaryContainer)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              una
                  ? 'Se parece mucho a esta prenda de tu armario. Si es otra, guárdala igual.'
                  : 'Se parece mucho a estas ${prendas.length} prendas de tu armario. Si es otra, guárdala igual.',
              style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onTertiaryContainer),
            ),
            const SizedBox(height: 8),
            _fila(context, [for (final p in prendas) MiniPrenda(prenda: p, detalle: p.colores.firstOrNull, onTap: alAbrir == null ? null : () => alAbrir!(p))]),
          ],
        ),
      ),
    );
  }
}

/// «Combina con»: prendas del armario que armonizan por color, en una sola fila.
/// Se alternan categorías (un inferior, un calzado, un abrigo…) para que no salgan sólo pantalones.
class CombinaCon extends StatelessWidget {
  const CombinaCon({super.key, required this.base, required this.armario, this.alAbrir});
  final Prenda base;
  final List<Prenda> armario;
  final void Function(Prenda)? alAbrir;

  static const _maximo = 14;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final grupos = <Categoria, List<Combinacion>>{};
    for (final c in combinaciones(base, armario)) {
      grupos.putIfAbsent(c.prenda.categoria, () => []).add(c);
    }
    final colas = [for (final cat in Categoria.values) ?grupos[cat]];
    final lista = <Combinacion>[];
    for (var i = 0; lista.length < _maximo && colas.any((g) => i < g.length); i++) {
      for (final g in colas) {
        if (i < g.length && lista.length < _maximo) lista.add(g[i]);
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Combina con', style: t.textTheme.titleMedium),
        const SizedBox(height: 2),
        Text(
          base.coloresHex.isEmpty
              ? 'Agrega el color de esta prenda para ver con qué combina.'
              : lista.isEmpty
              ? 'Todavía no hay prendas disponibles que armonicen con este color.'
              : 'Por teoría del color: neutros, tonos vecinos y opuestos del círculo cromático.',
          style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
        ),
        if (lista.isNotEmpty) ...[
          const SizedBox(height: 10),
          _fila(context, [for (final c in lista) MiniPrenda(prenda: c.prenda, detalle: c.motivo, onTap: alAbrir == null ? null : () => alAbrir!(c.prenda))]),
        ],
      ],
    );
  }
}

/// Muestra la foto grande de una prenda del armario (para comparar con la que se está agregando).
Future<void> verFotoPrenda(BuildContext context, Prenda p) => showDialog<void>(
  context: context,
  builder: (context) => Dialog(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(aspectRatio: 1, child: FotoPrivada(p.fotoVisible)),
            const SizedBox(height: 12),
            Text(p.titulo, style: Theme.of(context).textTheme.titleMedium),
            if (p.colores.isNotEmpty) Text(p.colores.join(', '), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar')),
            ),
          ],
        ),
      ),
    ),
  ),
);
