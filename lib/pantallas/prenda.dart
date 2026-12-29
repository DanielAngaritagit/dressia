
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../estado.dart';
import '../modelos.dart';
import '../servicios/alta_prenda.dart';
import '../servicios/armonia.dart';
import '../servicios/ia.dart';
import '../servicios/imagenes.dart';
import '../servicios/recorte.dart';
import '../servicios/repositorio.dart';
import '../widgets/comunes.dart';
import '../widgets/fotos_extra.dart';
import '../widgets/selector_color.dart';
import '../widgets/sugerencias_color.dart';
import 'crear_look.dart';
import 'lote.dart';

const _claveEligiendo = 'eligiendo_prenda';

/// Se marca mientras la cámara/galería está abierta: si Android cierra la app por falta de memoria,
/// al volver se sabe que la foto perdida era una prenda (y no, p. ej., la foto de perfil).
Future<void> _marcarEligiendo(bool si) async {
  final p = await SharedPreferences.getInstance();
  si ? await p.setBool(_claveEligiendo, true) : await p.remove(_claveEligiendo);
}

/// Android: si la app se cerró con la cámara o la galería abierta, recupera la(s) foto(s) y sigue donde iba.
Future<void> recuperarFotoPerdida(BuildContext context, DatosArmario datos) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  final SharedPreferences p;
  try {
    p = await SharedPreferences.getInstance();
    if (p.getBool(_claveEligiendo) != true) return;
  } catch (_) {
    return; // sin preferencias no hay nada que recuperar
  }
  try {
    final r = await ImagePicker().retrieveLostData();
    if (r.exception != null) throw r.exception!;
    final archivos = r.files ?? const <XFile>[];
    if (r.isEmpty || archivos.isEmpty) {
      await p.remove(_claveEligiendo);
      return;
    }
    final bytes = await Future.wait(archivos.take(maxLote).map((x) => x.readAsBytes()));
    // La marca se borra sólo con las fotos ya leídas: si algo falla antes, se reintenta al volver a abrir.
    await p.remove(_claveEligiendo);
    if (!context.mounted) return;
    avisar(context, 'Android cerró la app mientras tomabas la foto. La recuperé: sigue donde ibas.');
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Armario(datos: datos, child: bytes.length == 1 ? PantallaNuevaPrenda(fotoInicial: bytes.first) : PantallaLote(fotos: bytes)),
    ));
  } catch (e) {
    await p.remove(_claveEligiendo).catchError((_) => false); // no insistir en cada arranque
    if (context.mounted) {
      avisar(context, 'Android cerró la app mientras tomabas la foto y no pude recuperarla. Tómala de nuevo. (${causaError(e)})', error: true);
    }
  }
}

/// Agregar prenda: foto → fondo eliminado en el dispositivo → ficha automática con IA → revisar y guardar.
class PantallaNuevaPrenda extends StatefulWidget {
  const PantallaNuevaPrenda({super.key, this.fotoInicial});

  /// Foto ya tomada (p. ej. desde «¿Me sirve esta prenda?»): se procesa al abrir.
  final Uint8List? fotoInicial;

  @override
  State<PantallaNuevaPrenda> createState() => _PantallaNuevaPrendaState();
}

class _PantallaNuevaPrendaState extends State<PantallaNuevaPrenda> {
  Uint8List? _original, _recorte, _jpegIA;
  final _extras = <Uint8List>[]; // fotos extra (aún sin subir)
  final _extrasIA = <Uint8List>[]; // las mismas, reducidas para la IA
  final _prenda = Prenda(categoria: Categoria.superior, foto: '');
  String? _paso; // texto del proceso en curso
  String? _avisoIA;
  bool _guardando = false, _procesandoExtra = false;

  @override
  void initState() {
    super.initState();
    final foto = widget.fotoInicial;
    if (foto != null) WidgetsBinding.instance.addPostFrameCallback((_) => _procesar(foto));
  }

