import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../estado.dart';
import '../modelos.dart';
import '../servicios/ia.dart';
import '../servicios/imagenes.dart';
import '../widgets/comunes.dart';
import '../widgets/fotos_extra.dart';
import 'prenda.dart';

/// Abre «¿Me sirve esta prenda?» con el estado del armario disponible.
Future<void> abrirMeSirve(BuildContext context) {
  final datos = Armario.de(context);
  return Navigator.of(context).push(MaterialPageRoute(builder: (_) => Armario(datos: datos, child: const PantallaMeSirve())));
}

/// De compras: foto de una prenda → ¿vale la pena con lo que ya tienes?
class PantallaMeSirve extends StatefulWidget {
  const PantallaMeSirve({super.key});

  @override
  State<PantallaMeSirve> createState() => _PantallaMeSirveState();
}

class _PantallaMeSirveState extends State<PantallaMeSirve> {
  Uint8List? _foto; // JPEG para mostrar y para agregar al armario si la compra
  final _precio = TextEditingController();
  bool _analizando = false;
  AnalisisCompra? _resultado;

  @override
  void dispose() {
    _precio.dispose();
    super.dispose();
  }

  Future<void> _elegir() async {
    final jpeg = await elegirFotoExtra(context);
    if (jpeg == null || !mounted) return;
    setState(() {
      _foto = jpeg;
      _resultado = null;
    });
  }

  Future<void> _analizar() async {
    if (_foto == null) return;
    setState(() => _analizando = true);
    try {
      final paraIA = await Imagenes.jpeg(_foto!, lado: 900, calidad: 82);
      final r = await ServicioIA.instancia.meSirve(paraIA, precio: _precio.text);
      if (mounted) setState(() => _resultado = r);
    } on ErrorIA catch (e) {
      if (mounted) avisar(context, e.mensaje, error: true);
    } catch (_) {
      if (mounted) avisar(context, 'No se pudo analizar. Revisa tu conexión.', error: true);
    } finally {
      if (mounted) setState(() => _analizando = false);
    }
  }

