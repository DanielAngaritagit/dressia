import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../estado.dart';
import '../modelos.dart';
import '../servicios/recorte.dart';
import '../servicios/repositorio.dart';
import '../tema.dart';
import '../widgets/conjunto_hoy.dart';
import '../widgets/comunes.dart';
import 'cual_me_pongo.dart';
import 'historial.dart';
import 'lo_que_falta.dart';
import 'maleta.dart';
import 'me_sirve.dart';
import 'prenda.dart';

const _dias = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];

/// Inicio del armario: saludo, look de hoy, atajos y la cuadrícula con filtros y búsqueda.
class PantallaArmario extends StatefulWidget {
  const PantallaArmario({super.key, required this.alArmarCon});
  final void Function(String idPrenda) alArmarCon;

  @override
  State<PantallaArmario> createState() => _PantallaArmarioState();
}

class _PantallaArmarioState extends State<PantallaArmario> {
  Categoria? _filtro;
  bool _soloFavoritas = false, _buscando = false;
  String _busqueda = '';
  int? _recortando; // cuántas faltan mientras se quita el fondo a todas
  bool _preparandoModelo = false; // la primera vez, Google Play descarga el modelo
  final _campoBusqueda = TextEditingController();

  @override
  void dispose() {
    _campoBusqueda.dispose();
    super.dispose();
  }

