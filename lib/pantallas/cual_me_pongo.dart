import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../config.dart';
import '../estado.dart';
import '../modelos.dart';
import '../servicios/repositorio.dart';
import '../widgets/comunes.dart';
import 'historial.dart';

typedef _DatosVotos = ({List<Votacion> votaciones, List<Voto> votos});

String enlaceVotacion(String id) => '${Config.urlWeb}/votar.html?id=$id';

String _letra(int i) => String.fromCharCode(65 + i);

/// «cierra en 3 h», «cierra en 20 min», «cerrada»
String _estado(Votacion v) {
  if (v.elegida != null) return 'Cerrada';
  final min = v.cierra.difference(DateTime.now()).inMinutes;
  if (min <= 0) return 'Cerrada';
  if (min < 60) return 'Cierra en $min min';
  final h = (min / 60).round();
  return h < 48 ? 'Cierra en $h h' : 'Cierra en ${(h / 24).round()} días';
}

Future<void> _compartir(BuildContext context, Votacion v, String id, {Rect? origen}) async {
  final texto = '${v.pregunta} Ayúdame a elegir entre ${v.opciones.length} looks 👉 ${enlaceVotacion(id)}';
  try {
    final r = await SharePlus.instance.share(ShareParams(text: texto, subject: v.pregunta, sharePositionOrigin: origen));
    if (r.status == ShareResultStatus.unavailable) throw StateError('sin menú de compartir');
  } catch (_) {
    // Sin menú de compartir (p. ej. algunos navegadores de PC): se copia el enlace.
    await Clipboard.setData(ClipboardData(text: texto));
    if (context.mounted) avisar(context, 'Enlace copiado: pégalo en WhatsApp o donde quieras.');
  }
}

/// Lista de tus votaciones.
Future<void> abrirVotaciones(BuildContext context) {
  final datos = Armario.de(context);
  return Navigator.of(context).push(MaterialPageRoute(builder: (_) => Armario(datos: datos, child: const PantallaVotaciones())));
}

/// Crear una votación (opcionalmente con un conjunto ya elegido).
Future<void> nuevaVotacion(BuildContext context, {Conjunto? con}) {
  final datos = Armario.de(context);
  return Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => Armario(datos: datos, child: PantallaNuevaVotacion(inicial: con)),
  ));
}

