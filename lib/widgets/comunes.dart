import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
    final t = Theme.of(context);
    final esquema = t.colorScheme;
    final (detalle, colorDetalle) = switch (prenda.estado) {
      'cesto' => ('En el cesto', esquema.primary),
      'prestada' => ((prenda.prestadaA ?? '').isEmpty ? 'Prestada' : 'Prestada a ${prenda.prestadaA}', esquema.primary),
      _ => (prenda.subcategoria ?? prenda.categoria.titulo, esquema.onSurfaceVariant),
    };
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: seleccionada ? BorderSide(color: esquema.primary, width: 3) : BorderSide.none,
      ),
      child: InkWell(
        onTap: alTocar,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: Stack(children: [
              Positioned.fill(
                child: Opacity(
                  opacity: prenda.disponible ? 1 : .4, // en el cesto o prestada: atenuada
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
                    child: Hero(tag: 'prenda-${prenda.id}', child: FotoPrivada(prenda.fotoMiniatura)),
                  ),
                ),
              ),
              if (prenda.favorita)
                Positioned(top: 10, right: 10, child: Icon(Icons.favorite_rounded, size: 18, color: esquema.primary, semanticLabel: 'Favorita')),
              if (seleccionada)
                Positioned(top: 8, left: 8, child: Icon(Icons.check_circle_rounded, color: esquema.primary, semanticLabel: 'Seleccionada')),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(prenda.titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.textTheme.titleSmall),
              const SizedBox(height: 2),
              Row(children: [
                for (final hex in prenda.coloresHex.take(3))
                  Container(
                    width: 10,
                    height: 10,
                    margin: const EdgeInsets.only(right: 4),
                    decoration: BoxDecoration(color: colorDeHex(hex), shape: BoxShape.circle, border: Border.all(color: esquema.outline, width: .5)),
                  ),
                if (prenda.coloresHex.isNotEmpty) const SizedBox(width: 2),
                Expanded(
                  child: Text(detalle, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.textTheme.bodySmall?.copyWith(color: colorDetalle)),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Logotipo de texto: «DRESS» claro + «IA» durazno.
class MarcaDressia extends StatelessWidget {
  const MarcaDressia({super.key, this.tamano = 22, this.compacta = false});
  final double tamano;
  final bool compacta; // sólo la «D» en un sello, para menús angostos

  @override
  Widget build(BuildContext context) {
    final estilo = TextStyle(fontFamily: 'Bricolage', fontWeight: FontWeight.w800, fontSize: tamano, letterSpacing: .5, height: 1);
    final esquema = Theme.of(context).colorScheme;
    if (compacta) {
      return Semantics(
        label: 'DRESSIA',
        excludeSemantics: true,
        child: Container(
          width: tamano * 2.4,
          height: tamano * 2.4,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: esquema.surfaceContainerHigh, borderRadius: BorderRadius.circular(tamano * .8)),
          child: Text('D', style: estilo.copyWith(color: esquema.primary, fontSize: tamano * 1.3)),
        ),
      );
    }
    return Semantics(
      label: 'DRESSIA',
      excludeSemantics: true,
      child: Text.rich(TextSpan(children: [
        TextSpan(text: 'DRESS', style: estilo.copyWith(color: esquema.onSurface)),
        TextSpan(text: 'IA', style: estilo.copyWith(color: esquema.primary)),
      ])),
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
      return Center(child: Text('Prendas eliminadas', style: TextStyle(color: esquema.onSurfaceVariant)));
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
            decoration: BoxDecoration(color: esquema.surfaceContainerHigh, borderRadius: BorderRadius.circular(16)),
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
    return LayoutBuilder(builder: (context, c) {
      // En espacios bajos (p. ej. dentro de una tarjeta) se achica el ícono y el margen; si aun así no cabe, se desplaza.
      final bajo = c.maxHeight.isFinite && c.maxHeight < 380;
      return Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(bajo ? 16 : 32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: bajo ? 56 : 88,
                height: bajo ? 56 : 88,
                decoration: BoxDecoration(color: t.colorScheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(bajo ? 18 : 28)),
                child: Icon(icono, size: bajo ? 28 : 40, color: t.colorScheme.secondary),
              ),
              SizedBox(height: bajo ? 12 : 20),
              Text(titulo, style: bajo ? t.textTheme.titleLarge : t.textTheme.headlineSmall, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(texto, style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant), textAlign: TextAlign.center),
              if (accion != null) ...[const SizedBox(height: 20), accion!],
            ]),
          ),
        ),
      );
    });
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

/// Explica en palabras simples por qué falló algo (en vez de culpar siempre a la conexión) y lo deja en el log.
String causaError(Object e) {
  debugPrint('DRESSIA error: $e');
  if (e is StorageException) {
    final m = '${e.statusCode} ${e.message}'.toLowerCase();
    if (m.contains('413') || m.contains('quota') || m.contains('exceed') || m.contains('too large')) {
      return 'Se llenó el espacio de fotos o la foto pesa demasiado.';
    }
    return 'El servidor de fotos la rechazó (${e.message}).';
  }
  if (e is AuthException) return 'Tu sesión venció: cierra sesión y vuelve a entrar.';
  if (e is PostgrestException) {
    if (e.code == 'PGRST301' || e.code == '401') return 'Tu sesión venció: cierra sesión y vuelve a entrar.';
    return 'El servidor rechazó los datos (${e.message}).';
  }
  if (e is FormatException) return 'Ese formato de imagen no es compatible; prueba con JPG o PNG.';
  if (e is PlatformException) return 'Revisa el permiso de cámara o galería en los ajustes del teléfono.';
  if (e is TimeoutException) return 'Tardó demasiado. Revisa tu conexión e intenta de nuevo.';
  return 'Revisa tu conexión.';
}