  Future<void> _elegir(ImageSource fuente) async {
    Uint8List bytes;
    try {
      await _marcarEligiendo(true);
      final x = await ImagePicker().pickImage(source: fuente, maxWidth: 2048, maxHeight: 2048, imageQuality: 92);
      if (x == null) return;
      bytes = await x.readAsBytes();
    } catch (e) {
      if (mounted) avisar(context, 'No se pudo usar la ${fuente == ImageSource.camera ? 'cámara' : 'galería'}. ${causaError(e)}', error: true);
      return;
    } finally {
      await _marcarEligiendo(false);
    }
    await _procesar(bytes);
  }

  Future<void> _procesar(Uint8List bytes) async {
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
      _jpegIA = await fotoParaIA(jpeg);
      final resultados = await Future.wait<Object?>([recorteDe(jpeg), completarFicha(_prenda, [_jpegIA!, ..._extrasIA])]);
      _recorte = resultados[0] as Uint8List?;
      _avisoIA = resultados[1] as String?;
      if (_avisoIA == null) await medirColores(_prenda, _recorte);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) avisar(context, 'No se pudo procesar la foto: $e', error: true);
    } finally {
      if (mounted) setState(() => _paso = null);
    }
  }

  /// Vuelve a pedir la ficha a la IA con la misma foto (útil si Google estaba saturado).
  Future<void> _reintentarIA() async {
    if (_jpegIA == null) return;
    setState(() => _paso = 'Consultando de nuevo a la IA…');
    _avisoIA = await completarFicha(_prenda, [_jpegIA!, ..._extrasIA]);
    if (!mounted) return;
    if (_avisoIA == null) await medirColores(_prenda, _recorte);
    if (!mounted) return;
    setState(() => _paso = null);
    if (_avisoIA == null) avisar(context, 'Ficha completada por la IA.');
  }

  Future<void> _agregarExtra() async {
    final Uint8List? jpeg;
    try {
      jpeg = await elegirFotoExtra(context);
    } catch (e) {
      if (mounted) avisar(context, 'No se pudo usar esa foto. ${causaError(e)}', error: true);
      return;
    }
    if (jpeg == null || !mounted) return;
    setState(() => _procesandoExtra = true);
    try {
      // La IA ve la foto tal cual; la que se guarda y se muestra va sin fondo (si se puede).
      final paraIA = await fotoParaIA(jpeg);
      final guardar = await fotoExtraSinFondo(jpeg);
      if (!mounted) return;
      setState(() {
        _extras.add(guardar);
        _extrasIA.add(paraIA);
      });
    } catch (e) {
      if (mounted) avisar(context, 'No se pudo agregar la foto. ${causaError(e)}', error: true);
    } finally {
      if (mounted) setState(() => _procesandoExtra = false);
    }
  }

  void _quitarExtra(int i) => setState(() {
        _extras.removeAt(i);
        _extrasIA.removeAt(i);
      });

  Future<void> _guardar() async {
    if (_original == null) return;
    setState(() => _guardando = true);
    try {
      await guardarPrendaNueva(_prenda, original: _original!, recorte: _recorte, extras: _extras);
      if (!mounted) return;
      avisar(context, '«${_prenda.titulo}» quedó en tu armario.');
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) avisar(context, 'No se pudo guardar. ${causaError(e)}', error: true);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  /// Varias fotos de la galería → pantalla de lote.
  Future<void> _elegirVarias() async {
    final List<XFile> fotos;
    final List<Uint8List> bytes;
    try {
      await _marcarEligiendo(true);
      fotos = await ImagePicker().pickMultiImage(maxWidth: 2048, maxHeight: 2048, imageQuality: 92, limit: maxLote);
      bytes = await Future.wait(fotos.take(maxLote).map((x) => x.readAsBytes()));
    } catch (e) {
      if (mounted) avisar(context, 'No se pudo abrir la galería. ${causaError(e)}', error: true);
      return;
    } finally {
      await _marcarEligiendo(false);
    }
    if (bytes.isEmpty || !mounted) return;
    if (bytes.length == 1) {
      await _procesar(bytes.first);
      return;
    }
    if (fotos.length > maxLote) avisar(context, 'Tomé las primeras $maxLote fotos (máximo por tanda).');
    final datos = Armario.de(context);
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => Armario(datos: datos, child: PantallaLote(fotos: bytes))));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final foto = _recorte ?? _original;
    return PopScope(
      canPop: _original == null || _guardando,
      onPopInvokedWithResult: (salio, _) async {
        if (salio) return;
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('¿Salir sin guardar?'),
            content: const Text('Esta prenda todavía no está en tu armario.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Seguir editando')),
              FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Salir')),
            ],
          ),
        );
        if (ok == true && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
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
          final varias = _original == null && _paso == null
              ? Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: TextButton.icon(
                    onPressed: _elegirVarias,
                    icon: const Icon(Icons.collections_outlined),
                    label: const Text('Agregar varias a la vez (desde la galería)'),
                  ),
                )
              : const SizedBox.shrink();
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
                      child: Text('${motivoFalloRecorte ?? 'No se pudo quitar el fondo.'} Se guardará la foto completa.', style: TextStyle(color: t.colorScheme.onSurfaceVariant)),
                    ),
                  TiraFotosExtra(fotos: _extras, alAgregar: _agregarExtra, alQuitar: _quitarExtra, ocupado: _guardando || _procesandoExtra),
                  if (_extras.isNotEmpty)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _guardando ? null : _reintentarIA,
                        icon: const Icon(Icons.refresh_rounded),
                        label: Text('Actualizar ficha con las ${_extras.length + 1} fotos'),
                      ),
                    ),
                  AvisoParecidas(prendas: parecidas(_prenda, Armario.de(context).prendas), alAbrir: (p) => verFotoPrenda(context, p)),
                  const SizedBox(height: 16),
                  FormularioPrenda(prenda: _prenda, alCambiar: () => setState(() {})),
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
                        Expanded(child: Column(children: [vista, const SizedBox(height: 12), botones, varias])),
                        const SizedBox(width: 24),
                        Expanded(child: formulario),
                      ])
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [vista, const SizedBox(height: 12), botones, varias, const SizedBox(height: 16), formulario]),
              ),
            ),
          );
        }),
      ),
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
  bool _guardando = false, _subiendoExtra = false, _leyendo = false, _recortando = false;

  /// La prenda es la misma que muestra todo el armario: si se sale sin guardar (o el guardado falla),
  /// se devuelve la ficha a como estaba, para no mostrar en otras pantallas cambios que no existen.
  late Map<String, dynamic> _respaldo;
  bool _guardado = false;

  @override
  void initState() {
    super.initState();
    _respaldo = widget.prenda.aMapa();
  }

  @override
  void dispose() {
    if (!_guardado) {
      widget.prenda
        ..aplicarFicha(_respaldo)
        ..favorita = _respaldo['favorita'] as bool;
    }
    super.dispose();
  }

  /// Disponible / en el cesto / prestada: se guarda al momento.
  Future<void> _cambiarEstado(String estado) async {
    final p = widget.prenda;
    String? aQuien;
    if (estado == 'prestada') {
      final control = TextEditingController(text: p.prestadaA);
      aQuien = await showDialog<String>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('¿A quién se la prestaste?'),
          content: TextField(
            controller: control,
            autofocus: true,
            maxLength: 60,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(hintText: 'Opcional, p. ej. Andrés'),
            onSubmitted: (v) => Navigator.pop(d, v.trim()),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(d, control.text.trim()), child: const Text('Listo')),
          ],
        ),
      );
      if (aQuien == null) return; // canceló
    }
    final antes = (p.estado, p.prestadaA);
    setState(() {
      p.estado = estado;
      p.prestadaA = estado == 'prestada' && aQuien!.isNotEmpty ? aQuien : null;
    });
    try {
      await Repositorio.instancia.guardarEstado(p);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        p.estado = antes.$1;
        p.prestadaA = antes.$2;
      });
      avisar(context, 'No se pudo cambiar el estado. ${causaError(e)}', error: true);
    }
  }

  /// Para prendas guardadas con la foto completa (p. ej. si el celular no pudo quitar el fondo al subirla).
  Future<void> _quitarFondo() async {
    setState(() => _recortando = true);
    try {
      final ok = await recortarPrendaGuardada(widget.prenda);
      if (!mounted) return;
      avisar(
        context,
        ok ? 'Fondo quitado.' : 'No se pudo quitar el fondo de esta foto. Prueba con otra sobre un fondo liso y con buena luz.',
        error: !ok,
      );
    } catch (e) {
      if (mounted) avisar(context, 'No se pudo quitar el fondo. ${causaError(e)}', error: true);
    } finally {
      if (mounted) setState(() => _recortando = false);
    }
  }
  Future<void> _quitarFondoExtras() async {
    setState(() => _subiendoExtra = true);
    try {
      final n = await recortarFotosExtra(widget.prenda);
      if (!mounted) return;
      avisar(context, n > 0 ? 'Fondo quitado a $n ${n == 1 ? 'foto' : 'fotos'}.' : (motivoFalloRecorte ?? 'No se pudo quitar el fondo de esas fotos.'), error: n == 0);
    } catch (e) {
      if (mounted) avisar(context, 'No se pudo quitar el fondo. ${causaError(e)}', error: true);
    } finally {
      if (mounted) setState(() => _subiendoExtra = false);
    }
  }

  int _versionFicha = 0; // cambia al aplicar una ficha nueva de la IA para redibujar el formulario

  /// Las fotos extra se guardan al momento (no esperan a «Guardar cambios»).
  Future<void> _agregarExtra() async {
    final p = widget.prenda;
    final Uint8List? jpeg;
    try {
      jpeg = await elegirFotoExtra(context);
    } catch (e) {
      if (mounted) avisar(context, 'No se pudo usar esa foto. ${causaError(e)}', error: true);
      return;
    }
    if (jpeg == null || !mounted) return;
    setState(() => _subiendoExtra = true);
    final repo = Repositorio.instancia;
    String? ruta;
    try {
      final foto = await fotoExtraSinFondo(jpeg);
      ruta = await repo.subirFoto(foto, carpeta: 'prendas', extension: extensionDe(foto));
      p.fotosExtra = [...p.fotosExtra, ruta];
      await repo.guardarFotosExtra(p);
    } catch (e) {
      if (ruta != null) {
        p.fotosExtra = p.fotosExtra.where((r) => r != ruta).toList();
        repo.borrarFoto(ruta).ignore();
      }
      if (mounted) avisar(context, 'No se pudo subir la foto. ${causaError(e)}', error: true);
    } finally {
      if (mounted) setState(() => _subiendoExtra = false);
    }
  }

  Future<void> _quitarExtra(int i) async {
    final p = widget.prenda;
    final ruta = p.fotosExtra[i];
    final antes = p.fotosExtra;
    setState(() => p.fotosExtra = [...antes]..removeAt(i));
    try {
      await Repositorio.instancia.guardarFotosExtra(p);
      Repositorio.instancia.borrarFoto(ruta).ignore();
    } catch (_) {
      if (mounted) {
        setState(() => p.fotosExtra = antes);
        avisar(context, 'No se pudo quitar la foto.', error: true);
      }
    }
  }

  /// Vuelve a pedir la ficha a la IA viendo la foto principal y las extra. No guarda: el usuario revisa y guarda.
  Future<void> _releerFicha() async {
    final p = widget.prenda;
    setState(() => _leyendo = true);
    try {
      final repo = Repositorio.instancia;
      final fotos = await Future.wait([p.foto, ...p.fotosExtra].map(repo.bajarFoto));
      final paraIA = await Future.wait(fotos.map((f) => Imagenes.jpeg(f, lado: 768, calidad: 80)));
      final ficha = await ServicioIA.instancia.clasificar(paraIA);
      final favorita = p.favorita;
      p.aplicarFicha(ficha);
      p.favorita = favorita;
      if (p.fotoRecorte != null && p.coloresHex.isNotEmpty) {
        try {
          final medidos = await Imagenes.coloresDominantes(await repo.bajarFoto(p.fotoRecorte!));
          p.coloresHex = Imagenes.ajustarColores(p.coloresHex, medidos);
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() => _versionFicha++);
      avisar(context, 'Ficha actualizada. Revísala y toca «Guardar cambios».');
    } on ErrorIA catch (e) {
      if (mounted) avisar(context, e.mensaje, error: true);
    } catch (e) {
      if (mounted) avisar(context, 'No se pudo actualizar la ficha. ${causaError(e)}', error: true);
    } finally {
      if (mounted) setState(() => _leyendo = false);
    }
  }

  Future<void> _guardar() async {
    setState(() => _guardando = true);
    try {
      await Repositorio.instancia.actualizarPrenda(widget.prenda);
      _guardado = true;
      if (mounted) {
        avisar(context, 'Cambios guardados.');
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) avisar(context, 'No se pudo guardar. ${causaError(e)}', error: true);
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
    } catch (e) {
      if (mounted) avisar(context, 'No se pudo eliminar. ${causaError(e)}', error: true);
    }
  }

  void _abrirOtra(Prenda otra) {
    final datos = Armario.de(context);
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Armario(datos: datos, child: PantallaDetallePrenda(prenda: otra, alArmarCon: widget.alArmarCon)),
    ));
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
                child: Card(
                  child: Stack(fit: StackFit.expand, children: [
                    Padding(padding: const EdgeInsets.all(16), child: Hero(tag: 'prenda-${p.id}', child: FotoPrivada(p.fotoVisible))),
                    if (_recortando)
                      ColoredBox(
                        color: Theme.of(context).colorScheme.surface.withValues(alpha: .7),
                        child: const Center(
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            CircularProgressIndicator(),
                            SizedBox(height: 12),
                            Text('Quitando el fondo…'),
                          ]),
                        ),
                      ),
                  ]),
                ),
              ),
              if (p.fotoRecorte == null) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _recortando ? null : _quitarFondo,
                  icon: const Icon(Icons.auto_fix_high),
                  label: const Text('Quitar el fondo'),
                ),
              ],
              const SizedBox(height: 8),
              Text('Usada ${p.vecesUsada} ${p.vecesUsada == 1 ? 'vez' : 'veces'}', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                // En celulares angostos sin íconos: si no, «Disponible» se parte en dos líneas.
                segments: [
                  for (final (valor, icono, texto) in const [
                    ('disponible', Icons.check_circle_outline, 'Disponible'),
                    ('cesto', Icons.local_laundry_service_outlined, 'Cesto'),
                    ('prestada', Icons.handshake_outlined, 'Prestada'),
                  ])
                    ButtonSegment(value: valor, icon: MediaQuery.sizeOf(context).width < 480 ? null : Icon(icono), label: Text(texto)),
                ],
                selected: {p.estado},
                showSelectedIcon: false, // sin el check extra: cabe en celulares angostos
                onSelectionChanged: (s) => _cambiarEstado(s.first),
              ),
              if (p.estado == 'prestada')
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    (p.prestadaA ?? '').isEmpty ? 'Prestada' : 'Prestada a ${p.prestadaA}',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              if (!p.disponible)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'El asesor no la sugerirá hasta que esté disponible.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ),
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.alArmarCon(p.id!);
                },
                icon: const Icon(Icons.style_outlined),
                label: const Text('Que el asesor arme looks con esta'),
              ),
              const SizedBox(height: 4),
              TextButton.icon(
                onPressed: () => abrirCrearLook(context, ancla: p.id),
                icon: const Icon(Icons.pan_tool_alt_outlined),
                label: const Text('Armar un look yo mismo'),
              ),
              const SizedBox(height: 20),
              CombinaCon(base: p, armario: Armario.de(context).prendas, alAbrir: _abrirOtra),
              const SizedBox(height: 16),
              TiraFotosExtra(fotos: p.fotosExtra, alAgregar: _agregarExtra, alQuitar: _quitarExtra, ocupado: _subiendoExtra),
              if (p.fotosExtra.any((r) => r.endsWith('.jpg')))
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _subiendoExtra || _leyendo ? null : _quitarFondoExtras,
                    icon: const Icon(Icons.auto_fix_high),
                    label: const Text('Quitar el fondo a las fotos extra'),
                  ),
                ),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _leyendo || _subiendoExtra ? null : _releerFicha,
                  icon: _leyendo
                      ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.refresh_rounded),
                  label: Text(p.fotosExtra.isEmpty ? 'Volver a leer la ficha con IA' : 'Actualizar ficha con las ${p.fotosExtra.length + 1} fotos'),
                ),
              ),
              const SizedBox(height: 8),
              FormularioPrenda(key: ValueKey(_versionFicha), prenda: p, alCambiar: () => setState(() {})),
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
  const FormularioPrenda({super.key, required this.prenda, this.alCambiar});
  final Prenda prenda;

  /// Avisa cada cambio (p. ej. para recalcular «¿Ya tienes algo así?» con el color corregido).
  final VoidCallback? alCambiar;

  @override
  State<FormularioPrenda> createState() => _FormularioPrendaState();
}

