import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../modelos.dart';
import '../servicios/ia.dart';
import '../servicios/imagenes.dart';
import '../servicios/recorte.dart';
import '../servicios/repositorio.dart';
import '../widgets/comunes.dart';

/// Agregar prenda: foto → fondo eliminado en el dispositivo → ficha automática con IA → revisar y guardar.
class PantallaNuevaPrenda extends StatefulWidget {
  const PantallaNuevaPrenda({super.key});

  @override
  State<PantallaNuevaPrenda> createState() => _PantallaNuevaPrendaState();
}

class _PantallaNuevaPrendaState extends State<PantallaNuevaPrenda> {
  Uint8List? _original, _recorte, _jpegIA;
  final _prenda = Prenda(categoria: Categoria.superior, foto: '');
  String? _paso; // texto del proceso en curso
  String? _avisoIA;
  bool _guardando = false;

  Future<void> _elegir(ImageSource fuente) async {
    final x = await ImagePicker().pickImage(source: fuente, maxWidth: 2048, maxHeight: 2048, imageQuality: 92);
    if (x == null) return;
    final bytes = await x.readAsBytes();
    setState(() {
      _original = null;
      _recorte = null;
      _avisoIA = null;
      _paso = 'Preparando la foto…';
    });
    try {
      final jpeg = await Imagenes.jpeg(bytes);
      setState(() {
        _original = jpeg;
        _paso = 'Quitando el fondo y reconociendo la prenda…';
      });
      // Fondo e IA en paralelo: la IA recibe una versión pequeña de la foto original.
      _jpegIA = await Imagenes.jpeg(jpeg, lado: 768, calidad: 80);
      final resultados = await Future.wait<Object?>([
        quitarFondo(jpeg).then((png) async => png == null ? null : await Imagenes.pngRecorte(png)),
        _clasificar(_jpegIA!),
      ]);
      _recorte = resultados[0] as Uint8List?;
      _aplicarFicha(resultados[1]);
      await _medirColores();
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) avisar(context, 'No se pudo procesar la foto: $e', error: true);
    } finally {
      if (mounted) setState(() => _paso = null);
    }
  }

  /// Devuelve la ficha (Map) o el error, sin lanzar: la prenda se puede guardar aunque la IA falle.
  Future<Object?> _clasificar(Uint8List jpeg) =>
      ServicioIA.instancia.clasificar(jpeg).then<Object?>((f) => f, onError: (Object e) => e);

  void _aplicarFicha(Object? ficha) {
    if (ficha is Map<String, dynamic>) {
      _prenda.aplicarFicha(ficha);
      _avisoIA = null;
    } else {
      _avisoIA = ficha is ErrorIA ? ficha.mensaje : 'No se pudo reconocer la prenda; completa la ficha a mano.';
    }
  }

  /// Corrige los hex de la IA con los colores medidos en la prenda recortada (sin fondo).
  Future<void> _medirColores() async {
    if (_recorte == null || _avisoIA != null || _prenda.coloresHex.isEmpty) return;
    try {
      final medidos = await Imagenes.coloresDominantes(_recorte!);
      _prenda.coloresHex = Imagenes.ajustarColores(_prenda.coloresHex, medidos);
    } catch (_) {
      // Si falla la medición se conservan los colores de la IA.
    }
  }

  /// Vuelve a pedir la ficha a la IA con la misma foto (útil si Google estaba saturado).
  Future<void> _reintentarIA() async {
    if (_jpegIA == null) return;
    setState(() => _paso = 'Consultando de nuevo a la IA…');
    final ficha = await _clasificar(_jpegIA!);
    if (!mounted) return;
    _aplicarFicha(ficha);
    await _medirColores();
    if (!mounted) return;
    setState(() => _paso = null);
    if (_avisoIA == null) avisar(context, 'Ficha completada por la IA.');
  }

  Future<void> _guardar() async {
    if (_original == null) return;
    setState(() => _guardando = true);
    final repo = Repositorio.instancia;
    final subidas = <String>[];
    try {
      _prenda.foto = await repo.subirFoto(_original!, carpeta: 'prendas', extension: 'jpg');
      subidas.add(_prenda.foto);
      if (_recorte != null) {
        _prenda.fotoRecorte = await repo.subirFoto(_recorte!, carpeta: 'prendas', extension: 'png');
        subidas.add(_prenda.fotoRecorte!);
      }
      await repo.crearPrenda(_prenda);
      if (!mounted) return;
      avisar(context, '«${_prenda.titulo}» quedó en tu armario.');
      Navigator.of(context).pop();
    } catch (e) {
      for (final r in subidas) {
        repo.borrarFoto(r).ignore(); // no dejar fotos huérfanas si falló el registro
      }
      if (mounted) avisar(context, 'No se pudo guardar. Revisa tu conexión.', error: true);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final foto = _recorte ?? _original;
    return Scaffold(
      appBar: AppBar(title: const Text('Nueva prenda')),
      body: SafeArea(
        child: LayoutBuilder(builder: (context, c) {
          final ancho = c.maxWidth >= 760;
          final vista = AspectRatio(
            aspectRatio: 1,
            child: Card(
              child: foto == null
                  ? Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.add_a_photo_outlined, size: 48, color: t.colorScheme.primary),
                      const SizedBox(height: 12),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 24),
                        child: Text('Pon la prenda extendida sobre un fondo liso y con buena luz.', textAlign: TextAlign.center),
                      ),
                    ])
                  : Stack(fit: StackFit.expand, children: [
                      Padding(padding: const EdgeInsets.all(16), child: Image.memory(foto, fit: BoxFit.contain)),
                      if (_paso != null)
                        ColoredBox(
                          color: t.colorScheme.surface.withValues(alpha: .7),
                          child: Center(
                            child: Column(mainAxisSize: MainAxisSize.min, children: [
                              const CircularProgressIndicator(),
                              const SizedBox(height: 12),
                              Text(_paso!, textAlign: TextAlign.center),
                            ]),
                          ),
                        ),
                    ]),
            ),
          );
          final botones = Row(children: [
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: _paso == null ? () => _elegir(ImageSource.camera) : null,
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Cámara'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: _paso == null ? () => _elegir(ImageSource.gallery) : null,
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Galería'),
              ),
            ),
          ]);
          final formulario = _original == null || _paso != null
              ? const SizedBox.shrink()
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (_avisoIA != null)
                    Card(
                      color: t.colorScheme.tertiaryContainer,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 12, 8, 4),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Text(_avisoIA!, style: TextStyle(color: t.colorScheme.onTertiaryContainer)),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: _reintentarIA,
                              icon: const Icon(Icons.refresh),
                              label: const Text('Reintentar IA'),
                            ),
                          ),
                        ]),
                      ),
                    ),
                  if (_recorte == null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text('No se pudo quitar el fondo: se guardará la foto completa.', style: TextStyle(color: t.colorScheme.onSurfaceVariant)),
                    ),
                  FormularioPrenda(prenda: _prenda),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _guardando ? null : _guardar,
                    icon: _guardando ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.check),
                    label: const Text('Guardar en mi armario'),
                  ),
                ]);
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1000),
                child: ancho
                    ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(child: Column(children: [vista, const SizedBox(height: 12), botones])),
                        const SizedBox(width: 24),
                        Expanded(child: formulario),
                      ])
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [vista, const SizedBox(height: 12), botones, const SizedBox(height: 16), formulario]),
              ),
            ),
          );
        }),
      ),
    );
  }
}

