import 'package:flutter/material.dart';

import '../estado.dart';
import '../modelos.dart';
import '../servicios/repositorio.dart';
import '../widgets/comunes.dart';

const _meses = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
const _diasSemana = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];

String _fechaLarga(DateTime d) => '${d.day} de ${_meses[d.month - 1]}';

/// Pregunta cuándo y dónde/con quién te pusiste un look y lo anota en el historial.
/// Muestra cuándo lo usaste por última vez para no repetir con las mismas personas.
/// Devuelve true si se registró.
Future<bool> registrarLook(
  BuildContext context, {
  required List<String> prendas,
  String? conjuntoId,
  String? nombre,
  DateTime? fecha,
}) async {
  final datos = Armario.de(context);
  final ultimo = datos.ultimoUso(conjuntoId: conjuntoId, prendas: prendas);
  final con = TextEditingController();
  var cuando = soloFecha(fecha ?? DateTime.now());
  final hoy = soloFecha(DateTime.now());

  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, set) {
        final t = Theme.of(d);
        return AlertDialog(
          title: Text(nombre == null ? 'Anotar lo que me puse' : '¿Te pusiste «$nombre»?'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Card(
                margin: EdgeInsets.zero,
                color: t.colorScheme.secondaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    Icon(Icons.history, color: t.colorScheme.onSecondaryContainer),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        ultimo == null
                            ? 'Es la primera vez que lo anotas.'
                            : 'La última vez: ${haceCuanto(ultimo.fecha)} (${_fechaLarga(ultimo.fecha)})'
                                '${(ultimo.con ?? '').isEmpty ? '' : ', en «${ultimo.con}»'}.',
                        style: TextStyle(color: t.colorScheme.onSecondaryContainer),
                      ),
                    ),
                  ]),
                ),
              ),
              const SizedBox(height: 16),
              Wrap(spacing: 8, runSpacing: 8, children: [
                ChoiceChip(label: const Text('Hoy'), selected: cuando == hoy, onSelected: (_) => set(() => cuando = hoy)),
                ChoiceChip(
                  label: const Text('Ayer'),
                  selected: cuando == hoy.subtract(const Duration(days: 1)),
                  onSelected: (_) => set(() => cuando = hoy.subtract(const Duration(days: 1))),
                ),
                ActionChip(
                  avatar: const Icon(Icons.calendar_today_outlined, size: 18),
                  label: Text(cuando.isBefore(hoy.subtract(const Duration(days: 1))) ? _fechaLarga(cuando) : 'Otra fecha'),
                  onPressed: () async {
                    final f = await showDatePicker(
                      context: d,
                      initialDate: cuando,
                      firstDate: hoy.subtract(const Duration(days: 365)),
                      lastDate: hoy,
                    );
                    if (f != null) set(() => cuando = soloFecha(f));
                  },
                ),
              ]),
              const SizedBox(height: 12),
              TextField(
                controller: con,
                maxLength: 80,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: '¿Dónde o con quién? (opcional)',
                  hintText: 'p. ej. oficina, cumpleaños de Ana',
                  prefixIcon: Icon(Icons.people_outline),
                ),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Anotar')),
          ],
        );
      },
    ),
  );
  if (ok != true || !context.mounted) return false;
  try {
    await Repositorio.instancia.registrarUso(
      Uso(fecha: cuando, prendas: prendas, conjunto: conjuntoId, nombre: nombre, con: con.text),
      datos.prendas,
    );
    if (context.mounted) avisar(context, 'Anotado en tu historial (${_fechaLarga(cuando)}).');
    return true;
  } catch (_) {
    if (context.mounted) avisar(context, 'No se pudo anotar. Revisa tu conexión.', error: true);
    return false;
  }
}

/// Abre el historial con el estado del armario disponible.
Future<void> abrirHistorial(BuildContext context) {
  final datos = Armario.de(context);
  return Navigator.of(context).push(MaterialPageRoute(builder: (_) => Armario(datos: datos, child: const PantallaHistorial())));
}

/// Calendario de lo que te pusiste, con estadísticas para rotar el armario.
class PantallaHistorial extends StatefulWidget {
  const PantallaHistorial({super.key});

  @override
  State<PantallaHistorial> createState() => _PantallaHistorialState();
}

