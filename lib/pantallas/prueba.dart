import 'package:flutter/material.dart';

import '../estado.dart';
import '../modelos.dart';
import '../servicios/ia.dart';
import '../servicios/repositorio.dart';
import '../widgets/comunes.dart';
import '../widgets/tres_d.dart';

/// «Pruébamelo»: foto realista del usuario con la prenda de arriba del conjunto (try-on)
/// y, a partir de ella, una figura 3D que se puede girar.
class PantallaPrueba extends StatefulWidget {
  const PantallaPrueba({super.key, required this.conjuntoId});
  final String conjuntoId;

  @override
  State<PantallaPrueba> createState() => _PantallaPruebaState();
}

class _PantallaPruebaState extends State<PantallaPrueba> {
  String? _tarea; // 'prueba' | 'figura' mientras se genera
  bool _aceptando = false;

  /// La misma regla que el servidor: vestido, o parte de arriba (superior; si no, abrigo) + parte de abajo.
  List<Prenda> _capas(List<Prenda> prendas) {
    Prenda? de(Categoria c) {
      for (final p in prendas) {
        if (p.categoria == c) return p;
      }
      return null;
    }

    final vestido = de(Categoria.vestido);
    if (vestido != null) return [vestido];
    return [?(de(Categoria.superior) ?? de(Categoria.abrigo)), ?de(Categoria.inferior)];
  }

  static String _lista(List<String> nombres) =>
      nombres.length <= 1 ? nombres.join() : '${nombres.sublist(0, nombres.length - 1).join(', ')} y ${nombres.last}';

  Future<void> _generar(String tipo) async {
    setState(() => _tarea = tipo);
    try {
      final r = await ServicioIA.instancia.generar3d(tipo, widget.conjuntoId);
      if (mounted) {
        final vestidas = (r['vestidas'] as List?)?.length;
        final esperadas = (r['esperadas'] as num?)?.toInt();
        avisar(
          context,
          tipo == 'figura'
              ? 'Figura 3D lista en ${r['segundos']} s. Gírala con el dedo.'
              : (vestidas != null && esperadas != null && vestidas < esperadas)
                  ? 'Se vistió sólo «${(r['vestidas'] as List).join('», «')}»: la otra prenda falló. Prueba «Generar de nuevo».'
                  : '¡Listo en ${r['segundos']} s! Así te queda.',
          error: vestidas != null && esperadas != null && vestidas < esperadas,
        );
      }
    } on ErrorIA catch (e) {
      if (mounted) avisar(context, e.mensaje, error: true);
    } finally {
      cambiosGpu.value++;
      if (mounted) setState(() => _tarea = null);
    }
  }

