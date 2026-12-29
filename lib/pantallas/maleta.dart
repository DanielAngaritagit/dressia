import 'dart:async';

import 'package:flutter/material.dart';

import '../estado.dart';
import '../modelos.dart';
import '../servicios/ia.dart';
import '../servicios/repositorio.dart';
import '../widgets/comunes.dart';
import 'historial.dart';

const _mesesCortos = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
const _diasCortos = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];

String _fecha(DateTime d) => '${d.day} ${_mesesCortos[d.month - 1]}';
String _rango(DateTime a, DateTime b) =>
    a.month == b.month && a.year == b.year ? '${a.day}–${b.day} ${_mesesCortos[b.month - 1]}' : '${_fecha(a)} – ${_fecha(b)}';
String _noches(int n) => n == 0 ? 'en el día' : '$n ${n == 1 ? 'noche' : 'noches'}';

const _planes = {
  'Turismo y caminar': Icons.directions_walk,
  'Playa o piscina': Icons.beach_access_outlined,
  'Trabajo o reuniones': Icons.work_outline,
  'Cena elegante': Icons.restaurant_outlined,
  'Fiesta o salir de noche': Icons.nightlife_outlined,
  'Montaña o deporte': Icons.terrain_outlined,
  'Boda o evento formal': Icons.celebration_outlined,
  'Descansar': Icons.weekend_outlined,
};

/// Lista de viajes.
Future<void> abrirMaletas(BuildContext context) {
  final datos = Armario.de(context);
  return Navigator.of(context).push(MaterialPageRoute(builder: (_) => Armario(datos: datos, child: const PantallaMaletas())));
}

class PantallaMaletas extends StatefulWidget {
  const PantallaMaletas({super.key});

  @override
  State<PantallaMaletas> createState() => _PantallaMaletasState();
}

class _PantallaMaletasState extends State<PantallaMaletas> {
  List<Maleta>? _maletas;
  bool _error = false;
  StreamSubscription<String>? _cambios;

  @override
  void initState() {
    super.initState();
    _leer();
    _cambios = Repositorio.instancia.cambios.where((t) => t == 'maletas').listen((_) => _leer());
  }

  @override
  void dispose() {
    _cambios?.cancel();
    super.dispose();
  }

  Future<void> _leer() async {
    try {
      final m = await Repositorio.instancia.leerMaletas();
      // Primero los próximos / en curso (el más cercano arriba), luego los terminados.
      final activos = m.where((x) => !x.termino).toList()..sort((a, b) => a.desde.compareTo(b.desde));
      final pasados = m.where((x) => x.termino).toList();
      if (mounted) {
        setState(() {
          _maletas = [...activos, ...pasados];
          _error = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  void _abrir(Maleta m) {
    final datos = Armario.de(context);
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => Armario(datos: datos, child: PantallaMaleta(maleta: m))))
        .then((_) => _leer());
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final lista = _maletas;
    Widget cuerpo;
    if (lista == null) {
      cuerpo = _error
          ? const Vacio(icono: Icons.cloud_off, titulo: 'No se pudieron cargar', texto: 'Revisa tu conexión e intenta de nuevo.')
          : const Center(child: CircularProgressIndicator());
    } else if (lista.isEmpty) {
      cuerpo = const Vacio(
        icono: Icons.luggage_outlined,
        titulo: '¿Te vas de viaje?',
        texto: 'Dime a dónde, cuándo y qué vas a hacer. Miro el clima del destino y armo tu maleta con TU ropa: '
            'pocas prendas que combinan entre sí y un look para cada día.',
      );
    } else {
      final hoy = soloFecha(DateTime.now());
      cuerpo = ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
        children: [
          for (final m in lista)
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: InkWell(
                    onTap: () => _abrir(m),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(children: [
                        CircleAvatar(
                          radius: 24,
                          backgroundColor: m.termino ? t.colorScheme.surfaceContainerHighest : t.colorScheme.primaryContainer,
                          child: Icon(Icons.luggage_outlined, color: m.termino ? t.colorScheme.onSurfaceVariant : t.colorScheme.onPrimaryContainer),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(m.destino, style: t.textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                            Text(
                              [
                                _rango(m.desde, m.hasta),
                                _noches(m.noches),
                                if (m.termino)
                                  'Terminado'
                                else if (!hoy.isBefore(m.desde))
                                  'En curso'
                                else
                                  'Faltan ${m.desde.difference(hoy).inDays} días',
                              ].join(' · '),
                              style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
                            ),
                            if (!m.termino && m.totalPorEmpacar > 0) ...[
                              const SizedBox(height: 8),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(value: m.empacadas / m.totalPorEmpacar, minHeight: 6),
                              ),
                              const SizedBox(height: 4),
                              Text('Empacado ${m.empacadas} de ${m.totalPorEmpacar}', style: t.textTheme.labelSmall),
                            ],
                          ]),
                        ),
                        const Icon(Icons.chevron_right),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Maleta inteligente')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          final datos = Armario.de(context);
          Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => Armario(datos: datos, child: const PantallaNuevaMaleta())))
              .then((_) => _leer());
        },
        icon: const Icon(Icons.add),
        label: const Text('Nuevo viaje'),
      ),
      body: cuerpo,
    );
  }
}

class PantallaNuevaMaleta extends StatefulWidget {
  const PantallaNuevaMaleta({super.key});