  /// Quita el fondo, una por una, a las prendas que se guardaron con la foto completa.
  Future<void> _recortarTodas(List<Prenda> pendientes) async {
    var listas = 0, fallidas = 0;
    setState(() {
      _recortando = pendientes.length;
      _preparandoModelo = true;
    });
    final listo = await prepararRecorte();
    if (!mounted) return;
    setState(() => _preparandoModelo = false);
    if (!listo) {
      setState(() => _recortando = null);
      avisar(context, motivoFalloRecorte ?? 'No se pudo preparar el modelo para quitar fondos.', error: true);
      return;
    }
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
          : listas == 0
              ? (motivoFalloRecorte ?? 'No se pudo quitar el fondo.')
              : 'Se quitó el fondo a $listas; en $fallidas no se pudo (mejor una foto nueva sobre fondo liso).',
      error: fallidas > 0 && listas == 0,
    );
  }

  Future<void> _vaciarCesto() async {
    try {
      await Repositorio.instancia.vaciarCesto();
      if (mounted) avisar(context, 'Todo lo del cesto está disponible otra vez.');
    } catch (e) {
      if (mounted) avisar(context, 'No se pudo actualizar. ${causaError(e)}', error: true);
    }
  }

  void _alternarBusqueda() => setState(() {
    _buscando = !_buscando;
    if (!_buscando) {
      _busqueda = '';
      _campoBusqueda.clear();
    }
  });

  void _abrirPrenda(DatosArmario datos, Prenda p) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => Armario(
        datos: datos,
        child: PantallaDetallePrenda(prenda: p, alArmarCon: widget.alArmarCon),
      ),
    ),
  );

  Future<void> _pedirNombre(Perfil p) async {
    final control = TextEditingController();
    final nuevo = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('¿Cómo te llamas?'),
        content: TextField(
          controller: control,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'Tu nombre o apodo'),
          onSubmitted: (v) => Navigator.pop(d, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(d, control.text.trim()), child: const Text('Guardar')),
        ],
      ),
    );
    if (nuevo == null || nuevo.isEmpty || !mounted) return;
    final antes = p.nombre;
    try {
      await Repositorio.instancia.guardarPerfil(p..nombre = nuevo);
      if (mounted) setState(() {});
    } catch (e) {
      p.nombre = antes;
      if (mounted) avisar(context, 'No se pudo guardar el nombre. ${causaError(e)}', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final datos = Armario.de(context);
    final t = Theme.of(context);

    if (!datos.cargado) {
      return Scaffold(
        body: datos.error != null
            ? Vacio(
                icono: Icons.wifi_off_rounded,
                titulo: 'Sin conexión',
                texto: 'No pude leer tu armario. Revisa tu internet.',
                accion: FilledButton.tonal(onPressed: datos.reintentar, child: const Text('Reintentar')),
              )
            : const Center(child: CircularProgressIndicator()),
      );
    }
    if (datos.prendas.isEmpty && datos.error != null) {
      return Scaffold(
        body: Vacio(
                icono: Icons.wifi_off_rounded,
                titulo: 'Sin conexión',
                texto: 'No pude leer tu armario. Revisa tu internet.',
                accion: FilledButton.tonal(onPressed: datos.reintentar, child: const Text('Reintentar')),
              ),
      );
    }
    if (datos.prendas.isEmpty) {
      return Scaffold(
        body: Vacio(
          icono: Icons.checkroom_rounded,
          titulo: 'Tu armario está vacío',
          texto: 'Toma fotos de tu ropa sobre un fondo liso. Del resto me encargo yo.',
          accion: FilledButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => Armario(datos: datos, child: const PantallaNuevaPrenda()),
              ),
            ),
            icon: const Icon(Icons.add_a_photo_outlined),
            label: const Text('Agregar mi primera prenda'),
          ),
        ),
      );
    }

    final lista = datos.prendas.where((p) {
      if (_filtro != null && p.categoria != _filtro) return false;
      if (_soloFavoritas && !p.favorita) return false;
      if (_busqueda.isEmpty) return true;
      final texto = [p.titulo, p.subcategoria, ...p.colores, ...p.estilos, p.patron].whereType<String>().join(' ').toLowerCase();
      return texto.contains(_busqueda.toLowerCase());
    }).toList();
    final sinFiltros = _filtro == null && !_soloFavoritas && _busqueda.isEmpty;
    final sinFondo = datos.prendas.where((p) => p.fotoRecorte == null).toList();
    final enCesto = datos.prendas.where((p) => p.estado == 'cesto').length;
    final prestadas = datos.prendas.where((p) => p.estado == 'prestada').length;
    String? correo;
    try {
      correo = Supabase.instance.client.auth.currentUser?.email;
    } catch (_) {} // sin Supabase (vitrina de diseño)
    final nombre = nombreParaSaludar(datos.perfil?.nombre, correo);
    final hoy = DateTime.now();

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, c) {
            final ancho = c.maxWidth >= 900;
            final lado = c.maxWidth > 1240 ? (c.maxWidth - 1200) / 2 : (ancho ? 28.0 : 16.0);
            SliverToBoxAdapter bloque(Widget w, {double arriba = 16}) => SliverToBoxAdapter(
              child: Padding(padding: EdgeInsets.fromLTRB(lado, arriba, lado, 0), child: w),
            );

            final cabecera = Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_dias[hoy.weekday - 1]} · ${datos.prendas.length} prendas',
                        style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 2),
                      if (nombre.isEmpty && datos.perfil != null)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
                            onPressed: () => _pedirNombre(datos.perfil!),
                            icon: const Icon(Icons.badge_outlined, size: 18),
                            label: const Text('¿Cómo te llamas?'),
                          ),
                        ),
                      Text(
                        nombre.isEmpty ? '¿Qué te pones hoy?' : 'Hola, $nombre',
                        style: (ancho ? t.textTheme.displaySmall : t.textTheme.headlineMedium),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: _buscando ? 'Cerrar búsqueda' : 'Buscar',
                  onPressed: _alternarBusqueda,
                  icon: Icon(_buscando ? Icons.close_rounded : Icons.search_rounded),
                ),
                IconButton(
                  tooltip: _soloFavoritas ? 'Ver todas' : 'Sólo favoritas',
                  isSelected: _soloFavoritas,
                  icon: const Icon(Icons.favorite_border_rounded),
                  selectedIcon: Icon(Icons.favorite_rounded, color: t.colorScheme.primary),
                  onPressed: () => setState(() => _soloFavoritas = !_soloFavoritas),
                ),
              ],
            );

            final hoyYAtajos = ancho
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Expanded(flex: 3, child: TarjetaConjuntoHoy()),
                      const SizedBox(width: 20),
                      Expanded(flex: 2, child: _Atajos(enCuadricula: true)),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [const TarjetaConjuntoHoy(), const SizedBox(height: 16), _Atajos(enCuadricula: false)],
                  );

            final categorias = [for (final cat in Categoria.values) (cat, datos.prendas.where((p) => p.categoria == cat).length)]
                .where((e) => e.$2 > 0)
                .toList();

            return CustomScrollView(
              slivers: [
                bloque(cabecera, arriba: 12),
                if (datos.error != null)
                  bloque(_Aviso(
                    icono: Icons.wifi_off_rounded,
                    texto: datos.error!,
                    accion: TextButton(onPressed: datos.reintentar, child: const Text('Reintentar')),
                  )),
                if (_buscando)
                  bloque(
                    TextField(
                      controller: _campoBusqueda,
                      autofocus: true,
                      decoration: const InputDecoration(hintText: 'Jean azul, algo elegante…', prefixIcon: Icon(Icons.search_rounded)),
                      onChanged: (v) => setState(() => _busqueda = v.trim()),
                    ),
                  ),
                if (sinFiltros) bloque(hoyYAtajos, arriba: 20),
                if (sinFiltros && (enCesto > 0 || prestadas > 0))
                  bloque(
                    _Aviso(
                      icono: Icons.local_laundry_service_outlined,
                      texto: [
                        if (enCesto > 0) '$enCesto en el cesto',
                        if (prestadas > 0) '$prestadas ${prestadas == 1 ? 'prestada' : 'prestadas'}',
                      ].join(' · '),
                      accion: enCesto > 0 ? TextButton(onPressed: _vaciarCesto, child: const Text('Ya lavé todo')) : null,
                    ),
                  ),
                if (sinFondo.isNotEmpty || _recortando != null)
                  bloque(
                    _Aviso(
                      icono: Icons.auto_fix_high_outlined,
                      texto: _preparandoModelo
                          ? 'Descargando el modelo para quitar fondos (sólo la primera vez)…'
                          : _recortando != null
                          ? 'Quitando el fondo… faltan $_recortando'
                          : '${sinFondo.length} ${sinFondo.length == 1 ? 'prenda tiene' : 'prendas tienen'} el fondo de la foto',
                      accion: _recortando != null
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                            )
                          : TextButton(onPressed: () => _recortarTodas(sinFondo), child: const Text('Quitarlo')),
                    ),
                    arriba: 10,
                  ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 64,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.fromLTRB(lado, 20, lado, 4),
                      children: [
                        _Pildora(texto: 'Todo ${datos.prendas.length}', activa: _filtro == null, alTocar: () => setState(() => _filtro = null)),
                        for (final (cat, n) in categorias)
                          _Pildora(
                            texto: '${cat.titulo} $n',
                            activa: _filtro == cat,
                            alTocar: () => setState(() => _filtro = _filtro == cat ? null : cat),
                          ),
                      ],
                    ),
                  ),
                ),
                if (lista.isEmpty)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Vacio(icono: Icons.search_off_rounded, titulo: 'Nada por aquí', texto: 'Prueba con otro filtro o búsqueda.'),
                  )
                else
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(lado, 12, lado, 32),
                    sliver: SliverGrid.builder(
                      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: ancho ? 230 : 200,
                        childAspectRatio: .76,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                      ),
                      itemCount: lista.length,
                      itemBuilder: (context, i) =>
                          TarjetaPrenda(key: ValueKey(lista[i].id), prenda: lista[i], alTocar: () => _abrirPrenda(datos, lista[i])),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Atajos a las herramientas: fila de 5 en el celular, cuadrícula al lado del look en pantallas anchas.
