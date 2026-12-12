import 'package:flutter/material.dart';

import '../estado.dart';
import '../modelos.dart';
import '../servicios/recorte.dart';
import '../servicios/repositorio.dart';
import '../widgets/conjunto_hoy.dart';
import '../widgets/comunes.dart';
import 'me_sirve.dart';
import 'prenda.dart';

/// Cuadrícula del armario con filtros por categoría, búsqueda y favoritas.
class PantallaArmario extends StatefulWidget {
  const PantallaArmario({super.key, required this.alArmarCon});
  final void Function(String idPrenda) alArmarCon;

  @override
  State<PantallaArmario> createState() => _PantallaArmarioState();
}

class _PantallaArmarioState extends State<PantallaArmario> {
  Categoria? _filtro;
  bool _soloFavoritas = false;
  String _busqueda = '';
  int? _recortando; // cuántas faltan mientras se quita el fondo a todas

  /// Quita el fondo, una por una, a las prendas que se guardaron con la foto completa.
  Future<void> _recortarTodas(List<Prenda> pendientes) async {
    var listas = 0, fallidas = 0;
    setState(() => _recortando = pendientes.length);
    for (final p in pendientes) {
      try {
        if (await recortarPrendaGuardada(p)) {
          listas++;
        } else {
          fallidas++;
        }
      } catch (_) {
        fallidas++;
      }
      if (mounted) setState(() => _recortando = _recortando! - 1);
    }
    if (!mounted) return;
    setState(() => _recortando = null);
    avisar(
      context,
      fallidas == 0
          ? 'Listo: se quitó el fondo a $listas ${listas == 1 ? 'prenda' : 'prendas'}.'
          : 'Se quitó el fondo a $listas; en $fallidas no se pudo (mejor una foto nueva sobre fondo liso).',
      error: fallidas > 0 && listas == 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    final datos = Armario.de(context);
    final t = Theme.of(context);
    final lista = datos.prendas.where((p) {
      if (_filtro != null && p.categoria != _filtro) return false;
      if (_soloFavoritas && !p.favorita) return false;
      if (_busqueda.isEmpty) return true;
      final texto = [p.titulo, p.subcategoria, ...p.colores, ...p.estilos, p.patron].whereType<String>().join(' ').toLowerCase();
      return texto.contains(_busqueda.toLowerCase());
    }).toList();

    final sinFondo = datos.prendas.where((p) => p.fotoRecorte == null).toList();
    final aviso = sinFondo.isEmpty && _recortando == null
        ? null
        : Card(
            margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            color: t.colorScheme.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Text(
                    _recortando != null
                        ? 'Quitando el fondo… faltan $_recortando'
                        : '${sinFondo.length} ${sinFondo.length == 1 ? 'prenda conserva' : 'prendas conservan'} el fondo de la foto.',
                    style: TextStyle(color: t.colorScheme.onSecondaryContainer),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: _recortando != null ? null : () => _recortarTodas(sinFondo),
                    icon: _recortando != null
                        ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.auto_fix_high),
                    label: Text(sinFondo.length == 1 ? 'Quitar el fondo' : 'Quitar el fondo a todas'),
                  ),
                ],
              ),
            ),
          );

    final sinFiltros = _filtro == null && !_soloFavoritas && _busqueda.isEmpty;
    final enCesto = datos.prendas.where((p) => p.estado == 'cesto').length;
    final prestadas = datos.prendas.where((p) => p.estado == 'prestada').length;
    final avisoCesto = enCesto == 0 && prestadas == 0
        ? null
        : Card(
            margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 4,
                children: [
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.local_laundry_service_outlined, size: 20, color: t.colorScheme.primary),
                    const SizedBox(width: 8),
                    Text([
                      if (enCesto > 0) '$enCesto en el cesto',
                      if (prestadas > 0) '$prestadas ${prestadas == 1 ? 'prestada' : 'prestadas'}',
                    ].join(' · ')),
                  ]),
                  if (enCesto > 0)
                    TextButton.icon(
                      onPressed: () async {
                        try {
                          await Repositorio.instancia.vaciarCesto();
                          if (context.mounted) avisar(context, 'Listo: todo lo del cesto está disponible otra vez.');
                        } catch (_) {
                          if (context.mounted) avisar(context, 'No se pudo actualizar. Revisa tu conexión.', error: true);
                        }
                      },
                      icon: const Icon(Icons.done_all),
                      label: const Text('Ya lavé todo'),
                    ),
                ],
              ),
            ),
          );

    return Scaffold(
      appBar: AppBar(
        title: Text('Mi armario · ${datos.prendas.length}'),
        actions: [
          IconButton(
            tooltip: '¿Me sirve esta prenda? (de compras)',
            icon: const Icon(Icons.shopping_bag_outlined),
            onPressed: () => abrirMeSirve(context),
          ),
          IconButton(
            tooltip: _soloFavoritas ? 'Ver todas' : 'Sólo favoritas',
            isSelected: _soloFavoritas,
            icon: const Icon(Icons.favorite_border),
            selectedIcon: Icon(Icons.favorite, color: t.colorScheme.tertiary),
            onPressed: () => setState(() => _soloFavoritas = !_soloFavoritas),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(112),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Buscar: "jean azul", "elegante"…',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _busqueda = v.trim()),
                ),
              ),
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: const Text('Todo'),
                        selected: _filtro == null,
                        onSelected: (_) => setState(() => _filtro = null),
                      ),
                    ),
                    for (final c in Categoria.values)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: ChoiceChip(
                          avatar: Icon(c.icono, size: 18),
                          label: Text('${c.titulo} ${datos.prendas.where((p) => p.categoria == c).length}'),
                          selected: _filtro == c,
                          onSelected: (s) => setState(() => _filtro = s ? c : null),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PantallaNuevaPrenda())),
        icon: const Icon(Icons.add_a_photo_outlined),
        label: const Text('Agregar prenda'),
      ),
      body: !datos.cargado
          ? (datos.error != null
                ? Vacio(icono: Icons.wifi_off, titulo: 'Sin conexión', texto: datos.error!)
                : const Center(child: CircularProgressIndicator()))
          : datos.prendas.isEmpty
          ? const Vacio(
              icono: Icons.checkroom,
              titulo: 'Tu armario está vacío',
              texto: 'Toma fotos de tus prendas y accesorios sobre un fondo liso. La app quita el fondo y las clasifica sola.',
            )
          : lista.isEmpty
          ? const Vacio(icono: Icons.search_off, titulo: 'Sin resultados', texto: 'Prueba otro filtro o búsqueda.')
          : CustomScrollView(
              slivers: [
                // El conjunto del día y los avisos sólo con la vista completa (sin filtros ni búsqueda).
                if (sinFiltros) const SliverToBoxAdapter(child: TarjetaConjuntoHoy()),
                if (sinFiltros && avisoCesto != null) SliverToBoxAdapter(child: avisoCesto),
                if (aviso != null) SliverToBoxAdapter(child: aviso),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
                  sliver: SliverGrid.builder(
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 190,
                      childAspectRatio: .78,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                    ),
                    itemCount: lista.length,
                    itemBuilder: (context, i) => TarjetaPrenda(
                      key: ValueKey(lista[i].id),
                      prenda: lista[i],
                      alTocar: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => Armario(
                            datos: datos,
                            child: PantallaDetallePrenda(prenda: lista[i], alArmarCon: widget.alArmarCon),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