class PantallaVotaciones extends StatelessWidget {
  const PantallaVotaciones({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('¿Cuál me pongo?')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => nuevaVotacion(context),
        icon: const Icon(Icons.add),
        label: const Text('Nueva votación'),
      ),
      body: _ConVotos(
        builder: (context, s) {
          if (s.hasError && !s.hasData) {
            return const Vacio(icono: Icons.cloud_off, titulo: 'No se pudieron cargar', texto: 'Revisa tu conexión e intenta de nuevo.');
          }
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          final d = s.data!;
          if (d.votaciones.isEmpty) {
            return const Vacio(
              icono: Icons.how_to_vote_outlined,
              titulo: '¿No sabes cuál ponerte?',
              texto: 'Elige de 2 a 4 conjuntos, comparte el enlace por WhatsApp y tus amigos votan desde el navegador, sin instalar nada.',
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
            children: [
              for (final v in d.votaciones)
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 820),
                    child: Builder(builder: (context) {
                      final conteo = v.conteo(d.votos);
                      final total = conteo.fold(0, (a, b) => a + b);
                      final max = conteo.isEmpty ? 0 : conteo.reduce((a, b) => a > b ? a : b);
                      final lider = max == 0 ? null : conteo.indexOf(max);
                      final abierta = !v.cerrada;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                          leading: CircleAvatar(
                            backgroundColor: abierta ? t.colorScheme.primaryContainer : t.colorScheme.surfaceContainerHighest,
                            child: Icon(abierta ? Icons.how_to_vote : Icons.check,
                                color: abierta ? t.colorScheme.onPrimaryContainer : t.colorScheme.onSurfaceVariant),
                          ),
                          title: Text(v.pregunta, maxLines: 2, overflow: TextOverflow.ellipsis),
                          subtitle: Text([
                            _estado(v),
                            '$total ${total == 1 ? 'voto' : 'votos'}',
                            if (v.elegida != null && v.elegida! < v.opciones.length)
                              'Te pusiste: ${v.opciones[v.elegida!].nombre}'
                            else if (lider != null)
                              '${abierta ? 'Va ganando' : 'Ganó'}: ${v.opciones[lider].nombre}',
                          ].join(' · ')),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () {
                            final datos = Armario.de(context);
                            Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => Armario(datos: datos, child: PantallaResultados(id: v.id!)),
                            ));
                          },
                        ),
                      );
                    }),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class PantallaNuevaVotacion extends StatefulWidget {
  const PantallaNuevaVotacion({super.key, this.inicial});
  final Conjunto? inicial;

  @override
  State<PantallaNuevaVotacion> createState() => _PantallaNuevaVotacionState();
}

class _PantallaNuevaVotacionState extends State<PantallaNuevaVotacion> {
  final _pregunta = TextEditingController(text: '¿Cuál me pongo?');
  final _elegidos = <String>[]; // ids de conjuntos, en el orden en que se tocaron (A, B, C, D)
  var _horas = 24;
  bool _creando = false;

  static const _duraciones = {2: '2 horas', 6: '6 horas', 24: '1 día', 72: '3 días'};

  @override
  void initState() {
    super.initState();
    if (widget.inicial?.id != null) _elegidos.add(widget.inicial!.id!);
  }

  @override
  void dispose() {
    _pregunta.dispose();
    super.dispose();
  }

  void _tocar(Conjunto c) {
    setState(() {
      if (_elegidos.remove(c.id)) return;
      if (_elegidos.length >= Votacion.maxOpciones) {
        avisar(context, 'Máximo ${Votacion.maxOpciones} looks: quita uno para elegir otro.');
        return;
      }
      _elegidos.add(c.id!);
    });
  }

  Future<void> _crear(Rect? origen) async {
    final datos = Armario.de(context);
    final conjuntos = [for (final id in _elegidos) datos.conjuntos.firstWhere((c) => c.id == id)];
    final pregunta = _pregunta.text.trim().isEmpty ? '¿Cuál me pongo?' : _pregunta.text.trim();
    final v = Votacion(
      pregunta: pregunta.length > 120 ? pregunta.substring(0, 120) : pregunta,
      opciones: [for (final c in conjuntos) (nombre: c.nombre, prendas: c.prendas, conjunto: c.id)],
      cierra: DateTime.now().add(Duration(hours: _horas)),
    );
    setState(() => _creando = true);
    try {
      final id = await Repositorio.instancia.crearVotacion(v);
      if (!mounted) return;
      await _compartir(context, v, id, origen: origen);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => Armario(datos: datos, child: PantallaResultados(id: id)),
      ));
    } catch (_) {
      if (mounted) avisar(context, 'No se pudo crear la votación. Revisa tu conexión.', error: true);
    } finally {
      if (mounted) setState(() => _creando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final datos = Armario.de(context);
    final t = Theme.of(context);
    final conjuntos = datos.conjuntos.where((c) => c.id != null && datos.prendasDe(c).isNotEmpty).toList();
    final listo = _elegidos.length >= Votacion.minOpciones;

    if (conjuntos.length < Votacion.minOpciones) {
      return Scaffold(
        appBar: AppBar(title: const Text('Nueva votación')),
        body: const Vacio(
          icono: Icons.style_outlined,
          titulo: 'Necesitas al menos 2 conjuntos',
          texto: 'Guarda conjuntos desde el asesor (desliza a la derecha los que te gusten) y vuelve aquí para ponerlos a votación.',
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Nueva votación')),
      body: CustomScrollView(slivers: [
        SliverToBoxAdapter(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  TextField(
                    controller: _pregunta,
                    maxLength: 120,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Pregunta para tus amigos',
                      helperText: 'Ej.: ¿Cuál me pongo para la cita del sábado?',
                      prefixIcon: Icon(Icons.chat_bubble_outline),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('¿Hasta cuándo pueden votar?', style: t.textTheme.titleSmall),
                  const SizedBox(height: 6),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final e in _duraciones.entries)
                      ChoiceChip(label: Text(e.value), selected: _horas == e.key, onSelected: (_) => setState(() => _horas = e.key)),
                  ]),
                  const SizedBox(height: 16),
                  Text('Elige de ${Votacion.minOpciones} a ${Votacion.maxOpciones} looks · ${_elegidos.length} elegidos',
                      style: t.textTheme.titleSmall),
                  const SizedBox(height: 8),
                ]),
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 110),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 220, childAspectRatio: .78, mainAxisSpacing: 10, crossAxisSpacing: 10),
            delegate: SliverChildBuilderDelegate(
              childCount: conjuntos.length,
              (context, i) {
                final c = conjuntos[i];
                final pos = _elegidos.indexOf(c.id!);
                final elegido = pos >= 0;
                return Semantics(
                  selected: elegido,
                  button: true,
                  label: elegido ? 'Opción ${_letra(pos)}: ${c.nombre}' : c.nombre,
                  child: Card(
                    margin: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                      side: BorderSide(color: elegido ? t.colorScheme.primary : t.colorScheme.outlineVariant, width: elegido ? 3 : 1),
                    ),
                    child: InkWell(
                      onTap: () => _tocar(c),
                      child: Stack(children: [
                        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Expanded(child: CollageConjunto(conjunto: c)),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(10, 2, 10, 10),
                            child: Text(c.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.textTheme.titleSmall),
                          ),
                        ]),
                        Positioned(
                          top: 8,
                          right: 8,
                          child: CircleAvatar(
                            radius: 15,
                            backgroundColor: elegido ? t.colorScheme.primary : t.colorScheme.surface.withValues(alpha: .85),
                            child: elegido
                                ? Text(_letra(pos), style: TextStyle(color: t.colorScheme.onPrimary, fontWeight: FontWeight.w800))
                                : Icon(Icons.add, size: 18, color: t.colorScheme.onSurfaceVariant),
                          ),
                        ),
                      ]),
                    ),
                  ),
                );
              },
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
              child: Builder(
                builder: (b) => FilledButton.icon(
                  onPressed: !listo || _creando
                      ? null
                      : () {
                          final caja = b.findRenderObject() as RenderBox?;
                          _crear(caja == null ? null : caja.localToGlobal(Offset.zero) & caja.size);
                        },
                  icon: _creando
                      ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.share),
                  label: Text(listo ? 'Crear y compartir enlace' : 'Elige al menos ${Votacion.minOpciones} looks'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Resultados en vivo de una votación.
class PantallaResultados extends StatelessWidget {
  const PantallaResultados({super.key, required this.id});
  final String id;

  Future<void> _ponerme(BuildContext context, Votacion v, int i) async {
    final datos = Armario.de(context);
    final o = v.opciones[i];
    final prendas = o.prendas.where((p) => datos.prendaPorId(p) != null).toList();
    if (prendas.isEmpty) {
      avisar(context, 'Las prendas de ese look ya no están en tu armario.', error: true);
      return;
    }
    final ok = await registrarLook(context, prendas: prendas, conjuntoId: o.conjunto, nombre: o.nombre);
    if (!ok || !context.mounted) return;
    try {
      await Repositorio.instancia.cerrarVotacion(v, elegida: i);
    } catch (_) {
      if (context.mounted) avisar(context, 'Quedó en tu historial, pero no se pudo cerrar la votación.', error: true);
    }
  }

  Future<void> _menu(BuildContext context, Votacion v, String accion) async {
    final repo = Repositorio.instancia;
    try {
      if (accion == 'cerrar') {
        await repo.cerrarVotacion(v);
      } else if (accion == 'eliminar') {
        final ok = await showDialog<bool>(
          context: context,
          builder: (d) => AlertDialog(
            title: const Text('¿Eliminar la votación?'),
            content: const Text('Se borran también los votos y el enlace deja de funcionar.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
              FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Eliminar')),
            ],
          ),
        );
        if (ok != true || !context.mounted) return;
        await repo.eliminarVotacion(v);
        if (context.mounted) Navigator.of(context).pop();
      }
    } catch (_) {
      if (context.mounted) avisar(context, 'No se pudo completar la acción.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return _ConVotos(
      builder: (context, s) {
        final v = s.data?.votaciones.where((x) => x.id == id).firstOrNull;
        final votos = (s.data?.votos ?? const <Voto>[]).where((x) => x.votacion == id).toList()
          ..sort((a, b) => b.creado.compareTo(a.creado));
        return Scaffold(
          appBar: AppBar(
            title: const Text('Resultados'),
            actions: [
              if (v != null)
                PopupMenuButton<String>(
                  onSelected: (a) => _menu(context, v, a),
                  itemBuilder: (_) => [
                    if (!v.cerrada) const PopupMenuItem(value: 'cerrar', child: Text('Cerrar votación')),
                    const PopupMenuItem(value: 'eliminar', child: Text('Eliminar')),
                  ],
                ),
            ],
          ),
          body: () {
            if (!s.hasData) {
              return s.hasError
                  ? const Vacio(icono: Icons.cloud_off, titulo: 'No se pudo cargar', texto: 'Revisa tu conexión.')
                  : const Center(child: CircularProgressIndicator());
            }
            if (v == null) return const Vacio(icono: Icons.how_to_vote_outlined, titulo: 'Votación no encontrada', texto: 'Puede que la hayas eliminado.');
            final conteo = v.conteo(votos);
            final total = votos.length;
            final max = conteo.reduce((a, b) => a > b ? a : b);
            final comentarios = votos.where((x) => (x.comentario ?? '').isNotEmpty || (x.nombre ?? '').isNotEmpty).toList();
            return ListView(padding: const EdgeInsets.all(16), children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(v.pregunta, style: t.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      Chip(
                        avatar: Icon(v.cerrada ? Icons.lock_outline : Icons.schedule, size: 18),
                        label: Text(_estado(v)),
                      ),
                      Chip(avatar: const Icon(Icons.people_outline, size: 18), label: Text('$total ${total == 1 ? 'voto' : 'votos'}')),
                    ]),
                    if (!v.cerrada) ...[
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        Builder(
                          builder: (b) => FilledButton.tonalIcon(
                            onPressed: () {
                              final caja = b.findRenderObject() as RenderBox?;
                              _compartir(context, v, id, origen: caja == null ? null : caja.localToGlobal(Offset.zero) & caja.size);
                            },
                            icon: const Icon(Icons.share),
                            label: const Text('Compartir enlace'),
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () async {
                            await Clipboard.setData(ClipboardData(text: enlaceVotacion(id)));
                            if (context.mounted) avisar(context, 'Enlace copiado.');
                          },
                          icon: const Icon(Icons.link),
                          label: const Text('Copiar enlace'),
                        ),
                      ]),
                    ],
                    const SizedBox(height: 16),
                    for (var i = 0; i < v.opciones.length; i++)
                      _TarjetaOpcion(
                        letra: _letra(i),
                        opcion: v.opciones[i],
                        votos: conteo[i],
                        total: total,
                        gana: total > 0 && conteo[i] == max,
                        elegida: v.elegida == i,
                        alPonerme: v.elegida == null ? () => _ponerme(context, v, i) : null,
                      ),
                    if (total == 0)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text('Aún no hay votos. Los resultados aparecen aquí en vivo.',
                            textAlign: TextAlign.center, style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                      ),
                    if (comentarios.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text('Quién votó', style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      for (final x in comentarios)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            backgroundColor: t.colorScheme.primaryContainer,
                            child: Text(_letra(x.opcion), style: TextStyle(color: t.colorScheme.onPrimaryContainer, fontWeight: FontWeight.w800)),
                          ),
                          title: Text((x.nombre ?? '').isEmpty ? 'Anónimo' : x.nombre!),
                          subtitle: (x.comentario ?? '').isEmpty ? null : Text('«${x.comentario}»'),
                        ),
                    ],
                  ]),
                ),
              ),
            ]);
          }(),
        );
      },
    );
  }
}

