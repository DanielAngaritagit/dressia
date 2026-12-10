import 'package:flutter/material.dart';

import '../estado.dart';
import '../modelos.dart';
import '../servicios/ia.dart';
import '../servicios/repositorio.dart';
import 'comunes.dart';

/// Abre «Verme con este conjunto». Devuelve la ruta de la imagen generada (o null si no se generó).
/// Si el conjunto ya está guardado (tiene id), la imagen queda asociada a él en el servidor.
Future<String?> abrirVerme(BuildContext context, Conjunto conjunto) {
  final datos = Armario.de(context);
  return Navigator.of(context).push<String>(MaterialPageRoute(
    fullscreenDialog: true,
    // La página nueva queda fuera del árbol de Inicio: se le pasa el mismo estado en vivo.
    builder: (_) => Armario(datos: datos, child: _PantallaVerme(conjunto: conjunto)),
  ));
}

class _PantallaVerme extends StatefulWidget {
  const _PantallaVerme({required this.conjunto});
  final Conjunto conjunto;

  @override
  State<_PantallaVerme> createState() => _PantallaVermeState();
}

class _PantallaVermeState extends State<_PantallaVerme> {
  late String? _imagen = widget.conjunto.pruebaFoto;
  String? _nueva; // generada en esta pantalla
  bool _generando = false, _aceptando = false;

  Future<void> _generar() async {
    setState(() => _generando = true);
    try {
      final viejo = _imagen;
      final ruta = await ServicioIA.instancia.verme(widget.conjunto.prendas, conjuntoId: widget.conjunto.id);
      // En propuestas sin guardar, la imagen anterior ya no sirve (en conjuntos guardados la borra el servidor).
      if (widget.conjunto.id == null && viejo != null) Repositorio.instancia.borrarFoto(viejo).ignore();
      setState(() => _imagen = _nueva = ruta);
    } on ErrorIA catch (e) {
      if (mounted) avisar(context, e.mensaje, error: true);
    } finally {
      if (mounted) setState(() => _generando = false);
    }
  }

  Future<void> _aceptar() async {
    setState(() => _aceptando = true);
    try {
      await Repositorio.instancia.aceptarImagen();
    } catch (_) {
      if (mounted) avisar(context, 'No se pudo guardar. Revisa tu conexión.', error: true);
    } finally {
      if (mounted) setState(() => _aceptando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final datos = Armario.de(context);
    final perfil = datos.perfil;
    final prendas = datos.prendasDe(widget.conjunto);
    final t = Theme.of(context);

    Widget cuerpo;
    if (perfil == null) {
      cuerpo = const Center(child: CircularProgressIndicator());
    } else if (perfil.aceptaImagen == null) {
      cuerpo = _AvisoPrivacidad(aceptando: _aceptando, alAceptar: _aceptar);
    } else if (perfil.fotoCuerpo == null) {
      cuerpo = const Vacio(
        icono: Icons.accessibility_new,
        titulo: 'Falta tu foto de cuerpo completo',
        texto: 'Súbela en la pestaña Perfil: de la cabeza a los pies, de frente, con buena luz. Con ella la IA te viste.',
      );
    } else {
      final vista = AspectRatio(
        aspectRatio: 3 / 4,
        child: Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: _generando
              ? const _Generando()
              : _imagen != null
                  ? InteractiveViewer(maxScale: 4, child: FotoPrivada(_imagen!, ajuste: BoxFit.contain))
                  : Column(children: [
                      Expanded(child: CollageConjunto(conjunto: widget.conjunto)),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: Text('La IA te mostrará con estas ${prendas.length} prendas puestas.', textAlign: TextAlign.center),
                      ),
                    ]),
        ),
      );
      final controles = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.conjunto.nombre, style: t.textTheme.titleLarge),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final p in prendas)
            Chip(
              avatar: SizedBox.square(dimension: 24, child: FotoPrivada(p.fotoVisible)),
              label: Text(p.titulo),
              visualDensity: VisualDensity.compact,
            ),
        ]),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _generando ? null : _generar,
          icon: Icon(_imagen == null ? Icons.auto_awesome : Icons.refresh),
          label: Text(_imagen == null ? 'Generar mi imagen' : 'Generar de nuevo'),
        ),
        const SizedBox(height: 8),
        Text(
          'Tarda 1–2 minutos. Usa la cuota gratuita del día, compartida por todos (unas 5 imágenes diarias).',
          style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        const _Consejos(),
      ]);
      cuerpo = LayoutBuilder(
        builder: (context, c) => SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: c.maxWidth >= 760
                  ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(flex: 5, child: vista),
                      const SizedBox(width: 24),
                      Expanded(flex: 4, child: controles),
                    ])
                  : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      ConstrainedBox(constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .65), child: vista),
                      const SizedBox(height: 16),
                      controles,
                    ]),
            ),
          ),
        ),
      );
    }

    return PopScope(
      canPop: !_generando,
      onPopInvokedWithResult: (salio, _) {
        if (!salio && _generando) avisar(context, 'Espera a que termine la imagen.');
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Verme con este conjunto'),
          leading: IconButton(
            tooltip: 'Cerrar',
            icon: const Icon(Icons.close),
            onPressed: _generando ? null : () => Navigator.of(context).pop(_nueva),
          ),
        ),
        body: cuerpo,
      ),
    );
  }
}

class _Generando extends StatelessWidget {
  const _Generando();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text('Vistiéndote con todo el conjunto…', style: t.textTheme.titleSmall, textAlign: TextAlign.center),
          const SizedBox(height: 4),
          StreamBuilder<int>(
            stream: Stream.periodic(const Duration(seconds: 1), (i) => i + 1),
            builder: (context, s) => Text(
              '${s.data ?? 0} s · suele tardar entre 1 y 2 minutos',
              style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Consejos extends StatelessWidget {
  const _Consejos();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    Widget consejo(IconData i, String texto) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(children: [
            Icon(i, size: 18, color: t.colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(texto, style: t.textTheme.bodySmall)),
          ]),
        );
    return Card(
      margin: EdgeInsets.zero,
      color: t.colorScheme.secondaryContainer.withValues(alpha: .5),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Para que se parezca más a ti', style: t.textTheme.titleSmall),
          consejo(Icons.accessibility_new, 'Foto de cuerpo de la cabeza a los pies'),
          consejo(Icons.wb_sunny_outlined, 'Luz de día y fondo liso'),
          consejo(Icons.face_outlined, 'Cara visible y de frente'),
          consejo(Icons.checkroom, 'Prendas fotografiadas solas y con el fondo quitado'),
        ]),
      ),
    );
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
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Antes de generar tu imagen', style: t.textTheme.titleLarge),
                const SizedBox(height: 16),
                punto(Icons.cloud_upload_outlined,
                    'Tu foto de cuerpo completo y las fotos de las prendas se envían a Hugging Face, un servicio externo y gratuito de IA, sólo para generar la imagen.'),
                punto(Icons.lock_outline, 'El resultado se guarda únicamente en tu armario privado; nadie más lo ve.'),
                punto(Icons.delete_outline, 'Se borra cuando eliminas el conjunto o descartas la propuesta.'),
                punto(Icons.info_outline, 'Es una simulación hecha por IA: puede cambiar detalles de tu cara o de las prendas.'),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: aceptando ? null : alAceptar,
                  icon: aceptando ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.check),
                  label: const Text('Acepto, continuar'),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