/// En estas categorías el corte (ajustado/holgado) no aplica.
const _sinAjuste = {Categoria.calzado, Categoria.bolso, Categoria.accesorio, Categoria.joyeria};

class _FormularioPrendaState extends State<FormularioPrenda> {
  late final _nombre = TextEditingController(text: widget.prenda.nombre);

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    widget.alCambiar?.call();
  }

  @override
  void didUpdateWidget(covariant FormularioPrenda old) {
    super.didUpdateWidget(old);
    if (_nombre.text != (widget.prenda.nombre ?? '')) _nombre.text = widget.prenda.nombre ?? '';
  }

  /// Cambia el color [i] (o agrega uno si es null). Si el nombre de la prenda decía el color viejo, también lo corrige.
  Future<void> _cambiarColor(int? i) async {
    final p = widget.prenda;
    final hexes = [...p.coloresHex];
    while (hexes.length < p.colores.length) {
      hexes.add('');
    }
    final viejo = i == null ? null : p.colores[i];
    final r = await elegirColor(context, actual: viejo, sePuedeQuitar: i != null);
    if (r == null || !mounted) return;
    final colores = [...p.colores];
    if (r.quitar) {
      colores.removeAt(i!);
      hexes.removeAt(i);
    } else if (i == null) {
      colores.add(r.nombre);
      hexes.add(r.hex);
    } else {
      colores[i] = r.nombre;
      hexes[i] = r.hex;
      final nombre = p.nombre ?? '';
      final nuevo = _reemplazarColor(nombre, viejo!, r.nombre);
      if (nuevo != nombre) {
        p.nombre = nuevo;
        _nombre.text = nuevo;
      }
    }
    setState(() {
      p.colores = colores;
      p.coloresHex = hexes;
    });
  }

  /// «Camisa de lino blanca» + blanco → blanco hueso = «Camisa de lino blanco hueso».
  static String _reemplazarColor(String nombre, String viejo, String nuevo) {
    final raiz = viejo.toLowerCase().replaceAll(RegExp(r'[oa]s?$'), '');
    if (raiz.length < 3) return nombre;
    final patron = RegExp('(?<![\\wáéíóúñ])${RegExp.escape(raiz)}[oa]?s?(?![\\wáéíóúñ])', caseSensitive: false);
    return nombre.replaceFirst(patron, nuevo.toLowerCase());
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
            isExpanded: true, // nombres largos («Cuero sintético») se recortan en vez de desbordar en celulares angostos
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
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Corte'),
              items: [for (final a in ajustesDisponibles.entries) DropdownMenuItem(value: a.key, child: Text(a.value))],
              onChanged: (a) => setState(() => p.ajuste = a),
            ),
          ),
        ],
      ]),
      titulo('Colores'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (var i = 0; i < p.colores.length; i++)
          ActionChip(
            avatar: CircleAvatar(backgroundColor: colorDeHex(i < p.coloresHex.length ? p.coloresHex[i] : null)),
            label: Text(p.colores[i]),
            tooltip: 'Cambiar color',
            onPressed: () => _cambiarColor(i),
          ),
        if (p.colores.length < 3)
          ActionChip(
            avatar: const Icon(Icons.add, size: 18),
            label: const Text('Color'),
            onPressed: () => _cambiarColor(null),
          ),
      ]),
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text('Toca un color para corregirlo (p. ej. blanco → blanco hueso).',
            style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
      ),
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