/// Mantiene UNA suscripción en vivo mientras la pantalla está abierta (no una por cada redibujo).
class _ConVotos extends StatefulWidget {
  const _ConVotos({required this.builder});
  final AsyncWidgetBuilder<_DatosVotos> builder;

  @override
  State<_ConVotos> createState() => _ConVotosState();
}

class _ConVotosState extends State<_ConVotos> {
  late final _stream = Repositorio.instancia.vigilarVotaciones();

  @override
  Widget build(BuildContext context) => StreamBuilder<_DatosVotos>(stream: _stream, builder: widget.builder);
}

class _TarjetaOpcion extends StatelessWidget {
  const _TarjetaOpcion({
    required this.letra,
    required this.opcion,
    required this.votos,
    required this.total,
    required this.gana,
    required this.elegida,
    required this.alPonerme,
  });

  final String letra;
  final ({String nombre, List<String> prendas, String? conjunto}) opcion;
  final int votos, total;
  final bool gana, elegida;
  final VoidCallback? alPonerme;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final pct = total == 0 ? 0.0 : votos / total;
    final destacado = elegida || gana;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: destacado ? t.colorScheme.primary : t.colorScheme.outlineVariant, width: destacado ? 2 : 1),
      ),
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
                child: CollageConjunto(conjunto: Conjunto(nombre: opcion.nombre, prendas: opcion.prendas)),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                CircleAvatar(
                  radius: 12,
                  backgroundColor: t.colorScheme.primary,
                  child: Text(letra, style: TextStyle(fontSize: 12, color: t.colorScheme.onPrimary, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(opcion.nombre, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.textTheme.titleSmall)),
              ]),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 4, children: [
                if (elegida) _Insignia(texto: 'Te la pusiste', icono: Icons.check_circle),
                if (gana && !elegida) _Insignia(texto: 'Va ganando', icono: Icons.emoji_events_outlined),
              ]),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(value: pct, minHeight: 10, backgroundColor: t.colorScheme.surfaceContainerHighest),
              ),
              const SizedBox(height: 4),
              Text('$votos ${votos == 1 ? 'voto' : 'votos'} · ${(pct * 100).round()}%',
                  style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
              if (alPonerme != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(onPressed: alPonerme, icon: const Icon(Icons.checkroom, size: 18), label: const Text('Me pongo esta')),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Insignia extends StatelessWidget {
  const _Insignia({required this.texto, required this.icono});
  final String texto;
  final IconData icono;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: t.colorScheme.tertiaryContainer, borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icono, size: 14, color: t.colorScheme.onTertiaryContainer),
        const SizedBox(width: 4),
        Text(texto, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: t.colorScheme.onTertiaryContainer)),
      ]),
    );
  }
}
