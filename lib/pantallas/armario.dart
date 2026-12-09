import 'package:flutter/material.dart';

import '../estado.dart';
import '../modelos.dart';
import '../widgets/comunes.dart';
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

    return Scaffold(
      appBar: AppBar(
        title: Text('Mi armario · ${datos.prendas.length}'),
        actions: [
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
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                decoration: const InputDecoration(hintText: 'Buscar: "jean azul", "elegante"…', prefixIcon: Icon(Icons.search), isDense: true),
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
                    child: ChoiceChip(label: const Text('Todo'), selected: _filtro == null, onSelected: (_) => setState(() => _filtro = null)),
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
          ]),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PantallaNuevaPrenda())),
        icon: const Icon(Icons.add_a_photo_outlined),
        label: const Text('Agregar prenda'),
      ),
      body: !datos.cargado
          ? (datos.error != null ? Vacio(icono: Icons.wifi_off, titulo: 'Sin conexión', texto: datos.error!) : const Center(child: CircularProgressIndicator()))
          : datos.prendas.isEmpty
              ? const Vacio(
                  icono: Icons.checkroom,
                  titulo: 'Tu armario está vacío',
                  texto: 'Toma fotos de tus prendas y accesorios sobre un fondo liso. La app quita el fondo y las clasifica sola.',
                )
              : lista.isEmpty
                  ? const Vacio(icono: Icons.search_off, titulo: 'Sin resultados', texto: 'Prueba otro filtro o búsqueda.')
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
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
                        alTocar: () => Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => Armario(
                            datos: datos,
                            child: PantallaDetallePrenda(prenda: lista[i], alArmarCon: widget.alArmarCon),
                          ),
                        )),
                      ),
                    ),
    );
  }
}