/// Detalle de una prenda: editar ficha, favorita, eliminar y armar conjuntos a partir de ella.
class PantallaDetallePrenda extends StatefulWidget {
  const PantallaDetallePrenda({super.key, required this.prenda, required this.alArmarCon});
  final Prenda prenda;
  final void Function(String idPrenda) alArmarCon;

  @override
  State<PantallaDetallePrenda> createState() => _PantallaDetallePrendaState();
}

class _PantallaDetallePrendaState extends State<PantallaDetallePrenda> {
  bool _guardando = false;

  Future<void> _guardar() async {
    setState(() => _guardando = true);
    try {
      await Repositorio.instancia.actualizarPrenda(widget.prenda);
      if (mounted) {
        avisar(context, 'Cambios guardados.');
        Navigator.of(context).pop();
      }
    } catch (_) {
      if (mounted) avisar(context, 'No se pudo guardar. Revisa tu conexión.', error: true);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _eliminar() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Eliminar prenda?'),
        content: Text('«${widget.prenda.titulo}» se borrará del armario. Los conjuntos que la usan la perderán.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Eliminar')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Repositorio.instancia.eliminarPrenda(widget.prenda);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) avisar(context, 'No se pudo eliminar.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.prenda;
    return Scaffold(
      appBar: AppBar(
        title: Text(p.titulo),
        actions: [
          IconButton(
            tooltip: p.favorita ? 'Quitar de favoritas' : 'Marcar como favorita',
            icon: Icon(p.favorita ? Icons.favorite : Icons.favorite_border),
            onPressed: () => setState(() => p.favorita = !p.favorita),
          ),
          IconButton(tooltip: 'Eliminar', icon: const Icon(Icons.delete_outline), onPressed: _eliminar),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              AspectRatio(
                aspectRatio: 1.2,
                child: Card(child: Padding(padding: const EdgeInsets.all(16), child: Hero(tag: 'prenda-${p.id}', child: FotoPrivada(p.fotoVisible)))),
              ),
              const SizedBox(height: 8),
              Text('Usada ${p.vecesUsada} ${p.vecesUsada == 1 ? 'vez' : 'veces'}', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.alArmarCon(p.id!);
                },
                icon: const Icon(Icons.auto_awesome),
                label: const Text('Armar conjuntos con esta prenda'),
              ),
              const SizedBox(height: 16),
              FormularioPrenda(prenda: p),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _guardando ? null : _guardar,
                icon: const Icon(Icons.save_outlined),
                label: const Text('Guardar cambios'),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Ficha editable de una prenda (la IA la llena; el usuario puede corregirla).
class FormularioPrenda extends StatefulWidget {
  const FormularioPrenda({super.key, required this.prenda});
  final Prenda prenda;

  @override
  State<FormularioPrenda> createState() => _FormularioPrendaState();
}

/// En estas categorías el corte (ajustado/holgado) no aplica.
const _sinAjuste = {Categoria.calzado, Categoria.bolso, Categoria.accesorio, Categoria.joyeria};

class _FormularioPrendaState extends State<FormularioPrenda> {
  late final _nombre = TextEditingController(text: widget.prenda.nombre);

  @override
  void didUpdateWidget(covariant FormularioPrenda old) {
    super.didUpdateWidget(old);
    if (_nombre.text != (widget.prenda.nombre ?? '')) _nombre.text = widget.prenda.nombre ?? '';
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.prenda;
    final t = Theme.of(context);
    if (_nombre.text.isEmpty && (p.nombre ?? '').isNotEmpty) _nombre.text = p.nombre!;
    Widget titulo(String s) => Padding(padding: const EdgeInsets.only(top: 16, bottom: 8), child: Text(s, style: t.textTheme.titleSmall));

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
        controller: _nombre,
        decoration: const InputDecoration(labelText: 'Nombre'),
        onChanged: (v) => p.nombre = v.trim(),
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<Categoria>(
        initialValue: p.categoria,
        decoration: const InputDecoration(labelText: 'Categoría'),
        items: [for (final c in Categoria.values) DropdownMenuItem(value: c, child: Row(children: [Icon(c.icono, size: 20), const SizedBox(width: 8), Text(c.titulo)]))],
        onChanged: (c) => setState(() => p.categoria = c ?? p.categoria),
      ),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(
          child: DropdownButtonFormField<String>(
            initialValue: p.material,
            decoration: const InputDecoration(labelText: 'Tela / material'),
            items: [for (final m in materialesDisponibles.entries) DropdownMenuItem(value: m.key, child: Text(m.value))],
            onChanged: (m) => setState(() => p.material = m),
          ),
        ),
        if (!_sinAjuste.contains(p.categoria)) ...[
          const SizedBox(width: 12),
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: p.ajuste,
              decoration: const InputDecoration(labelText: 'Corte'),
              items: [for (final a in ajustesDisponibles.entries) DropdownMenuItem(value: a.key, child: Text(a.value))],
              onChanged: (a) => setState(() => p.ajuste = a),
            ),
          ),
        ],
      ]),
      if (p.colores.isNotEmpty) ...[
        titulo('Colores'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (var i = 0; i < p.colores.length; i++)
            Chip(
              avatar: CircleAvatar(backgroundColor: colorDeHex(i < p.coloresHex.length ? p.coloresHex[i] : null)),
              label: Text(p.colores[i]),
            ),
        ]),
      ],
      titulo('Estilo'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final e in estilosDisponibles)
          FilterChip(
            label: Text(e),
            selected: p.estilos.contains(e),
            onSelected: (s) => setState(() => p.estilos = s ? [...p.estilos, e] : (p.estilos.toList()..remove(e))),
          ),
      ]),
      titulo('Clima'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final c in climasDisponibles.entries)
          FilterChip(
            label: Text(c.value),
            selected: p.temporadas.contains(c.key),
            onSelected: (s) => setState(() => p.temporadas = s ? [...p.temporadas, c.key] : (p.temporadas.toList()..remove(c.key))),
          ),
      ]),
      titulo('Formalidad: ${const ['', 'Muy informal', 'Informal', 'Intermedia', 'Formal', 'Muy formal'][p.formalidad ?? 2]}'),
      Slider(
        value: (p.formalidad ?? 2).toDouble(),
        min: 1,
        max: 5,
        divisions: 4,
        label: '${p.formalidad ?? 2}',
        onChanged: (v) => setState(() => p.formalidad = v.round()),
      ),
    ]);
  }
}
