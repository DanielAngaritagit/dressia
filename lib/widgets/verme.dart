import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../estado.dart';
import '../modelos.dart';
import '../servicios/imagenes.dart';
import '../servicios/instruccion.dart';
import '../servicios/repositorio.dart';
import 'comunes.dart';

/// Abre «Verme con este conjunto»: arma la instrucción y las fotos para pedirle la imagen a Gemini, ChatGPT, etc.
/// y permite subir la imagen resultante. Devuelve la ruta de la imagen subida (o null si no se subió).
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
  String? _nueva; // subida en esta pantalla
  bool _compartiendo = false, _subiendo = false;

  Future<void> _copiar(String texto, {bool avisarlo = true}) async {
    await Clipboard.setData(ClipboardData(text: texto));
    if (avisarlo && mounted) avisar(context, 'Instrucción copiada.');
  }

  /// Comparte tu foto + las de las prendas + la instrucción (en la web, si no se puede, las descarga).
  Future<void> _compartir(Perfil perfil, List<Prenda> prendas, String texto, Rect? origen) async {
    setState(() => _compartiendo = true);
    final repo = Repositorio.instancia;
    String etapa = 'copiar la instrucción';
    try {
      // Algunas apps ignoran el texto cuando llegan fotos: se deja copiado para pegarlo.
      await _copiar(texto, avisarlo: false);
      etapa = 'descargar las fotos';
      // Mismo orden que la instrucción: tú, y por prenda su foto principal y luego las extra.
      final rutas = [perfil.fotoCuerpo!, for (final p in prendas) ...[p.fotoVisible, ...p.fotosExtra]];
      final bytes = await Future.wait(rutas.map(repo.bajarFoto));
      etapa = 'abrir el menú de compartir';
      // Los nombres van aparte: en Android, XFile.fromData ignora `name` (devuelve '').
      final nombres = [
        for (var i = 0; i < rutas.length; i++) '${i + 1}-${i == 0 ? 'yo' : 'prenda'}.${rutas[i].endsWith('.png') ? 'png' : 'jpg'}',
      ];
      final archivos = [
        for (var i = 0; i < rutas.length; i++)
          XFile.fromData(bytes[i], name: nombres[i], mimeType: rutas[i].endsWith('.png') ? 'image/png' : 'image/jpeg'),
      ];
      final r = await SharePlus.instance.share(ShareParams(
        text: texto,
        files: archivos,
        fileNameOverrides: nombres,
        mailToFallbackEnabled: false,
        sharePositionOrigin: origen,
      ));
      if (!mounted) return;
      if (r.status != ShareResultStatus.dismissed) {
        avisar(context, kIsWeb && r.status == ShareResultStatus.unavailable
            ? 'Fotos descargadas e instrucción copiada. Adjúntalas en Gemini o ChatGPT y pega el texto.'
            : 'Listo. Si la instrucción no aparece en el chat, pégala: ya está copiada.');
      }
    } catch (e) {
      debugPrint('Compartir ($etapa): $e');
      if (!mounted) return;
      final detalle = e.toString();
      avisar(
        context,
        'No se pudo $etapa. Detalle: ${detalle.length > 160 ? '${detalle.substring(0, 160)}…' : detalle}',
        error: true,
      );
      // Respaldo: al menos la instrucción, para pegarla con fotos adjuntadas a mano.
      if (etapa == 'abrir el menú de compartir') {
        try {
          await SharePlus.instance.share(ShareParams(text: texto, sharePositionOrigin: origen));
        } catch (_) {}
      }
    } finally {
      if (mounted) setState(() => _compartiendo = false);
    }
  }

  Future<void> _abrir(String url) async {
    if (!await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication) && mounted) {
      avisar(context, 'No se pudo abrir el enlace.', error: true);
    }
  }

  /// Sube la imagen que te generó la otra IA y la asocia al conjunto.
  Future<void> _subir() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2048, maxHeight: 2048);
    if (x == null) return;
    setState(() => _subiendo = true);
    final repo = Repositorio.instancia;
    try {
      final jpeg = await Imagenes.jpeg(await x.readAsBytes(), lado: 1600);
      final ruta = await repo.subirFoto(jpeg, carpeta: 'pruebas', extension: 'jpg');
      final viejo = _imagen;
      final c = widget.conjunto;
      if (c.id != null) await repo.guardarConjunto(c..pruebaFoto = ruta);
      if (viejo != null) repo.borrarFoto(viejo).ignore();
      setState(() => _imagen = _nueva = ruta);
      if (mounted) avisar(context, 'Imagen guardada con el conjunto.');
    } catch (_) {
      if (mounted) avisar(context, 'No se pudo subir la imagen.', error: true);
    } finally {
      if (mounted) setState(() => _subiendo = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final datos = Armario.de(context);
    final perfil = datos.perfil;
    final prendas = ordenarParaFoto(datos.prendasDe(widget.conjunto));
    final texto = instruccionImagen(prendas);
    final totalFotos = 1 + prendas.fold<int>(0, (s, p) => s + 1 + p.fotosExtra.length);
    final t = Theme.of(context);
    final ocupado = _compartiendo || _subiendo;

    Widget cuerpo;
    if (perfil == null) {
      cuerpo = const Center(child: CircularProgressIndicator());
    } else if (perfil.fotoCuerpo == null) {
      cuerpo = const Vacio(
        icono: Icons.accessibility_new,
        titulo: 'Falta tu foto de cuerpo completo',
        texto: 'Súbela en la pestaña Perfil: de la cabeza a los pies, de frente, con buena luz. La IA la usa para vestirte.',
      );
    } else {
      final vista = AspectRatio(
        aspectRatio: 3 / 4,
        child: Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: _subiendo
              ? const Center(child: CircularProgressIndicator())
              : _imagen != null
                  ? InteractiveViewer(maxScale: 4, child: FotoPrivada(_imagen!, ajuste: BoxFit.contain))
                  : CollageConjunto(conjunto: widget.conjunto),
        ),
      );

      final controles = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.conjunto.nombre, style: t.textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(
          'Pídele la foto a Gemini, ChatGPT u otra IA: te damos tus fotos y la instrucción lista.',
          style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        _Paso(numero: 1, titulo: 'Envía las fotos y la instrucción', children: [
          Builder(
            builder: (b) => FilledButton.icon(
              onPressed: ocupado
                  ? null
                  : () {
                      final caja = b.findRenderObject() as RenderBox?;
                      final origen = caja == null ? null : caja.localToGlobal(Offset.zero) & caja.size;
                      _compartir(perfil, prendas, texto, origen);
                    },
              icon: _compartiendo
                  ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : Icon(kIsWeb ? Icons.download : Icons.share),
              label: Text(kIsWeb ? 'Compartir o descargar $totalFotos fotos' : 'Compartir $totalFotos fotos'),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Elige Gemini o ChatGPT en el menú. La instrucción queda copiada: si no aparece en el chat, pégala.',
            style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
              onPressed: () => _abrir('https://gemini.google.com/app'),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text('Abrir Gemini'),
            ),
            OutlinedButton.icon(
              onPressed: () => _abrir('https://chatgpt.com/'),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text('Abrir ChatGPT'),
            ),
          ]),
          const SizedBox(height: 12),
          _Instruccion(texto: texto, alCopiar: () => _copiar(texto)),
        ]),
        const SizedBox(height: 12),
        _Paso(numero: 2, titulo: 'Guarda la imagen aquí (opcional)', children: [
          Text(
            'Descarga la foto que te hizo la IA y súbela: queda con este conjunto en tu armario privado.',
            style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: ocupado ? null : _subir,
            icon: const Icon(Icons.add_photo_alternate_outlined),
            label: Text(_imagen == null ? 'Subir la imagen' : 'Cambiar la imagen'),
          ),
        ]),
        const SizedBox(height: 12),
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
                      Expanded(flex: 5, child: controles),
                    ])
                  : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      ConstrainedBox(constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .5), child: vista),
                      const SizedBox(height: 16),
                      controles,
                    ]),
            ),
          ),
        ),
      );
    }

    return PopScope(
      canPop: !_subiendo,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Verme con este conjunto'),
          leading: IconButton(
            tooltip: 'Cerrar',
            icon: const Icon(Icons.close),
            onPressed: _subiendo ? null : () => Navigator.of(context).pop(_nueva),
          ),
        ),
        body: cuerpo,
      ),
    );
  }
}