  @override
  State<PantallaNuevaMaleta> createState() => _PantallaNuevaMaletaState();
}

class _PantallaNuevaMaletaState extends State<PantallaNuevaMaleta> {
  final _destino = TextEditingController();
  final _notas = TextEditingController();
  DateTimeRange? _fechas;
  final _elegidos = <String>{};
  var _equipaje = 'cabina';
  bool _armando = false;

  @override
  void dispose() {
    _destino.dispose();
    _notas.dispose();
    super.dispose();
  }

  Future<void> _elegirFechas() async {
    final hoy = soloFecha(DateTime.now());
    final r = await showDateRangePicker(
      context: context,
      firstDate: hoy,
      lastDate: hoy.add(const Duration(days: 365)),
      initialDateRange: _fechas,
      helpText: '¿Cuándo es el viaje?',
      saveText: 'Listo',
    );
    if (r == null || !mounted) return;
    if (r.duration.inDays > 20) {
      avisar(context, 'El viaje puede durar como máximo 21 días.', error: true);
      return;
    }
    setState(() => _fechas = r);
  }

  Future<void> _armar() async {
    final f = _fechas;
    if (_destino.text.trim().isEmpty || f == null) return;
    setState(() => _armando = true);
    try {
      final m = await ServicioIA.instancia.maleta(
        destino: _destino.text.trim(),
        desde: f.start,
        hasta: f.end,
        planes: _elegidos.toList(),
        equipaje: _equipaje,
        notas: _notas.text,
      );
      Repositorio.instancia.maletaNueva();
      if (!mounted) return;
      final datos = Armario.de(context);
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => Armario(datos: datos, child: PantallaMaleta(maleta: m))));
    } on ErrorIA catch (e) {
      if (mounted) avisar(context, e.mensaje, error: true);
    } catch (e) {
      if (mounted) avisar(context, 'No se pudo armar la maleta. ${causaError(e)}', error: true);
    } finally {
      if (mounted) setState(() => _armando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final listo = _destino.text.trim().isNotEmpty && _fechas != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Nuevo viaje')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(
                controller: _destino,
                textCapitalization: TextCapitalization.words,
                maxLength: 80,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: '¿A dónde vas?',
                  hintText: 'Ej.: Cartagena, Bogotá, Madrid',
                  prefixIcon: Icon(Icons.place_outlined),
                ),
              ),
              const SizedBox(height: 4),
              OutlinedButton.icon(
                onPressed: _elegirFechas,
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52), alignment: Alignment.centerLeft),
                icon: const Icon(Icons.date_range_outlined),
                label: Text(_fechas == null
                    ? '¿Cuándo? Elige las fechas'
                    : '${_rango(_fechas!.start, _fechas!.end)} · ${_noches(_fechas!.duration.inDays)}'),
              ),
              const SizedBox(height: 20),
              Text('¿Qué vas a hacer?', style: t.textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final p in _planes.entries)
                  FilterChip(
                    avatar: Icon(p.value, size: 18),
                    label: Text(p.key),
                    selected: _elegidos.contains(p.key),
                    showCheckmark: false,
                    onSelected: (s) => setState(() => s ? _elegidos.add(p.key) : _elegidos.remove(p.key)),
                  ),
              ]),
              const SizedBox(height: 20),
              Text('¿Qué equipaje llevas?', style: t.textTheme.titleSmall),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'mochila', icon: Icon(Icons.backpack_outlined), label: Text('Mochila')),
                  ButtonSegment(value: 'cabina', icon: Icon(Icons.luggage_outlined), label: Text('Cabina')),
                  ButtonSegment(value: 'grande', icon: Icon(Icons.work_outline), label: Text('Grande')),
                ],
                selected: {_equipaje},
                onSelectionChanged: (s) => setState(() => _equipaje = s.first),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _notas,
                maxLength: 200,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Algo más (opcional)',
                  hintText: 'Ej.: hay una cena con código de vestimenta, no quiero llevar tacones',
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: listo && !_armando ? _armar : null,
                icon: _armando
                    ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.luggage_rounded),
                label: Text(_armando
                    ? 'Revisando el clima y tu armario…'
                    : listo
                        ? 'Armar mi maleta'
                        : 'Escribe el destino y elige las fechas'),
              ),
              const SizedBox(height: 8),
              Text(
                'Uso el pronóstico real de los próximos 16 días; para fechas más lejanas, el clima de esas mismas fechas el año pasado.',
                textAlign: TextAlign.center,
                style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Una maleta: clima, lista para empacar (con checks que se guardan) y un look por día.
class PantallaMaleta extends StatefulWidget {
  const PantallaMaleta({super.key, required this.maleta});
  final Maleta maleta;

  @override
  State<PantallaMaleta> createState() => _PantallaMaletaState();
}

class _PantallaMaletaState extends State<PantallaMaleta> {
  late final Maleta m = widget.maleta;

  Future<void> _marcar(String clave, bool si) async {
    setState(() => si ? m.marcadas.add(clave) : m.marcadas.remove(clave));
    try {
      await Repositorio.instancia.guardarMarcadas(m);
    } catch (e) {
      if (!mounted) return;
      setState(() => si ? m.marcadas.remove(clave) : m.marcadas.add(clave)); // que no parezca guardada
      avisar(context, 'No se pudo guardar. ${causaError(e)}', error: true);
    }
  }

  Future<void> _eliminar() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('¿Eliminar este viaje?'),
        content: const Text('Se borra la maleta y su lista. Tus prendas no se tocan.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Eliminar')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await Repositorio.instancia.eliminarMaleta(m);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) avisar(context, 'No se pudo eliminar.', error: true);
    }
  }

  IconData _icono(({DateTime fecha, int tmin, int tmax, String lluvia, bool estimado}) c) {
    final pct = int.tryParse(c.lluvia.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
    final llueve = c.lluvia.endsWith('mm') || (c.lluvia.endsWith('%') && pct >= 50);
    if (llueve) return Icons.umbrella_outlined;
    if ((c.tmin + c.tmax) / 2 >= 24) return Icons.wb_sunny_outlined;
    if ((c.tmin + c.tmax) / 2 < 12) return Icons.ac_unit;
    return Icons.cloud_outlined;
  }

  Widget _titulo(String texto, {String? detalle}) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Row(children: [
        Expanded(child: Text(texto, style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
        if (detalle != null) Text(detalle, style: t.textTheme.labelLarge?.copyWith(color: t.colorScheme.onSurfaceVariant)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final datos = Armario.de(context);
    final t = Theme.of(context);
    final hoy = soloFecha(DateTime.now());
    final prendas = m.llevar.map(datos.prendaPorId).whereType<Prenda>().toList()
      ..sort((a, b) => a.categoria.index.compareTo(b.categoria.index));

    final cabecera = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(m.lugar, style: t.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
      const SizedBox(height: 4),
      Text('${_rango(m.desde, m.hasta)} · ${_noches(m.noches)} · ${Maleta.equipajes[m.equipaje] ?? m.equipaje}',
          style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
      if (m.clima.isNotEmpty) ...[
        const SizedBox(height: 12),
        SizedBox(
          height: 104,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: m.clima.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final c = m.clima[i];
              return Container(
                width: 78,
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                decoration: BoxDecoration(
                  color: t.colorScheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text('${_diasCortos[c.fecha.weekday - 1]} ${c.fecha.day}', style: t.textTheme.labelMedium),
                  Icon(_icono(c), color: t.colorScheme.primary, semanticLabel: c.lluvia),
                  Text('${c.estimado ? '≈' : ''}${c.tmin}°–${c.tmax}°', style: t.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
                  Text(c.lluvia, style: t.textTheme.labelSmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                ]),
              );
            },
          ),
        ),
        if (m.clima.any((c) => c.estimado))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('≈ clima de esas fechas el año pasado (aún no hay pronóstico).',
                style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
          ),
      ],
      if (m.resumen.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(m.resumen, style: t.textTheme.bodyLarge),
      ],
    ]);

    final empacar = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _titulo('Para empacar', detalle: '${m.empacadas} de ${m.totalPorEmpacar}'),
      ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: LinearProgressIndicator(value: m.totalPorEmpacar == 0 ? 0 : m.empacadas / m.totalPorEmpacar, minHeight: 8),
      ),
      const SizedBox(height: 8),
      Card(
        margin: EdgeInsets.zero,
        child: Column(children: [
          for (final p in prendas)
            CheckboxListTile(
              value: m.marcadas.contains(p.id),
              onChanged: (v) => _marcar(p.id!, v ?? false),
              secondary: SizedBox.square(
                dimension: 48,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: t.colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(10)),
                  child: Padding(padding: const EdgeInsets.all(3), child: FotoPrivada(p.fotoMiniatura)),
                ),
              ),
              title: Text(p.titulo, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: switch (p.estado) {
                'cesto' => Text('En el cesto: lávala antes', style: TextStyle(color: t.colorScheme.tertiary)),
                'prestada' => Text('Prestada${(p.prestadaA ?? '').isEmpty ? '' : ' a ${p.prestadaA}'}: pídela de vuelta',
                    style: TextStyle(color: t.colorScheme.error)),
                _ => Text(p.categoria.titulo),
              },
            ),
          if (m.extras.isNotEmpty) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Align(alignment: Alignment.centerLeft, child: Text('No olvides', style: t.textTheme.titleSmall)),
            ),
            for (final e in m.extras)
              CheckboxListTile(
                value: m.marcadas.contains('extra:$e'),
                onChanged: (v) => _marcar('extra:$e', v ?? false),
                title: Text(e),
                dense: true,
              ),
          ],
        ]),
      ),
      if (m.faltan.isNotEmpty) ...[
        _titulo('Te faltaría'),
        for (final f in m.faltan)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.shopping_bag_outlined, color: t.colorScheme.tertiary),
            title: Text(f),
          ),
      ],
      if (m.consejos.isNotEmpty) ...[
        _titulo('Consejos'),
        for (final c in m.consejos)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.lightbulb_outline, color: t.colorScheme.primary),
            title: Text(c),
          ),
      ],
    ]);

    final looks = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _titulo('Un look por día'),
      for (final (i, d) in m.dias.indexed)
        Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: 96,
                height: 96,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: ColoredBox(
                    color: t.colorScheme.surfaceContainerHighest,
                    child: d.prendas.isEmpty
                        ? Icon(Icons.checkroom, color: t.colorScheme.outline)
                        : CollageConjunto(conjunto: Conjunto(nombre: d.plan, prendas: d.prendas)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Día ${i + 1} · ${_diasCortos[d.fecha.weekday - 1]} ${_fecha(d.fecha)}',
                      style: t.textTheme.labelLarge?.copyWith(color: t.colorScheme.primary)),
                  if (d.plan.isNotEmpty) Text(d.plan, style: t.textTheme.titleSmall),
                  const SizedBox(height: 2),
                  Text(
                    d.prendas.isEmpty
                        ? 'Combina libremente lo que llevas.'
                        : d.prendas.map(datos.prendaPorId).whereType<Prenda>().map((p) => p.titulo).join(' · '),
                    style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
                  ),
                  if (d.nota.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(d.nota, style: t.textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
                  ],
                  if (d.prendas.isNotEmpty && !d.fecha.isAfter(hoy))
                    TextButton.icon(
                      onPressed: () => registrarLook(context, prendas: d.prendas, nombre: '${m.destino} · día ${i + 1}', fecha: d.fecha),
                      icon: const Icon(Icons.today_outlined, size: 18),
                      label: const Text('Me lo puse'),
                    ),
                ]),
              ),
            ]),
          ),
        ),
    ]);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mi maleta'),
        actions: [IconButton(tooltip: 'Eliminar viaje', icon: const Icon(Icons.delete_outline), onPressed: _eliminar)],
      ),
      body: LayoutBuilder(builder: (context, c) {
        final ancho = c.maxWidth >= 900;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: ancho ? 1200 : 720),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                cabecera,
                if (ancho)
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: empacar),
                    const SizedBox(width: 24),
                    Expanded(child: looks),
                  ])
                else ...[
                  empacar,
                  looks,
                ],
              ]),
            ),
          ),
        );
      }),
    );
  }
}
