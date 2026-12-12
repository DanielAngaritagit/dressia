import 'package:flutter/material.dart';

import '../estado.dart';
import '../modelos.dart';
import '../servicios/repositorio.dart';
import '../widgets/comunes.dart';
import '../widgets/verme.dart';
import 'cual_me_pongo.dart';
import 'historial.dart';

/// Conjuntos guardados (de la IA o armados a mano).
class PantallaConjuntos extends StatelessWidget {
  const PantallaConjuntos({super.key});

  Future<void> _acciones(BuildContext context, Conjunto c) async {
    final datos = Armario.de(context);
    final accion = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (_) => Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: const Icon(Icons.person_outline),
          title: Text(c.pruebaFoto == null ? 'Verme con este conjunto' : 'Ver mi imagen con este conjunto'),
          subtitle: const Text('Pídesela a Gemini o ChatGPT con tus fotos'),
          onTap: () => Navigator.pop(context, 'verme'),
        ),
        ListTile(
          leading: const Icon(Icons.today_outlined),
          title: const Text('Me lo puse'),
          subtitle: Text(() {
            final u = datos.ultimoUso(conjuntoId: c.id, prendas: c.prendas);
            return u == null ? 'Anotarlo en tu historial' : 'Última vez: ${haceCuanto(u.fecha)}${(u.con ?? '').isEmpty ? '' : ' · ${u.con}'}';
          }()),
          onTap: () => Navigator.pop(context, 'usar'),
        ),
        ListTile(
          leading: const Icon(Icons.how_to_vote_outlined),
          title: const Text('Ponerlo a votación'),
          subtitle: const Text('Tus amigos eligen entre este y otros looks'),
          onTap: () => Navigator.pop(context, 'votar'),
        ),
        ListTile(leading: const Icon(Icons.edit_outlined), title: const Text('Cambiar nombre'), onTap: () => Navigator.pop(context, 'nombre')),
        ListTile(leading: const Icon(Icons.delete_outline), title: const Text('Eliminar'), onTap: () => Navigator.pop(context, 'eliminar')),
        const SizedBox(height: 12),
      ]),
    );
    if (!context.mounted || accion == null) return;
    final repo = Repositorio.instancia;
    try {
      switch (accion) {
        case 'verme':
          await abrirVerme(context, c);
        case 'usar':
          await registrarLook(context, prendas: c.prendas, conjuntoId: c.id, nombre: c.nombre);
        case 'votar':
          await nuevaVotacion(context, con: c);
        case 'nombre':
          final control = TextEditingController(text: c.nombre);
          final nuevo = await showDialog<String>(
            context: context,
            builder: (d) => AlertDialog(
              title: const Text('Nombre del conjunto'),
              content: TextField(controller: control, autofocus: true),
              actions: [
                TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
                FilledButton(onPressed: () => Navigator.pop(d, control.text.trim()), child: const Text('Guardar')),
              ],
            ),
          );
          if (nuevo != null && nuevo.isNotEmpty) await repo.guardarConjunto(c..nombre = nuevo);
        case 'eliminar':
          await repo.eliminarConjunto(c);
      }
    } catch (_) {
      if (context.mounted) avisar(context, 'No se pudo completar la acción.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final datos = Armario.de(context);
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text('Tus looks · ${datos.conjuntos.length}'),
        actions: [
          IconButton(
            tooltip: '¿Cuál me pongo? (votan tus amigos)',
            icon: const Icon(Icons.how_to_vote_outlined),
            onPressed: () => abrirVotaciones(context),
          ),
          IconButton(
            tooltip: 'Lo que me puse (historial)',
            icon: const Icon(Icons.calendar_month_outlined),
            onPressed: () => abrirHistorial(context),
          ),
        ],
      ),
      body: datos.conjuntos.isEmpty
          ? const Vacio(
              icono: Icons.style_outlined,
              titulo: 'Aún no tienes conjuntos',
              texto: 'Pídele ideas al asesor y desliza a la derecha los que te gusten, o arma uno a mano.',
            )
          : GridView.builder(
              padding: const EdgeInsets.all(12),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 320, childAspectRatio: .8, mainAxisSpacing: 12, crossAxisSpacing: 12),
              itemCount: datos.conjuntos.length,
              itemBuilder: (context, i) {
                final c = datos.conjuntos[i];
                return Card(
                  child: InkWell(
                    onTap: () => _acciones(context, c),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Expanded(
                        child: c.pruebaFoto != null
                            ? Stack(children: [
                                Positioned.fill(child: FotoPrivada(c.pruebaFoto!, ajuste: BoxFit.cover)),
                                Positioned(
                                  top: 8,
                                  right: 8,
                                  child: Tooltip(
                                    message: 'Imagen tuya con este conjunto',
                                    child: CircleAvatar(
                                      radius: 14,
                                      backgroundColor: t.colorScheme.primaryContainer,
                                      child: Icon(Icons.person, size: 16, color: t.colorScheme.onPrimaryContainer),
                                    ),
                                  ),
                                ),
                              ])
                            : CollageConjunto(conjunto: c),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Expanded(child: Text(c.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.textTheme.titleSmall)),
                            Icon(c.origen == 'ia' ? Icons.style_outlined : Icons.pan_tool_alt_outlined, size: 16, color: t.colorScheme.onSurfaceVariant,
                                semanticLabel: c.origen == 'ia' ? 'Sugerido por la IA' : 'Armado a mano'),
                          ]),
                          Text(
                            [
                              ?c.ocasion,
                              () {
                                final u = datos.ultimoUso(conjuntoId: c.id, prendas: c.prendas);
                                return u == null ? 'Sin usar' : 'Usado ${haceCuanto(u.fecha)}';
                              }(),
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
                          ),
                        ]),
                      ),
                    ]),
                  ),
                );
              },
            ),
    );
  }
}