  void _laCompre() {
    final datos = Armario.de(context);
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => Armario(datos: datos, child: PantallaNuevaPrenda(fotoInicial: _foto)),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final r = _resultado;

    final foto = AspectRatio(
      aspectRatio: 1,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: _foto == null
            ? InkWell(
                onTap: _elegir,
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.add_a_photo_outlined, size: 48, color: t.colorScheme.primary),
                  const SizedBox(height: 12),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 24),
                    child: Text('Toma una foto de la prenda que estás pensando comprar.', textAlign: TextAlign.center),
                  ),
                ]),
              )
            : Stack(fit: StackFit.expand, children: [
                Image.memory(_foto!, fit: BoxFit.contain),
                if (_analizando)
                  ColoredBox(
                    color: t.colorScheme.surface.withValues(alpha: .75),
                    child: const Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 12),
                        Text('Comparando con tu armario…'),
                      ]),
                    ),
                  ),
              ]),
      ),
    );

    final controles = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('¿Me sirve esta prenda?', style: t.textTheme.titleLarge),
      const SizedBox(height: 4),
      Text(
        'La comparo con tu armario y tu colorimetría: con cuántas prendas tuyas combina, si ya tienes algo parecido y si te favorece.',
        style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _precio,
        keyboardType: TextInputType.text,
        decoration: const InputDecoration(labelText: 'Precio (opcional)', hintText: 'p. ej. 89.000', prefixIcon: Icon(Icons.sell_outlined)),
      ),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _analizando ? null : _elegir,
            icon: const Icon(Icons.photo_camera_outlined),
            label: Text(_foto == null ? 'Tomar foto' : 'Otra foto'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton.icon(
            onPressed: _foto == null || _analizando ? null : _analizar,
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text('Analizar'),
          ),
        ),
      ]),
    ]);

    return Scaffold(
      appBar: AppBar(title: const Text('De compras')),
      body: LayoutBuilder(
        builder: (context, c) => SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                c.maxWidth >= 760
                    ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(child: foto),
                        const SizedBox(width: 24),
                        Expanded(child: controles),
                      ])
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        ConstrainedBox(constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .4), child: foto),
                        const SizedBox(height: 16),
                        controles,
                      ]),
                if (r != null) ...[
                  const SizedBox(height: 24),
                  _Resultado(analisis: r, foto: _foto!, alComprar: _laCompre),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _Resultado extends StatelessWidget {
  const _Resultado({required this.analisis, required this.foto, required this.alComprar});
  final AnalisisCompra analisis;
  final Uint8List foto;
  final VoidCallback alComprar;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final datos = Armario.de(context);
    final a = analisis;
    List<Prenda> prendas(List<String> ids) => ids.map(datos.prendaPorId).whereType<Prenda>().toList();

    // Verde / ámbar / rojo según el veredicto (con icono y texto: no depende sólo del color).
    final (titulo, icono, fondo, texto) = switch (a.veredicto) {
      'comprala' => ('Cómprala', Icons.thumb_up_alt_outlined, const Color(0xFF1E3B2B), const Color(0xFFA8E6BE)),
      'no_la_necesitas' => ('No la necesitas', Icons.do_not_disturb_on_outlined, const Color(0xFF4A1F26), const Color(0xFFFFB4AB)),
      _ => ('Piénsalo', Icons.help_outline, const Color(0xFF4A3A12), const Color(0xFFFFD58A)),
    };

    Widget seccion(String titulo, Widget hijo) => Padding(
          padding: const EdgeInsets.only(top: 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(titulo, style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            hijo,
          ]),
        );

    Widget miniaturas(List<Prenda> lista, {Widget? primero}) => SizedBox(
          height: 72,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            ?primero,
            for (final p in lista)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Tooltip(
                  message: p.titulo,
                  child: Container(
                    width: 72,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(color: t.colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
                    child: FotoPrivada(p.fotoMiniatura),
                  ),
                ),
              ),
          ]),
        );

    final nueva = Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Container(
        width: 72,
        decoration: BoxDecoration(border: Border.all(color: t.colorScheme.primary, width: 2), borderRadius: BorderRadius.circular(12)),
        clipBehavior: Clip.antiAlias,
        child: Image.memory(foto, fit: BoxFit.cover, semanticLabel: 'La prenda nueva'),
      ),
    );

    final combina = prendas(a.combinaCon);
    final parecidas = prendas(a.parecidas);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Card(
        margin: EdgeInsets.zero,
        color: fondo,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Icon(icono, size: 36, color: texto),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('$titulo · ${a.puntaje}/10', style: t.textTheme.titleLarge?.copyWith(color: texto, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(a.nombre, style: t.textTheme.labelLarge?.copyWith(color: texto)),
                if (a.resumen.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(a.resumen, style: t.textTheme.bodyMedium?.copyWith(color: texto)),
                ],
              ]),
            ),
          ]),
        ),
      ),
      if (a.razones.isNotEmpty)
        seccion(
          'Por qué',
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final r in a.razones)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(padding: const EdgeInsets.only(top: 2), child: Icon(Icons.circle, size: 8, color: t.colorScheme.primary)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(r)),
                ]),
              ),
          ]),
        ),
      if (a.leFavorece.isNotEmpty) seccion('¿Te favorece?', Text(a.leFavorece)),
      seccion(
        combina.isEmpty ? 'No combina con lo que tienes' : 'Combina con ${combina.length} de tus prendas',
        combina.isEmpty
            ? Text('No encontré prendas tuyas con las que arme bien.', style: TextStyle(color: t.colorScheme.onSurfaceVariant))
            : miniaturas(combina),
      ),
      if (parecidas.isNotEmpty)
        seccion('Ya tienes algo parecido', miniaturas(parecidas)),
      if (a.conjuntos.isNotEmpty)
        seccion(
          'Conjuntos que podrías armar',
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final c in a.conjuntos)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(c.nombre, style: t.textTheme.titleSmall),
                    if (c.explicacion.isNotEmpty)
                      Text(c.explicacion, style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                    const SizedBox(height: 8),
                    miniaturas(prendas(c.prendas), primero: nueva),
                  ]),
                ),
              ),
          ]),
        ),
      const SizedBox(height: 20),
      FilledButton.tonalIcon(
        onPressed: alComprar,
        icon: const Icon(Icons.add_shopping_cart),
        label: const Text('La compré: agregarla a mi armario'),
      ),
      const SizedBox(height: 24),
    ]);
  }
}