class _Atajos extends StatelessWidget {
  const _Atajos({required this.enCuadricula});
  final bool enCuadricula;

  @override
  Widget build(BuildContext context) {
    final atajos = <(IconData, String, String, void Function(BuildContext))>[
      (Icons.shopping_bag_outlined, '¿Me sirve?', 'Antes de comprar', abrirMeSirve),
      (Icons.luggage_outlined, 'Maleta', 'Para tu viaje', abrirMaletas),
      (Icons.how_to_vote_outlined, 'Votar', 'Tus amigos eligen', abrirVotaciones),
      (Icons.extension_outlined, 'Me falta', 'Qué comprar', abrirLoQueFalta),
      (Icons.calendar_month_outlined, 'Historial', 'Lo que te pusiste', abrirHistorial),
    ];
    if (!enCuadricula) {
      return Row(
        children: [
          for (final a in atajos)
            Expanded(
              child: Semantics(
                button: true,
                label: a.$2,
                excludeSemantics: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => a.$4(context),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(color: Paleta.tarjeta, borderRadius: BorderRadius.circular(18)),
                          child: Icon(a.$1, color: Paleta.lila),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          a.$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: Paleta.texto),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    }
    return Column(
      children: [
        for (final (i, a) in atajos.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
            child: SizedBox(
              height: 58,
              child: Material(
                color: Paleta.tarjeta,
                borderRadius: BorderRadius.circular(22),
                child: InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: () => a.$4(context),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      children: [
                        Icon(a.$1, color: Paleta.lila),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                a.$2,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w700, color: Paleta.texto),
                              ),
                              Text(
                                a.$3,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12, color: Paleta.suave),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: Paleta.suave),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Pildora extends StatelessWidget {
  const _Pildora({required this.texto, required this.activa, required this.alTocar});
  final String texto;
  final bool activa;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Semantics(
        selected: activa,
        button: true,
        child: Material(
          color: activa ? Paleta.texto : Paleta.tarjeta,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: alTocar,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                widthFactor: 1,
                child: Text(
                  texto,
                  style: TextStyle(fontWeight: activa ? FontWeight.w700 : FontWeight.w500, color: activa ? Paleta.fondo : Paleta.texto),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Aviso extends StatelessWidget {
  const _Aviso({required this.icono, required this.texto, this.accion});
  final IconData icono;
  final String texto;
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
      constraints: const BoxConstraints(minHeight: 52),
      decoration: BoxDecoration(color: Paleta.tarjeta, borderRadius: BorderRadius.circular(20)),
      child: Row(
        children: [
          Icon(icono, size: 20, color: Paleta.durazno),
          const SizedBox(width: 12),
          Expanded(
            child: Text(texto, style: const TextStyle(color: Paleta.texto)),
          ),
          ?accion,
        ],
      ),
    );
  }
}
