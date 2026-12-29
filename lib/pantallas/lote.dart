import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../estado.dart';
import '../modelos.dart';
import '../servicios/alta_prenda.dart';
import '../servicios/armonia.dart';
import '../servicios/recorte.dart';
import '../servicios/imagenes.dart';
import '../widgets/comunes.dart';
import '../widgets/sugerencias_color.dart';
import 'prenda.dart';

/// Máximo de fotos por tanda: cuida la cuota diaria gratuita de la IA (una consulta por prenda).
const maxLote = 10;

enum _Estado { espera, procesando, lista, revisar, guardando, guardada, error }

class _Item {
  _Item(this.entrada);
  final Uint8List entrada;
  Uint8List? original, recorte;
  final prenda = Prenda(categoria: Categoria.superior, foto: '');
  var estado = _Estado.espera;
  String? aviso;
  bool falloGuardar = false;

  Uint8List? get vista => recorte ?? original;
  bool get pendiente => estado == _Estado.lista || estado == _Estado.revisar;

  /// Aún sin guardar (si sale de la pantalla, se pierde). Las que ya se están guardando terminan solas.
  bool get sinGuardar => estado != _Estado.guardada && estado != _Estado.error && estado != _Estado.guardando;
}

/// Agregar varias prendas a la vez: cada foto se procesa (fondo + ficha de la IA) y se GUARDA SOLA apenas
/// queda lista, para que nada se pierda si la app se cierra a mitad de camino. Las que la IA no pudo leer
/// quedan marcadas «Revisar» y se guardan al completarlas.
class PantallaLote extends StatefulWidget {
  const PantallaLote({super.key, required this.fotos});
  final List<Uint8List> fotos;

  @override
  State<PantallaLote> createState() => _PantallaLoteState();
}