class _PantallaHistorialState extends State<PantallaHistorial> {
  late DateTime _mes = DateTime(DateTime.now().year, DateTime.now().month);
  late DateTime _dia = soloFecha(DateTime.now());

  bool get _esMesActual => _mes.year == DateTime.now().year && _mes.month == DateTime.now().month;

  Future<void> _registrar() async {
    final datos = Armario.de(context);
    final eleccion = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.style_outlined),
            title: const Text('Un conjunto guardado'),
            enabled: datos.conjuntos.isNotEmpty,
            onTap: () => Navigator.pop(c, 'conjunto'),
          ),
          ListTile(
            leading: const Icon(Icons.checkroom),
            title: const Text('Elegir prendas sueltas'),
            onTap: () => Navigator.pop(c, 'prendas'),
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (!mounted || eleccion == null) return;
    if (eleccion == 'conjunto') {
      final c = await showModalBottomSheet<Conjunto>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => Armario(datos: datos, child: const _SelectorConjunto()),
      );
      if (c != null && mounted) await registrarLook(context, prendas: c.prendas, conjuntoId: c.id, nombre: c.nombre, fecha: _dia);
    } else {
      final ids = await showModalBottomSheet<List<String>>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => Armario(datos: datos, child: const _SelectorPrendas()),
      );
      if (ids != null && ids.isNotEmpty && mounted) await registrarLook(context, prendas: ids, fecha: _dia);
    }
  }

  Future<void> _borrar(Uso u) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('¿Quitar del historial?'),
        content: const Text('También se descuenta ese uso de cada prenda.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Quitar')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await Repositorio.instancia.eliminarUso(u, Armario.de(context).prendas);
    } catch (_) {
      if (mounted) avisar(context, 'No se pudo quitar. Revisa tu conexión.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final datos = Armario.de(context);
    final t = Theme.of(context);

    // Looks agrupados por día
    final porDia = <DateTime, List<Uso>>{};
    for (final u in datos.usos) {
      porDia.putIfAbsent(soloFecha(u.fecha), () => []).add(u);
    }

    // Estadísticas del mes visible
    final delMes = datos.usos.where((u) => u.fecha.year == _mes.year && u.fecha.month == _mes.month).toList();
    final conteo = <String, int>{};
    for (final u in delMes) {
      for (final id in u.prendas) {
        conteo[id] = (conteo[id] ?? 0) + 1;
      }
    }
    final masUsadaId = conteo.entries.isEmpty ? null : (conteo.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first;
    final masUsada = masUsadaId == null ? null : datos.prendaPorId(masUsadaId.key);

    // Prendas olvidadas: sin usar en los últimos 60 días
    final limite = soloFecha(DateTime.now()).subtract(const Duration(days: 60));
    final usadasRecientes = {for (final u in datos.usos.where((u) => !u.fecha.isBefore(limite))) ...u.prendas};
    final olvidadas = datos.prendas.where((p) => !usadasRecientes.contains(p.id)).toList();

    final estadisticas = Wrap(spacing: 8, runSpacing: 8, children: [
      Chip(avatar: const Icon(Icons.event_available, size: 18), label: Text('${delMes.length} ${delMes.length == 1 ? 'look' : 'looks'} en ${_meses[_mes.month - 1]}')),
      if (masUsada != null)
        Chip(
          avatar: SizedBox.square(dimension: 22, child: FotoPrivada(masUsada.fotoMiniatura)),
          label: Text('Más usada: ${masUsada.titulo} (${masUsadaId!.value})'),
        ),
      if (olvidadas.isNotEmpty)
        ActionChip(
          avatar: const Icon(Icons.hourglass_empty, size: 18),
          label: Text('${olvidadas.length} sin usar en 60 días'),
          onPressed: () => showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            showDragHandle: true,
            builder: (_) => _ListaPrendas(
              titulo: 'Sin usar en los últimos 60 días',
              texto: 'Pídele al Asesor un conjunto con alguna de ellas, o piensa si de verdad la necesitas.',
              prendas: olvidadas,
            ),
          ),
        ),
    ]);

    final calendario = _Calendario(
      mes: _mes,
      seleccionado: _dia,
      porDia: porDia,
      datos: datos,
      alElegir: (d) => setState(() => _dia = d),
      alCambiarMes: (delta) => setState(() => _mes = DateTime(_mes.year, _mes.month + delta)),
      puedeAvanzar: !_esMesActual,
    );

    final looks = porDia[_dia] ?? const <Uso>[];
    final hoy = soloFecha(DateTime.now());
    final detalle = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(_dia == hoy ? 'Hoy, ${_fechaLarga(_dia)}' : _fechaLarga(_dia), style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      if (looks.isEmpty)
        Text('No anotaste nada este día.', style: TextStyle(color: t.colorScheme.onSurfaceVariant))
      else
        for (final u in looks)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 4, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(u.nombre ?? 'Look', style: t.textTheme.titleSmall),
                      if ((u.con ?? '').isNotEmpty)
                        Text(u.con!, style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                    ]),
                  ),
                  IconButton(tooltip: 'Quitar del historial', icon: const Icon(Icons.delete_outline), onPressed: () => _borrar(u)),
                ]),
                const SizedBox(height: 4),
                SizedBox(
                  height: 60,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    for (final p in u.prendas.map(datos.prendaPorId).whereType<Prenda>())
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Tooltip(
                          message: p.titulo,
                          child: Container(
                            width: 60,
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(color: t.colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(10)),
                            child: FotoPrivada(p.fotoMiniatura),
                          ),
                        ),
                      ),
                  ]),
                ),
              ]),
            ),
          ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: datos.prendas.isEmpty ? null : _registrar,
        icon: const Icon(Icons.add),
        label: Text(_dia == hoy ? 'Anotar lo que me puse hoy' : 'Anotar un look de este día'),
      ),
    ]);

    return Scaffold(
      appBar: AppBar(title: const Text('Lo que me puse')),
      body: LayoutBuilder(
        builder: (context, c) => SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                estadisticas,
                const SizedBox(height: 16),
                c.maxWidth >= 760
                    ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(flex: 6, child: calendario),
                        const SizedBox(width: 24),
                        Expanded(flex: 5, child: detalle),
                      ])
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [calendario, const SizedBox(height: 20), detalle]),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _Calendario extends StatelessWidget {
  const _Calendario({
    required this.mes,
    required this.seleccionado,
    required this.porDia,
    required this.datos,
    required this.alElegir,
    required this.alCambiarMes,
    required this.puedeAvanzar,
  });

  final DateTime mes, seleccionado;
  final Map<DateTime, List<Uso>> porDia;
  final DatosArmario datos;
  final ValueChanged<DateTime> alElegir;
  final ValueChanged<int> alCambiarMes;
  final bool puedeAvanzar;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final hoy = soloFecha(DateTime.now());
    final dias = DateTime(mes.year, mes.month + 1, 0).day;
    final vacios = DateTime(mes.year, mes.month, 1).weekday - 1; // la semana empieza el lunes

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          Row(children: [
            IconButton(tooltip: 'Mes anterior', icon: const Icon(Icons.chevron_left), onPressed: () => alCambiarMes(-1)),
            Expanded(
              child: Text('${_meses[mes.month - 1][0].toUpperCase()}${_meses[mes.month - 1].substring(1)} ${mes.year}',
                  textAlign: TextAlign.center, style: t.textTheme.titleMedium),
            ),
            IconButton(tooltip: 'Mes siguiente', icon: const Icon(Icons.chevron_right), onPressed: puedeAvanzar ? () => alCambiarMes(1) : null),
          ]),
          const SizedBox(height: 4),
          Row(children: [
            for (final d in _diasSemana)
              Expanded(child: Text(d, textAlign: TextAlign.center, style: t.textTheme.labelSmall?.copyWith(color: t.colorScheme.onSurfaceVariant))),
          ]),
          const SizedBox(height: 4),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: .78,
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
            children: [
              for (var i = 0; i < vacios; i++) const SizedBox.shrink(),
              for (var d = 1; d <= dias; d++)
                () {
                  final fecha = DateTime(mes.year, mes.month, d);
                  final looks = porDia[fecha] ?? const <Uso>[];
                  final futuro = fecha.isAfter(hoy);
                  final elegido = fecha == seleccionado;
                  // Miniatura: la parte de arriba del primer look del día (o su primera prenda)
                  Prenda? portada;
                  if (looks.isNotEmpty) {
                    final ps = looks.first.prendas.map(datos.prendaPorId).whereType<Prenda>().toList();
                    portada = ps.where((p) => p.categoria == Categoria.superior || p.categoria == Categoria.vestido).firstOrNull ??
                        ps.firstOrNull;
                  }
                  return Material(
                    color: elegido ? t.colorScheme.primaryContainer : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: futuro ? null : () => alElegir(fecha),
                      child: Semantics(
                        label: '$d${looks.isEmpty ? '' : ', ${looks.length} ${looks.length == 1 ? 'look' : 'looks'}'}',
                        button: !futuro,
                        selected: elegido,
                        child: Container(
                          decoration: fecha == hoy
                              ? BoxDecoration(border: Border.all(color: t.colorScheme.primary, width: 1.5), borderRadius: BorderRadius.circular(10))
                              : null,
                          padding: const EdgeInsets.all(3),
                          child: Column(children: [
                            Text(
                              '$d',
                              style: t.textTheme.labelMedium?.copyWith(
                                color: futuro ? t.colorScheme.outline : null,
                                fontWeight: looks.isNotEmpty ? FontWeight.w700 : null,
                              ),
                            ),
                            if (portada != null)
                              Expanded(
                                child: Stack(fit: StackFit.expand, children: [
                                  FotoPrivada(portada.fotoMiniatura),
                                  if (looks.length > 1)
                                    Positioned(
                                      right: 0,
                                      bottom: 0,
                                      child: CircleAvatar(
                                        radius: 8,
                                        backgroundColor: t.colorScheme.primary,
                                        child: Text('${looks.length}', style: TextStyle(fontSize: 10, color: t.colorScheme.onPrimary)),
                                      ),
                                    ),
                                ]),
                              ),
                          ]),
                        ),
                      ),
                    ),
                  );
                }(),
            ],
          ),
        ]),
      ),
    );
  }
}

