import 'package:flutter/material.dart';

import '../estado.dart';
import '../modelos.dart';
import '../servicios/repositorio.dart';
import '../widgets/comunes.dart';
import 'prueba.dart';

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
          leading: const Icon(Icons.auto_awesome),
          title: const Text('Pruébamelo · Verme en 3D'),
          subtitle: const Text('Foto realista y figura 3D tuya con este conjunto'),
          onTap: () => Navigator.pop(context, 'probar'),
        ),
        ListTile(leading: const Icon(Icons.today_outlined), title: const Text('Lo usé hoy'), onTap: () => Navigator.pop(context, 'usar')),
        ListTile(leading: const Icon(Icons.edit_outlined), title: const Text('Cambiar nombre'), onTap: () => Navigator.pop(context, 'nombre')),
        ListTile(leading: const Icon(Icons.delete_outline), title: const Text('Eliminar'), onTap: () => Navigator.pop(context, 'eliminar')),
        const SizedBox(height: 12),
      ]),
    );
    if (!context.mounted || accion == null) return;
    final repo = Repositorio.instancia;
    try {
      switch (accion) {
        case 'probar':
          await Navigator.of(context).push(MaterialPageRoute<void>(
            // La página nueva queda fuera del árbol de Inicio: se le pasa el mismo estado en vivo.
            builder: (_) => Armario(datos: datos, child: PantallaPrueba(conjuntoId: c.id!)),
          ));
        case 'usar':
          await repo.marcarUsado(c, datos.prendas);
          if (context.mounted) avisar(context, '¡Anotado! Así el asesor sabe qué usas más.');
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
      appBar: AppBar(title: Text('Mis conjuntos · ${datos.conjuntos.length}')),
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
                        child: Stack(children: [
                          Positioned.fill(child: CollageConjunto(conjunto: c)),
                          if (c.pruebaFoto != null || c.modelo3d != null)
                            Positioned(
                              top: 8,
                              right: 8,
                              child: Tooltip(
                                message: c.modelo3d != null ? 'Tiene figura 3D' : 'Tiene foto de prueba',
                                child: CircleAvatar(
                                  radius: 14,
                                  backgroundColor: t.colorScheme.primaryContainer,
                                  child: Icon(c.modelo3d != null ? Icons.view_in_ar : Icons.person_outline, size: 16, color: t.colorScheme.onPrimaryContainer),
                                ),
                              ),
                            ),
                        ]),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Expanded(child: Text(c.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.textTheme.titleSmall)),
                            Icon(c.origen == 'ia' ? Icons.auto_awesome : Icons.touch_app_outlined, size: 16, color: t.colorScheme.primary,
                                semanticLabel: c.origen == 'ia' ? 'Sugerido por la IA' : 'Armado a mano'),
                          ]),
                          if (c.ocasion != null) Text(c.ocasion!, style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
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