class _PantallaLoteState extends State<PantallaLote> {
  late final List<_Item> _items = widget.fotos.map(_Item.new).toList();
  bool _procesando = true;
  Future<void> _colaGuardado = Future.value(); // se guardan de a una, en orden
  String? _sinIA; // si se acabó la cuota del día, no se sigue consultando
  bool _salio = false; // el usuario salió: lo que aún no estaba guardándose NO se guarda (así se le dijo)

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _procesarTodas());
  }

  /// Dos filas de trabajo en paralelo: quitar fondos (en el teléfono) y fichas de la IA (en internet).
  /// Así mientras la IA lee una prenda, el teléfono ya le está quitando el fondo a la siguiente.
  Future<void> _procesarTodas() async {
    var colaFondo = Future<void>.value(), colaIA = Future<void>.value();
    final trabajos = <Future<void>>[];
    for (final it in List.of(_items)) {
      final original = Completer<Uint8List?>();
      final fondo = colaFondo = colaFondo.then((_) async {
        if (_salio || !mounted || !_items.contains(it)) return original.complete(null);
        setState(() => it.estado = _Estado.procesando);
        try {
          it.original = await Imagenes.jpeg(it.entrada);
          original.complete(it.original);
          it.recorte = await recorteDe(it.original!);
          if (mounted) setState(() {}); // se ve sin fondo aunque la IA siga leyendo
        } catch (_) {
          if (!original.isCompleted) original.complete(null);
        }
      });
      final ficha = colaIA = colaIA.then((_) async {
        final o = await original.future;
        if (o == null || _salio || !mounted || !_items.contains(it)) return;
        try {
          it.aviso = _sinIA ?? await _fichaConReintento(it.prenda, await fotoParaIA(o));
          if (it.aviso != null && it.aviso!.contains('por hoy')) _sinIA = it.aviso; // cuota diaria agotada
        } catch (_) {
          it.aviso = 'No se pudo reconocer la prenda.';
        }
      });
      trabajos.add(Future.wait([fondo, ficha]).then((_) => _terminar(it)));
    }
    await Future.wait(trabajos);
    if (mounted) setState(() => _procesando = false);
  }

  Future<void> _terminar(_Item it) async {
    if (_salio || !_items.contains(it)) return;
    if (it.original == null) {
      it
        ..estado = _Estado.error
        ..aviso = 'No se pudo leer esta foto.';
    } else {
      if (it.aviso == null) await medirColores(it.prenda, it.recorte);
      it.estado = it.aviso == null ? _Estado.lista : _Estado.revisar;
      if (it.estado == _Estado.lista) _guardar(it);
    }
    if (mounted) setState(() {});
  }

  /// La pone en la fila de guardado (se marca «guardando» de inmediato para que no se edite a mitad).
  void _guardar(_Item it) {
    it.estado = _Estado.guardando;
    _colaGuardado = _colaGuardado.then((_) async {
      try {
        await guardarPrendaNueva(it.prenda, original: it.original!, recorte: it.recorte);
        it
          ..estado = _Estado.guardada
          ..falloGuardar = false
          ..aviso = null;
      } catch (e) {
        it
          ..estado = _Estado.lista
          ..falloGuardar = true
          ..aviso = 'No se pudo guardar. ${causaError(e)} Tócala para reintentar.';
      }
      if (mounted) setState(() {});
    });
  }

  Future<String?> _fichaConReintento(Prenda p, Uint8List jpegIA) => completarFicha(p, [jpegIA], reintentar: true);

  Future<void> _revisar(_Item it) async {
    final datos = Armario.de(context);
    final listo = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => Armario(
          datos: datos,
          child: _PantallaRevisar(item: it),
        ),
      ),
    );
    if (!mounted) return;
    setState(() {
      if (listo == true && it.pendiente) {
        it.aviso = null;
        _guardar(it);
      } else if (listo == false) {
        _items.remove(it);
      }
    });
  }

  Future<bool> _confirmarSalida() async {
    final sinGuardar = _items.where((x) => x.sinGuardar).length;
    if (sinGuardar == 0) return true;
    final guardadas = _items.where((x) => x.estado == _Estado.guardada).length;
    final guardando = _items.where((x) => x.estado == _Estado.guardando).length;
    final salir = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('¿Salir sin guardar?'),
        content: Text(
          '${guardadas > 0 ? 'Las $guardadas ya guardadas quedan en tu armario. ' : ''}'
          '${guardando > 0 ? '${guardando == 1 ? 'La que se está guardando termina' : 'Las $guardando que se están guardando terminan'} sola${guardando == 1 ? '' : 's'}. ' : ''}'
          'Si sales ahora, ${sinGuardar == 1 ? 'se pierde 1 prenda que aún no se guarda' : 'se pierden $sinGuardar prendas que aún no se guardan'}.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Seguir aquí')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Salir')),
        ],
      ),
    );
    if (salir == true) _salio = true;
    return salir == true;
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final hechas = _items.where((x) => x.estado != _Estado.espera && x.estado != _Estado.procesando).length;
    final guardadas = _items.where((x) => x.estado == _Estado.guardada).length;
    final enCurso = _items.where((x) => x.estado == _Estado.espera || x.estado == _Estado.procesando || x.estado == _Estado.guardando).length;
    final porRevisar = _items.where((x) => x.estado == _Estado.revisar).length;
    final noGuardadas = _items.where((x) => x.falloGuardar && x.estado == _Estado.lista).length;
    final ilegibles = _items.where((x) => x.estado == _Estado.error).length;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (salio, _) async {
        if (salio) return;
        if (await _confirmarSalida() && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(title: Text('Agregar ${_items.length} prendas')),
        body: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1000),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          _procesando
                              ? 'Procesando $hechas de ${_items.length}. Cada prenda se guarda sola apenas queda lista.'
                              : porRevisar > 0
                              ? 'Toca las marcadas con «Revisar» para completar su ficha y guardarlas.'
                              : [
                                  '$guardadas ${guardadas == 1 ? 'prenda quedó' : 'prendas quedaron'} en tu armario.',
                                  if (noGuardadas > 0) '$noGuardadas no se ${noGuardadas == 1 ? 'pudo' : 'pudieron'} guardar: tócala${noGuardadas == 1 ? '' : 's'} para reintentar.',
                                  if (ilegibles > 0) '$ilegibles ${ilegibles == 1 ? 'foto no se pudo' : 'fotos no se pudieron'} leer.',
                                  if (noGuardadas == 0 && ilegibles == 0) 'Puedes corregirlas desde ahí.',
                                ].join(' '),
                          style: t.textTheme.titleSmall,
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(value: _items.isEmpty ? 1 : hechas / _items.length, minHeight: 6),
                        ),
                        if (_sinIA != null) ...[
                          const SizedBox(height: 8),
                          Text('$_sinIA Las demás tendrás que completarlas a mano.', style: TextStyle(color: t.colorScheme.error)),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 110),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 200,
                  childAspectRatio: .74,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                ),
                delegate: SliverChildBuilderDelegate(
                  childCount: _items.length,
                  (context, i) => _Tarjeta(
                    item: _items[i],
                    alTocar: _items[i].pendiente ? () => _revisar(_items[i]) : null,
                    alQuitar: _items[i].estado == _Estado.guardada || _items[i].estado == _Estado.guardando ? null : () => setState(() => _items.removeAt(i)),
                  ),
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: FilledButton.icon(
                  onPressed: enCurso > 0
                      ? null
                      : () async {
                          if (await _confirmarSalida() && context.mounted) Navigator.of(context).pop();
                        },
                  icon: enCurso > 0 ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.check),
                  label: Text(
                    enCurso > 0
                        ? 'Guardadas $guardadas de ${_items.length}…'
                        : porRevisar > 0
                        ? 'Terminar ($porRevisar sin revisar)'
                        : 'Listo',
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tarjeta extends StatelessWidget {
  const _Tarjeta({required this.item, required this.alTocar, required this.alQuitar});
  final _Item item;
  final VoidCallback? alTocar, alQuitar;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final vista = item.vista;
    final ocupado = item.estado == _Estado.espera || item.estado == _Estado.procesando || item.estado == _Estado.guardando;
    final parecida = ocupado || item.estado == _Estado.guardada || item.aviso != null ? null : parecidas(item.prenda, Armario.de(context).prendas).firstOrNull;
    final (etiqueta, fondo, texto) = switch (item.estado) {
      _Estado.revisar => ('Revisar', t.colorScheme.tertiaryContainer, t.colorScheme.onTertiaryContainer),
      _Estado.guardada => ('Guardada', t.colorScheme.primary, t.colorScheme.onPrimary),
      _Estado.error => ('Error', t.colorScheme.errorContainer, t.colorScheme.onErrorContainer),
      _ => ('', t.colorScheme.surface, t.colorScheme.onSurface),
    };
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: item.estado == _Estado.revisar ? t.colorScheme.tertiary : t.colorScheme.outlineVariant,
          width: item.estado == _Estado.revisar ? 2 : 1,
        ),
      ),
      child: InkWell(
        onTap: alTocar,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: vista != null
                        ? Image.memory(vista, fit: BoxFit.contain, gaplessPlayback: true)
                        : Image.memory(item.entrada, fit: BoxFit.contain, cacheWidth: 300, opacity: const AlwaysStoppedAnimation(.45)),
                  ),
                  if (ocupado)
                    Center(
                      child: item.estado == _Estado.espera
                          ? Icon(Icons.schedule, color: t.colorScheme.outline, semanticLabel: 'En espera')
                          : const CircularProgressIndicator(),
                    ),
                  if (etiqueta.isNotEmpty)
                    Positioned(
                      left: 8,
                      top: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(20)),
                        child: Text(
                          etiqueta,
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: texto),
                        ),
                      ),
                    ),
                  if (alQuitar != null)
                    Positioned(
                      right: 2,
                      top: 2,
                      child: IconButton(
                        tooltip: 'Quitar de la tanda',
                        style: IconButton.styleFrom(backgroundColor: t.colorScheme.surface.withValues(alpha: .85)),
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: alQuitar,
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ocupado && item.estado != _Estado.guardando ? 'Reconociendo…' : item.prenda.titulo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.textTheme.titleSmall,
                  ),
                  Text(
                    item.aviso ?? (parecida != null ? '¿Ya la tienes? Se parece a «${parecida.titulo}»' : item.prenda.categoria.titulo),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: t.textTheme.bodySmall?.copyWith(
                      color: item.aviso != null ? t.colorScheme.error : (parecida != null ? t.colorScheme.tertiary : t.colorScheme.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Revisar/corregir la ficha de una prenda del lote. Devuelve true = lista, false = quitarla.
class _PantallaRevisar extends StatelessWidget {
  const _PantallaRevisar({required this.item});
  final _Item item;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final vista = item.vista;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Revisar prenda'),
        actions: [IconButton(tooltip: 'Quitar de la tanda', icon: const Icon(Icons.delete_outline), onPressed: () => Navigator.pop(context, false))],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (vista != null)
                  SizedBox(
                    height: 260,
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Image.memory(vista, fit: BoxFit.contain),
                      ),
                    ),
                  ),
                if (item.aviso != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text('${item.aviso} Completa la ficha a mano.', style: TextStyle(color: t.colorScheme.tertiary)),
                  ),
                if (item.recorte == null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      '${motivoFalloRecorte ?? 'No se pudo quitar el fondo.'} Se guardará la foto completa.',
                      style: TextStyle(color: t.colorScheme.onSurfaceVariant),
                    ),
                  ),
                const SizedBox(height: 8),
                StatefulBuilder(
                  builder: (context, refrescar) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AvisoParecidas(prendas: parecidas(item.prenda, Armario.de(context).prendas), alAbrir: (p) => verFotoPrenda(context, p)),
                      const SizedBox(height: 8),
                      FormularioPrenda(prenda: item.prenda, alCambiar: () => refrescar(() {})),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(onPressed: () => Navigator.pop(context, true), icon: const Icon(Icons.check), label: const Text('Listo')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
