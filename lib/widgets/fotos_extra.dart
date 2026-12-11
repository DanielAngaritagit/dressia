import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../modelos.dart';
import '../servicios/imagenes.dart';
import 'comunes.dart';

/// Pide una foto (cámara o galería) y la devuelve como JPEG listo para subir, o null si se canceló.
Future<Uint8List?> elegirFotoExtra(BuildContext context) async {
  ImageSource? fuente = ImageSource.gallery;
  if (!kIsWeb) {
    fuente = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Tomar foto'),
            onTap: () => Navigator.pop(c, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Elegir de la galería'),
            onTap: () => Navigator.pop(c, ImageSource.gallery),
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }
  if (fuente == null) return null;
  final x = await ImagePicker().pickImage(source: fuente, maxWidth: 2048, maxHeight: 2048, imageQuality: 92);
  if (x == null) return null;
  return Imagenes.jpeg(await x.readAsBytes(), lado: 1280);
}

/// Tira de fotos extra de una prenda (espalda, detalle del estampado…): ver en grande, agregar y quitar.
/// Cada foto es un `Uint8List` (aún sin subir) o un `String` (ruta en el bucket privado).
class TiraFotosExtra extends StatelessWidget {
  const TiraFotosExtra({super.key, required this.fotos, required this.alAgregar, required this.alQuitar, this.ocupado = false});

  final List<Object> fotos;
  final VoidCallback alAgregar;
  final void Function(int indice) alQuitar;
  final bool ocupado;

  Widget _imagen(Object f, BoxFit ajuste) =>
      f is Uint8List ? Image.memory(f, fit: ajuste) : FotoPrivada(f as String, ajuste: ajuste);

  void _ver(BuildContext context, int i) => showDialog<void>(
        context: context,
        builder: (c) => Dialog(
          clipBehavior: Clip.antiAlias,
          child: Stack(children: [
            InteractiveViewer(maxScale: 5, child: AspectRatio(aspectRatio: 1, child: _imagen(fotos[i], BoxFit.contain))),
            Positioned(
              top: 4,
              right: 4,
              child: IconButton.filledTonal(tooltip: 'Cerrar', icon: const Icon(Icons.close), onPressed: () => Navigator.pop(c)),
            ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    const lado = 84.0;
    final puedeAgregar = fotos.length < Prenda.maxFotosExtra;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Más fotos (${fotos.length}/${Prenda.maxFotosExtra})', style: t.textTheme.titleSmall),
      const SizedBox(height: 2),
      Text(
        'Espalda, detalle del estampado o del logo. Ayudan a la IA a distinguir prendas parecidas.',
        style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (var i = 0; i < fotos.length; i++)
          SizedBox.square(
            dimension: lado,
            child: Stack(fit: StackFit.expand, clipBehavior: Clip.none, children: [
              Material(
                color: t.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _ver(context, i),
                  child: Semantics(label: 'Foto extra ${i + 1}, toca para ampliar', child: _imagen(fotos[i], BoxFit.cover)),
                ),
              ),
              Positioned(
                top: -6,
                right: -6,
                child: IconButton(
                  tooltip: 'Quitar foto ${i + 1}',
                  visualDensity: VisualDensity.compact,
                  style: IconButton.styleFrom(backgroundColor: t.colorScheme.surface.withValues(alpha: .85)),
                  icon: const Icon(Icons.close, size: 16),
                  onPressed: ocupado ? null : () => alQuitar(i),
                ),
              ),
            ]),
          ),
        if (puedeAgregar)
          SizedBox.square(
            dimension: lado,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: ocupado ? null : alAgregar,
              child: ocupado
                  ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.add_a_photo_outlined),
                      SizedBox(height: 4),
                      Text('Agregar', style: TextStyle(fontSize: 12)),
                    ]),
            ),
          ),
      ]),
    ]);
  }
}
