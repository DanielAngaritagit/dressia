import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../estado.dart';
import '../modelos.dart';
import '../servicios/repositorio.dart';

/// Foto guardada en el bucket privado (URL firmada + caché local por ruta).
/// Siempre lleva una llave con su ruta: si la lista cambia de orden (p. ej. al agregar una prenda),
/// Flutter no reutiliza la foto de otra prenda.
class FotoPrivada extends StatefulWidget {
  FotoPrivada(this.ruta, {Key? key, this.ajuste = BoxFit.contain}) : super(key: key ?? ValueKey('foto:$ruta'));
  final String ruta;
  final BoxFit ajuste;

  @override
  State<FotoPrivada> createState() => _FotoPrivadaState();
}

class _FotoPrivadaState extends State<FotoPrivada> {
  late Future<String> _url = Repositorio.instancia.urlFoto(widget.ruta);

  @override
  void didUpdateWidget(covariant FotoPrivada anterior) {
    super.didUpdateWidget(anterior);
    if (anterior.ruta != widget.ruta) _url = Repositorio.instancia.urlFoto(widget.ruta);
  }

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return FutureBuilder<String>(
      future: _url,
      builder: (context, s) {
        if (s.connectionState != ConnectionState.done || !s.hasData) {
          return ColoredBox(color: esquema.surfaceContainerHighest.withValues(alpha: .4));
        }
        return CachedNetworkImage(
          key: ValueKey(widget.ruta),
          imageUrl: s.data!,
          cacheKey: widget.ruta, // la URL firmada cambia; la ruta no
          fit: widget.ajuste,
          fadeInDuration: const Duration(milliseconds: 150),
          errorWidget: (_, _, _) => Icon(Icons.broken_image_outlined, color: esquema.outline),
        );
      },
    );
  }
}

/// Tarjeta de una prenda en la cuadrícula del armario.
class TarjetaPrenda extends StatelessWidget {
  const TarjetaPrenda({super.key, required this.prenda, this.alTocar, this.seleccionada = false});
  final Prenda prenda;
  final VoidCallback? alTocar;
  final bool seleccionada;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: seleccionada ? esquema.primary : esquema.outlineVariant, width: seleccionada ? 3 : 1),
      ),
      child: InkWell(
        onTap: alTocar,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(children: [
                Positioned.fill(
                  child: Opacity(
                    opacity: prenda.disponible ? 1 : .45, // en el cesto o prestada: atenuada
                    child: Padding(padding: const EdgeInsets.all(10), child: Hero(tag: 'prenda-${prenda.id}', child: FotoPrivada(prenda.fotoMiniatura))),
                  ),
                ),
                if (!prenda.disponible)
                  Positioned(
                    left: 6,
                    bottom: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: esquema.secondaryContainer, borderRadius: BorderRadius.circular(20)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(
                          prenda.estado == 'cesto' ? Icons.local_laundry_service_outlined : Icons.handshake_outlined,
                          size: 14,
                          color: esquema.onSecondaryContainer,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          prenda.estado == 'cesto' ? 'Cesto' : 'Prestada',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: esquema.onSecondaryContainer),
                        ),
                      ]),
                    ),
                  ),
                if (prenda.favorita)
                  Positioned(top: 6, right: 6, child: Icon(Icons.favorite, size: 18, color: esquema.tertiary, semanticLabel: 'Favorita')),
                if (seleccionada)
                  Positioned(top: 6, left: 6, child: Icon(Icons.check_circle, color: esquema.primary, semanticLabel: 'Seleccionada')),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              child: Row(children: [
                for (final hex in prenda.coloresHex.take(3))
                  Container(
                    width: 12,
                    height: 12,
                    margin: const EdgeInsets.only(right: 4),
                    decoration: BoxDecoration(color: colorDeHex(hex), shape: BoxShape.circle, border: Border.all(color: esquema.outlineVariant)),
                  ),
                const SizedBox(width: 2),
                Expanded(child: Text(prenda.titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.labelLarge)),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

/// Collage de un conjunto: prendas ordenadas de arriba abajo en una cuadrícula.
class CollageConjunto extends StatelessWidget {
  const CollageConjunto({super.key, required this.conjunto});
  final Conjunto conjunto;

  @override
  Widget build(BuildContext context) {
    final prendas = Armario.de(context).prendasDe(conjunto);
    final esquema = Theme.of(context).colorScheme;
    if (prendas.isEmpty) {
      return Center(child: Text('Prendas eliminadas', style: TextStyle(color: esquema.outline)));
    }
    // 1–2 prendas: una columna; 3–4: 2×2; 5–6: 3 columnas (antes la quinta quedaba cortada)
    final columnas = prendas.length <= 2 ? 1 : (prendas.length <= 4 ? 2 : 3);
    return GridView.count(
      crossAxisCount: columnas,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(8),
      mainAxisSpacing: 6,
      crossAxisSpacing: 6,
      childAspectRatio: columnas == 1 ? 1.6 : (columnas == 3 ? .8 : 1),
      children: [
        for (final p in prendas.take(6))
          DecoratedBox(
            decoration: BoxDecoration(color: esquema.surfaceContainerHighest.withValues(alpha: .35), borderRadius: BorderRadius.circular(12)),
            child: Padding(padding: const EdgeInsets.all(6), child: Tooltip(message: p.titulo, child: FotoPrivada(p.fotoMiniatura))),
          ),
      ],
    );
  }
}

/// Mensaje para listas vacías.
class Vacio extends StatelessWidget {
  const Vacio({super.key, required this.icono, required this.titulo, required this.texto, this.accion});
  final IconData icono;
  final String titulo;
  final String texto;
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icono, size: 56, color: t.colorScheme.primary),
            const SizedBox(height: 16),
            Text(titulo, style: t.textTheme.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(texto, style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant), textAlign: TextAlign.center),
            if (accion != null) ...[const SizedBox(height: 20), accion!],
          ]),
        ),
      ),
    );
  }
}

void avisar(BuildContext context, String mensaje, {bool error = false}) {
  final esquema = Theme.of(context).colorScheme;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(mensaje),
      backgroundColor: error ? esquema.error : null,
    ));
}