  Future<void> _aceptar() async {
    setState(() => _aceptando = true);
    try {
      await Repositorio.instancia.aceptar3d();
    } catch (_) {
      if (mounted) avisar(context, 'No se pudo guardar. Revisa tu conexión.', error: true);
    } finally {
      if (mounted) setState(() => _aceptando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final datos = Armario.de(context);
    final t = Theme.of(context);
    Conjunto? c;
    for (final x in datos.conjuntos) {
      if (x.id == widget.conjuntoId) c = x;
    }
    if (c == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Pruébamelo')),
        body: const Vacio(icono: Icons.style_outlined, titulo: 'Conjunto no encontrado', texto: 'Puede que lo hayas eliminado desde otro dispositivo.'),
      );
    }
    final conjunto = c;
    final perfil = datos.perfil;
    final todas = datos.prendasDe(conjunto);
    final capas = _capas(todas);
    final vestibles = _lista([for (final p in capas) '«${p.titulo}»']);
    final sinVestir = [for (final p in todas) if (!capas.contains(p)) '«${p.titulo}»'];
    final ocupado = _tarea != null;

    Widget contenido;
    if (perfil == null) {
      contenido = const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()));
    } else if (perfil.acepta3d == null) {
      contenido = _AvisoPrivacidad(aceptando: _aceptando, alAceptar: _aceptar);
    } else if (perfil.fotoCuerpo == null) {
      contenido = const Vacio(
        icono: Icons.accessibility_new,
        titulo: 'Falta tu foto de cuerpo completo',
        texto: 'Súbela en la pestaña Perfil: de frente, con ropa ajustada, buena luz y fondo liso. Con ella la IA te viste.',
      );
    } else if (capas.isEmpty) {
      contenido = const Vacio(
        icono: Icons.checkroom,
        titulo: 'Este conjunto no tiene ropa para vestir',
        texto: '«Pruébamelo» viste camisas, blusas, pantalones, faldas, vestidos y abrigos. Agrega alguna al conjunto o elige otro.',
      );
    } else {
      final paso1 = _Panel(
        numero: 1,
        titulo: 'Pruébamelo',
        vista: _tarea == 'prueba'
            ? Generando(texto: 'Vistiéndote con $vestibles…')
            : conjunto.pruebaFoto != null
                ? FotoPrivada(conjunto.pruebaFoto!, ajuste: BoxFit.contain)
                : Column(children: [
                    Expanded(child: CollageConjunto(conjunto: conjunto)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Text('Una foto realista tuya con $vestibles.', textAlign: TextAlign.center),
                    ),
                  ]),
        boton: FilledButton.icon(
          onPressed: ocupado ? null : () => _generar('prueba'),
          icon: Icon(conjunto.pruebaFoto == null ? Icons.auto_awesome : Icons.refresh),
          label: Text(conjunto.pruebaFoto == null ? 'Pruébamelo' : 'Generar de nuevo'),
        ),
      );
      final paso2 = _Panel(
        numero: 2,
        titulo: 'Verme en 3D',
        vista: _tarea == 'figura'
            ? const Generando(texto: 'Creando tu figura 3D…')
            : conjunto.modelo3d != null
                ? Padding(padding: const EdgeInsets.all(8), child: Visor3D(conjunto.modelo3d!, descripcion: 'Figura 3D con ${conjunto.nombre}'))
                : Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.view_in_ar, size: 48, color: t.colorScheme.primary.withValues(alpha: conjunto.pruebaFoto == null ? .4 : 1)),
                        const SizedBox(height: 12),
                        Text(
                          conjunto.pruebaFoto == null
                              ? 'Primero genera «Pruébamelo».'
                              : 'Convierte la foto en una figura que puedes girar 360°. La espalda la imagina la IA.',
                          textAlign: TextAlign.center,
                          style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
                        ),
                      ]),
                    ),
                  ),
        boton: FilledButton.tonalIcon(
          onPressed: ocupado || conjunto.pruebaFoto == null ? null : () => _generar('figura'),
          icon: Icon(conjunto.modelo3d == null ? Icons.view_in_ar : Icons.refresh),
          label: Text(conjunto.modelo3d == null ? 'Verme en 3D' : 'Generar de nuevo'),
        ),
      );
      contenido = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        LayoutBuilder(
          builder: (context, caja) => caja.maxWidth >= 720
              ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: paso1),
                  const SizedBox(width: 16),
                  Expanded(child: paso2),
                ])
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [paso1, const SizedBox(height: 16), paso2]),
        ),
        const SizedBox(height: 12),
        Text(
          'Se intenta vestir $vestibles.${sinVestir.isEmpty ? '' : ' ${_lista(sinVestir)} aún no se pueden vestir con IA gratuita: se ven como en tu foto.'}',
          textAlign: TextAlign.center,
          style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        const _ConsejosFoto(),
      ]);
    }

    return Scaffold(
      appBar: AppBar(title: Text(conjunto.nombre, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const MedidorGpu(),
              const SizedBox(height: 16),
              contenido,
            ]),
          ),
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.numero, required this.titulo, required this.vista, required this.boton});
  final int numero;
  final String titulo;
  final Widget vista;
  final Widget boton;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        CircleAvatar(
          radius: 13,
          backgroundColor: t.colorScheme.primary,
          child: Text('$numero', style: t.textTheme.labelLarge?.copyWith(color: t.colorScheme.onPrimary)),
        ),
        const SizedBox(width: 8),
        Text(titulo, style: t.textTheme.titleMedium),
      ]),
      const SizedBox(height: 8),
      // 3:4 es la proporción de la foto de prueba; en pantallas bajas se limita la altura.
      ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .7),
        child: AspectRatio(aspectRatio: 3 / 4, child: Card(clipBehavior: Clip.antiAlias, margin: EdgeInsets.zero, child: vista)),
      ),
      const SizedBox(height: 12),
      boton,
    ]);
  }
}

class _AvisoPrivacidad extends StatelessWidget {
  const _AvisoPrivacidad({required this.aceptando, required this.alAceptar});
  final bool aceptando;
  final VoidCallback alAceptar;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    Widget punto(IconData i, String texto) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(i, size: 20, color: t.colorScheme.primary),
            const SizedBox(width: 10),
            Expanded(child: Text(texto)),
          ]),
        );
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Antes de probarte la ropa', style: t.textTheme.titleLarge),
          const SizedBox(height: 16),
          punto(Icons.cloud_upload_outlined,
              'Tu foto de cuerpo completo y la de la prenda se envían a Hugging Face, un servicio externo y gratuito de IA, sólo para generar la imagen.'),
          punto(Icons.lock_outline, 'El resultado se guarda únicamente en tu armario privado; nadie más lo ve.'),
          punto(Icons.delete_outline, 'Puedes borrarlo cuando quieras eliminando el conjunto.'),
          punto(Icons.info_outline, 'Es una simulación hecha por IA: puede cambiar detalles de tu cara o de la prenda.'),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: aceptando ? null : alAceptar,
            icon: aceptando ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.check),
            label: const Text('Acepto, continuar'),
          ),
        ]),
      ),
    );
  }
}

/// Lo que más influye en la calidad: la foto de cuerpo.
class _ConsejosFoto extends StatelessWidget {
  const _ConsejosFoto();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    Widget consejo(IconData i, String texto) => Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, size: 18, color: t.colorScheme.primary),
          const SizedBox(width: 6),
          Flexible(child: Text(texto, style: t.textTheme.bodySmall)),
        ]);
    return Card(
      margin: EdgeInsets.zero,
      color: t.colorScheme.secondaryContainer.withValues(alpha: .5),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Para un mejor resultado (sobre todo en 3D)', style: t.textTheme.titleSmall),
          const SizedBox(height: 4),
          Text('Cambia tu foto de cuerpo en Perfil siguiendo esto:', style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 10),
          Wrap(spacing: 18, runSpacing: 8, children: [
            consejo(Icons.accessibility_new, 'De la cabeza a los pies'),
            consejo(Icons.wallpaper, 'Fondo liso (una pared)'),
            consejo(Icons.wb_sunny_outlined, 'Buena luz, de día'),
            consejo(Icons.straighten, 'Cámara a la altura del pecho'),
            consejo(Icons.back_hand_outlined, 'Brazos un poco separados'),
          ]),
        ]),
      ),
    );
  }
}
