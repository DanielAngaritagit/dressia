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

  Uint8List? get vista => recorte ?? original;
  bool get pendiente => estado == _Estado.lista || estado == _Estado.revisar;
}

/// Agregar varias prendas a la vez: cada foto se procesa sola (fondo + ficha de la IA), se revisa
/// en una grilla y se guardan todas juntas.
class PantallaLote extends StatefulWidget {
  const PantallaLote({super.key, required this.fotos});
  final List<Uint8List> fotos;

  @override
  State<PantallaLote> createState() => _PantallaLoteState();
}

class _PantallaLoteState extends State<PantallaLote> {
  late final List<_Item> _items = widget.fotos.map(_Item.new).toList();
  bool _procesando = true, _guardando = false;
  String? _sinIA; // si se acabó la cuota del día, no se sigue consultando

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _procesarTodas());
  }

  /// De a una: la IA gratuita tiene límite por minuto, y así cada tarjeta se completa a la vista.
  Future<void> _procesarTodas() async {
    for (final it in List.of(_items)) {
      if (!mounted) return;
      if (!_items.contains(it)) continue; // la quitaron mientras esperaba
      setState(() => it.estado = _Estado.procesando);
      try {
        it.original = await Imagenes.jpeg(it.entrada);
        final paraIA = await fotoParaIA(it.original!);
        final resultados = await Future.wait<Object?>([
          recorteDe(it.original!),
          _sinIA != null ? Future.value(_sinIA) : _fichaConReintento(it.prenda, paraIA),
        ]);
        it.recorte = resultados[0] as Uint8List?;
        it.aviso = resultados[1] as String?;
        if (it.aviso == null) await medirColores(it.prenda, it.recorte);
        if (it.aviso != null && it.aviso!.contains('por hoy')) _sinIA = it.aviso; // cuota diaria agotada
        it.estado = it.aviso == null ? _Estado.lista : _Estado.revisar;
      } catch (e) {
        it
          ..estado = _Estado.error
          ..aviso = 'No se pudo leer esta foto.';
      }
      if (mounted) setState(() {});
    }
    if (mounted) setState(() => _procesando = false);
  }

  /// Si Google está saturado o al límite por minuto, espera un poco y lo intenta una vez más.
  Future<String?> _fichaConReintento(Prenda p, Uint8List jpegIA) async {
    final aviso = await completarFicha(p, [jpegIA]);
    if (aviso == null || !(aviso.contains('ocupada') || aviso.contains('saturada'))) return aviso;
    await Future<void>.delayed(const Duration(seconds: 20));
    return completarFicha(p, [jpegIA]);
  }

  Future<void> _revisar(_Item it) async {
    final datos = Armario.de(context);
    final listo = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => Armario(datos: datos, child: _PantallaRevisar(item: it))));
    if (!mounted) return;
    setState(() {
      if (listo == true && it.estado == _Estado.revisar) {
        it
          ..estado = _Estado.lista
          ..aviso = null;
      } else if (listo == false) {
        _items.remove(it);
      }
    });
  }

  Future<void> _guardarTodas() async {
    setState(() => _guardando = true);
    var fallos = 0;
    for (final it in _items.where((x) => x.estado == _Estado.lista).toList()) {
      if (!mounted) return;
      setState(() => it.estado = _Estado.guardando);
      try {
        await guardarPrendaNueva(it.prenda, original: it.original!, recorte: it.recorte);
        it.estado = _Estado.guardada;
      } catch (_) {
        fallos++;
        it
          ..estado = _Estado.lista
          ..aviso = 'No se pudo guardar. Revisa tu conexión.';
      }
      if (mounted) setState(() {});
    }
    if (!mounted) return;
    setState(() => _guardando = false);
    final guardadas = _items.where((x) => x.estado == _Estado.guardada).length;
    final quedan = _items.where((x) => x.pendiente).length;
    if (fallos == 0 && quedan == 0) {
      avisar(context, '$guardadas ${guardadas == 1 ? 'prenda quedó' : 'prendas quedaron'} en tu armario.');
      Navigator.of(context).pop();
    } else if (fallos > 0) {
      avisar(context, '$fallos no se pudieron guardar. Toca «Guardar» para reintentar.', error: true);
    } else {
      avisar(context, 'Guardadas $guardadas. Quedan $quedan por revisar.');
    }
  }

  Future<bool> _confirmarSalida() async {
    final sinGuardar = _items.where((x) => x.pendiente || x.estado == _Estado.espera || x.estado == _Estado.procesando).length;
    if (sinGuardar == 0) return true;
    final salir = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('¿Salir sin guardar?'),
        content: Text('Hay $sinGuardar ${sinGuardar == 1 ? 'prenda' : 'prendas'} sin guardar en tu armario.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Seguir aquí')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Salir')),
        ],
      ),
    );
    return salir == true;
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final hechas = _items.where((x) => x.estado != _Estado.espera && x.estado != _Estado.procesando).length;
    final listas = _items.where((x) => x.estado == _Estado.lista).length;
    final porRevisar = _items.where((x) => x.estado == _Estado.revisar).length;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (salio, _) async {
        if (salio || _guardando) return;
        if (await _confirmarSalida() && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(title: Text('Agregar ${_items.length} prendas')),
        body: CustomScrollView(slivers: [
          SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1000),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(
                      _procesando
                          ? 'Reconociendo prendas: $hechas de ${_items.length}…'
                          : porRevisar > 0
                              ? 'Listo. Toca las marcadas con «Revisar» para completar su ficha.'
                              : 'Listo. Toca una prenda si quieres corregir algo antes de guardar.',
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
                  ]),
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 110),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 200, childAspectRatio: .74, mainAxisSpacing: 10, crossAxisSpacing: 10),
              delegate: SliverChildBuilderDelegate(
                childCount: _items.length,
                (context, i) => _Tarjeta(
                  item: _items[i],
                  alTocar: _items[i].pendiente && !_guardando ? () => _revisar(_items[i]) : null,
                  alQuitar: _items[i].estado == _Estado.guardada || _items[i].estado == _Estado.guardando || _guardando
                      ? null
                      : () => setState(() => _items.removeAt(i)),
                ),
              ),
            ),
          ),
        ]),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: FilledButton.icon(
                  onPressed: _procesando || _guardando || listas == 0 ? null : _guardarTodas,
                  icon: _guardando
                      ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.check),
                  label: Text(_procesando
                      ? 'Procesando…'
                      : _guardando
                          ? 'Guardando…'
                          : listas == 0
                              ? (porRevisar > 0 ? 'Revisa las prendas marcadas' : 'Nada por guardar')
                              : 'Guardar $listas ${listas == 1 ? 'prenda' : 'prendas'}${porRevisar > 0 ? ' ($porRevisar por revisar)' : ''}'),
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
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: Stack(fit: StackFit.expand, children: [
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
                    child: Text(etiqueta, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: texto)),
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
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
            ]),
          ),
        ]),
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
        actions: [
          IconButton(tooltip: 'Quitar de la tanda', icon: const Icon(Icons.delete_outline), onPressed: () => Navigator.pop(context, false)),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (vista != null)
                SizedBox(
                  height: 260,
                  child: Card(child: Padding(padding: const EdgeInsets.all(12), child: Image.memory(vista, fit: BoxFit.contain))),
                ),
              if (item.aviso != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text('${item.aviso} Completa la ficha a mano.', style: TextStyle(color: t.colorScheme.tertiary)),
                ),
              if (item.recorte == null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text('${motivoFalloRecorte ?? 'No se pudo quitar el fondo.'} Se guardará la foto completa.',
                      style: TextStyle(color: t.colorScheme.onSurfaceVariant)),
                ),
              const SizedBox(height: 8),
              StatefulBuilder(
                builder: (context, refrescar) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  AvisoParecidas(prendas: parecidas(item.prenda, Armario.de(context).prendas), alAbrir: (p) => verFotoPrenda(context, p)),
                  const SizedBox(height: 8),
                  FormularioPrenda(prenda: item.prenda, alCambiar: () => refrescar(() {})),
                ]),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => Navigator.pop(context, true),
                icon: const Icon(Icons.check),
                label: const Text('Listo'),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
