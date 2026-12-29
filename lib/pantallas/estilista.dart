import 'package:flutter/material.dart';

import '../estado.dart';
import '../modelos.dart';
import '../servicios/ia.dart';
import '../servicios/repositorio.dart';
import '../widgets/comunes.dart';

const _sugerencias = [
  '¿Qué me pongo hoy?',
  'Ideas para una cita',
  'Voy a una boda de día, ¿qué uso?',
  '¿Con qué combino mi prenda favorita?',
  '¿Qué colores me favorecen?',
  '¿Qué prenda me falta en el armario?',
];

/// Chat con el estilista: preguntas libres respondidas con las prendas del propio armario.
class PantallaEstilista extends StatefulWidget {
  const PantallaEstilista({super.key, this.titulo});

  /// Lo que va en la barra superior (en el inicio: el selector Ideas/Chat).
  final Widget? titulo;

  @override
  State<PantallaEstilista> createState() => _PantallaEstilistaState();
}

class _PantallaEstilistaState extends State<PantallaEstilista> {
  final _mensajes = <MensajeChat>[];
  final _texto = TextEditingController();
  final _scroll = ScrollController();
  final _guardados = <MensajeChat>{};
  bool _pensando = false;

  @override
  void dispose() {
    _texto.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _enviar([String? sugerencia]) async {
    final texto = (sugerencia ?? _texto.text).trim();
    if (texto.isEmpty || _pensando) return;
    setState(() {
      _mensajes.add(MensajeChat(texto: texto, deUsuario: true));
      _pensando = true;
      _texto.clear();
    });
    _bajar();
    try {
      final r = await ServicioIA.instancia.estilista(_mensajes);
      if (!mounted) return;
      setState(() => _mensajes.add(MensajeChat(texto: r.texto, deUsuario: false, prendas: r.prendas, conjunto: r.conjunto)));
    } catch (e) {
      if (!mounted) return;
      // Se quita la pregunta para que pueda reenviarla tal cual.
      setState(() {
        _mensajes.removeLast();
        _texto.text = texto;
      });
      avisar(context, e is ErrorIA ? e.mensaje : 'No se pudo enviar. ${causaError(e)}', error: true);
    } finally {
      if (mounted) setState(() => _pensando = false);
      _bajar();
    }
  }

  void _bajar() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
        }
      });

  Future<void> _guardar(MensajeChat m) async {
    try {
      await Repositorio.instancia.guardarConjunto(m.conjunto!);
      setState(() => _guardados.add(m));
      if (mounted) avisar(context, '«${m.conjunto!.nombre}» guardado en tus conjuntos.');
    } catch (_) {
      if (mounted) avisar(context, 'No se pudo guardar el conjunto.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: widget.titulo ?? const Text('Tu estilista'),
        actions: [
          if (_mensajes.isNotEmpty)
            IconButton(
              tooltip: 'Nueva conversación',
              icon: const Icon(Icons.add_comment_outlined),
              onPressed: _pensando ? null : () => setState(() => _mensajes.clear()),
            ),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: _mensajes.isEmpty
              ? _Bienvenida(alElegir: _enviar)
              : ListView.builder(
                  controller: _scroll,
                  // En pantallas anchas la conversación queda centrada a un ancho cómodo de lectura.
                  padding: EdgeInsets.fromLTRB(12 + _margen(context), 12, 12 + _margen(context), 4),
                  itemCount: _mensajes.length + (_pensando ? 1 : 0),
                  itemBuilder: (context, i) {
                    if (i == _mensajes.length) return const _Escribiendo();
                    final m = _mensajes[i];
                    return _Burbuja(
                      mensaje: m,
                      guardado: _guardados.contains(m),
                      alGuardar: m.conjunto == null ? null : () => _guardar(m),
                    );
                  },
                ),
        ),
        Material(
          color: t.colorScheme.surfaceContainer,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: Row(children: [
                    Expanded(
                      child: TextField(
                        controller: _texto,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: 800,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _enviar(),
                        decoration: const InputDecoration(hintText: 'Pregúntale a tu estilista…', isDense: true, counterText: ''),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      tooltip: 'Enviar',
                      onPressed: _pensando ? null : _enviar,
                      icon: const Icon(Icons.send_rounded),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

double _margen(BuildContext context) => ((MediaQuery.sizeOf(context).width - 820) / 2).clamp(0, double.infinity);

class _Bienvenida extends StatelessWidget {
  const _Bienvenida({required this.alElegir});
  final void Function(String) alElegir;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            CircleAvatar(radius: 32, backgroundColor: t.colorScheme.primaryContainer, child: Icon(Icons.forum_outlined, size: 32, color: t.colorScheme.onPrimaryContainer)),
            const SizedBox(height: 16),
            Text('Pregúntame lo que quieras', style: t.textTheme.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(
              'Conozco tu armario, tu perfil y el clima de hoy. Te respondo con tus propias prendas.',
              style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
              for (final s in _sugerencias) ActionChip(label: Text(s), onPressed: () => alElegir(s)),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _Burbuja extends StatelessWidget {
  const _Burbuja({required this.mensaje, required this.guardado, this.alGuardar});
  final MensajeChat mensaje;
  final bool guardado;
  final VoidCallback? alGuardar;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final usuario = mensaje.deUsuario;
    final prendas = mensaje.prendas.map(Armario.de(context).prendaPorId).whereType<Prenda>().toList();
    return Align(
      alignment: usuario ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: (MediaQuery.sizeOf(context).width * .85).clamp(0, 620)),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: usuario ? t.colorScheme.primaryContainer : t.colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(usuario ? 18 : 4),
              bottomRight: Radius.circular(usuario ? 4 : 18),
            ),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SelectableText(
              mensaje.texto,
              style: t.textTheme.bodyMedium?.copyWith(color: usuario ? t.colorScheme.onPrimaryContainer : t.colorScheme.onSurface),
            ),
            if (prendas.isNotEmpty) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 92,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: prendas.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => Tooltip(
                    message: prendas[i].titulo,
                    child: Container(
                      width: 76,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(color: t.colorScheme.surface, borderRadius: BorderRadius.circular(12)),
                      child: Column(children: [
                        Expanded(child: FotoPrivada(prendas[i].fotoMiniatura)),
                        Text(prendas[i].titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.textTheme.labelSmall),
                      ]),
                    ),
                  ),
                ),
              ),
            ],
            if (alGuardar != null) ...[
              const SizedBox(height: 8),
              guardado
                  ? Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.check_circle, size: 18, color: t.colorScheme.primary),
                      const SizedBox(width: 6),
                      Text('Guardado en tus conjuntos', style: t.textTheme.labelMedium),
                    ])
                  : FilledButton.tonalIcon(
                      onPressed: alGuardar,
                      icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                      label: Text('Guardar «${mensaje.conjunto!.nombre}»'),
                    ),
            ],
          ]),
        ),
      ),
    );
  }
}

class _Escribiendo extends StatelessWidget {
  const _Escribiendo();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: t.colorScheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(18)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 10),
          Text('Revisando tu armario…', style: t.textTheme.bodySmall),
        ]),
      ),
    );
  }
}