class _SelectorConjunto extends StatelessWidget {
  const _SelectorConjunto();

  @override
  Widget build(BuildContext context) {
    final conjuntos = Armario.de(context).conjuntos;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .75,
      child: Column(children: [
        Text('¿Qué conjunto te pusiste?', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 220, childAspectRatio: .85, mainAxisSpacing: 10, crossAxisSpacing: 10),
            itemCount: conjuntos.length,
            itemBuilder: (context, i) => Card(
              child: InkWell(
                onTap: () => Navigator.pop(context, conjuntos[i]),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: CollageConjunto(conjunto: conjuntos[i])),
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(conjuntos[i].nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.labelLarge),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _SelectorPrendas extends StatefulWidget {
  const _SelectorPrendas();

  @override
  State<_SelectorPrendas> createState() => _SelectorPrendasState();
}

class _SelectorPrendasState extends State<_SelectorPrendas> {
  final _elegidas = <String>{};

  @override
  Widget build(BuildContext context) {
    final prendas = Armario.de(context).prendas;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .8,
      child: Column(children: [
        Text('¿Qué prendas te pusiste?', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 150, childAspectRatio: .78, mainAxisSpacing: 8, crossAxisSpacing: 8),
            itemCount: prendas.length,
            itemBuilder: (context, i) {
              final p = prendas[i];
              return TarjetaPrenda(
                key: ValueKey(p.id),
                prenda: p,
                seleccionada: _elegidas.contains(p.id),
                alTocar: () => setState(() => _elegidas.contains(p.id) ? _elegidas.remove(p.id) : _elegidas.add(p.id!)),
              );
            },
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _elegidas.isEmpty ? null : () => Navigator.pop(context, _elegidas.toList()),
                child: Text(_elegidas.isEmpty ? 'Elige al menos una prenda' : 'Listo (${_elegidas.length})'),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _ListaPrendas extends StatelessWidget {
  const _ListaPrendas({required this.titulo, required this.texto, required this.prendas});
  final String titulo, texto;
  final List<Prenda> prendas;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .7,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo, style: t.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(texto, style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
          ]),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 150, childAspectRatio: .78, mainAxisSpacing: 8, crossAxisSpacing: 8),
            itemCount: prendas.length,
            itemBuilder: (context, i) => TarjetaPrenda(key: ValueKey(prendas[i].id), prenda: prendas[i]),
          ),
        ),
      ]),
    );
  }
}