class _Paso extends StatelessWidget {
  const _Paso({required this.numero, required this.titulo, required this.children});
  final int numero;
  final String titulo;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            CircleAvatar(
              radius: 12,
              backgroundColor: t.colorScheme.primary,
              child: Text('$numero', style: t.textTheme.labelMedium?.copyWith(color: t.colorScheme.onPrimary)),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(titulo, style: t.textTheme.titleSmall)),
          ]),
          const SizedBox(height: 10),
          ...children,
        ]),
      ),
    );
  }
}

class _Instruccion extends StatelessWidget {
  const _Instruccion({required this.texto, required this.alCopiar});
  final String texto;
  final VoidCallback alCopiar;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Theme(
      data: t.copyWith(dividerColor: Colors.transparent),
      child: Material(
        color: t.colorScheme.surfaceContainerHighest.withValues(alpha: .5),
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          title: Text('Ver instrucción', style: t.textTheme.labelLarge),
          trailing: IconButton(tooltip: 'Copiar instrucción', icon: const Icon(Icons.copy), onPressed: alCopiar),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: SingleChildScrollView(child: SelectableText(texto, style: t.textTheme.bodySmall)),
            ),
          ],
        ),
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
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
          Text('Para que salga mejor', style: t.textTheme.titleSmall),
          consejo(Icons.accessibility_new, 'Foto de cuerpo de la cabeza a los pies, de frente y con luz de día'),
          consejo(Icons.checkroom, 'Prendas fotografiadas solas y con el fondo quitado'),
          consejo(Icons.refresh, 'Si cambia tu cara o falta una prenda, respóndele: «mantén mi cara igual y agrega …»'),
          consejo(Icons.privacy_tip_outlined, 'Tus fotos van al servicio que elijas y se rigen por sus condiciones'),
        ]),
      ),
    );
  }
}
