import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../estado.dart';
import '../modelos.dart';
import '../servicios/ia.dart';
import '../servicios/repositorio.dart';
import '../widgets/comunes.dart';
import 'me_sirve.dart';

/// Abre «Lo que me falta» con el estado del armario disponible.
Future<void> abrirLoQueFalta(BuildContext context) {
  final datos = Armario.de(context);
  return Navigator.of(context).push(MaterialPageRoute(builder: (_) => Armario(datos: datos, child: const PantallaLoQueFalta())));
}

/// Qué piezas abrirían más combinaciones con tu ropa y qué te sobra.
/// El análisis se guarda en el dispositivo: sólo se vuelve a pedir a la IA al tocar «Actualizar».
class PantallaLoQueFalta extends StatefulWidget {
  const PantallaLoQueFalta({super.key});

  @override
  State<PantallaLoQueFalta> createState() => _PantallaLoQueFaltaState();
}

class _PantallaLoQueFaltaState extends State<PantallaLoQueFalta> {
  AnalisisArmario? _analisis;
  DateTime? _fecha;
  int? _prendasAlAnalizar;
  bool _cargado = false, _analizando = false;

  String get _clave => 'lo_que_falta_${Repositorio.instancia.uid}';

  @override
  void initState() {
    super.initState();
    _leer();
  }

  Future<void> _leer() async {
    final prefs = await SharedPreferences.getInstance();
    final texto = prefs.getString(_clave);
    if (texto != null) {
      try {
        final m = jsonDecode(texto) as Map<String, dynamic>;
        _analisis = AnalisisArmario.desdeMapa(Map<String, dynamic>.from(m['datos'] as Map));
        _fecha = DateTime.tryParse(m['fecha'] as String? ?? '');
        _prendasAlAnalizar = (m['prendas'] as num?)?.toInt();
      } catch (_) {}
    }
    if (mounted) setState(() => _cargado = true);
  }

  Future<void> _analizar() async {
    final total = Armario.de(context).prendas.length;
    setState(() => _analizando = true);
    try {
      final datos = await ServicioIA.instancia.loQueFalta();
      final ahora = DateTime.now();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_clave, jsonEncode({'fecha': ahora.toIso8601String(), 'prendas': total, 'datos': datos}));
      if (!mounted) return;
      setState(() {
        _analisis = AnalisisArmario.desdeMapa(datos);
        _fecha = ahora;
        _prendasAlAnalizar = total;
      });
    } on ErrorIA catch (e) {
      if (mounted) avisar(context, e.mensaje, error: true);
    } catch (_) {
      if (mounted) avisar(context, 'No se pudo analizar. Revisa tu conexión.', error: true);
    } finally {
      if (mounted) setState(() => _analizando = false);
    }
  }

  Future<void> _buscar(String texto) async {
    final url = Uri.https('www.google.com', '/search', {'q': texto, 'tbm': 'shop'});
    if (!await launchUrl(url, mode: LaunchMode.externalApplication) && mounted) {
      avisar(context, 'No se pudo abrir el navegador.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final datos = Armario.de(context);
    final t = Theme.of(context);
    final a = _analisis;
    List<Prenda> prendas(List<String> ids) => ids.map(datos.prendaPorId).whereType<Prenda>().toList();

    Widget miniaturas(List<Prenda> lista) => SizedBox(
          height: 56,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final p in lista)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Tooltip(
                  message: p.titulo,
                  child: Container(
                    width: 56,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(color: t.colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(10)),
                    child: FotoPrivada(p.fotoMiniatura),
                  ),
                ),
              ),
          ]),
        );

    Widget cuerpo;
    if (!_cargado) {
      cuerpo = const Center(child: CircularProgressIndicator());
    } else if (a == null) {
      cuerpo = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.extension_outlined, size: 56, color: t.colorScheme.primary),
              const SizedBox(height: 12),
              Text('¿Qué le falta a tu armario?', style: t.textTheme.titleLarge, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(
                'Reviso todas tus prendas, tu estilo y tus colores, y te digo qué piezas te darían más combinaciones nuevas '
                '(y qué ya tienes de sobra, para no comprar más de lo mismo).',
                textAlign: TextAlign.center,
                style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _analizando ? null : _analizar,
                icon: _analizando
                    ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.insights_rounded),
                label: Text(_analizando ? 'Revisando tu armario…' : 'Analizar mi armario'),
              ),
            ]),
          ),
        ),
      );
    } else {
      final cambiado = _prendasAlAnalizar != null && _prendasAlAnalizar != datos.prendas.length;
      cuerpo = SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(
                  child: Text(
                    [
                      if (_fecha != null) 'Analizado ${haceCuanto(_fecha!)}',
                      if (_prendasAlAnalizar != null) 'con $_prendasAlAnalizar prendas',
                    ].join(' '),
                    style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
                  ),
                ),
                TextButton.icon(
                  onPressed: _analizando ? null : _analizar,
                  icon: _analizando
                      ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.refresh, size: 18),
                  label: const Text('Actualizar'),
                ),
              ]),
              if (cambiado)
                Text('Tu armario cambió desde este análisis: actualízalo para tenerlo en cuenta.',
                    style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.tertiary)),
              const SizedBox(height: 8),
              if (a.resumen.isNotEmpty) Text(a.resumen, style: t.textTheme.bodyLarge),
              if (a.fortalezas.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final f in a.fortalezas)
                    Chip(avatar: Icon(Icons.check, size: 18, color: t.colorScheme.primary), label: Text(f)),
                ]),
              ],
              const SizedBox(height: 20),
              Text('Lo que más te sumaría', style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              for (final (i, f) in a.faltan.indexed)
                Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundColor: t.colorScheme.primaryContainer,
                          child: Icon(f.categoria.icono, size: 18, color: t.colorScheme.onPrimaryContainer),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${i + 1}. ${f.nombre}', style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 4),
                            Wrap(spacing: 6, runSpacing: 4, children: [
                              _Etiqueta(
                                texto: const ['', 'Imprescindible', 'Muy útil', 'Buen extra'][f.prioridad.clamp(1, 3)],
                                fondo: f.prioridad == 1 ? t.colorScheme.primary : t.colorScheme.secondaryContainer,
                                color: f.prioridad == 1 ? t.colorScheme.onPrimary : t.colorScheme.onSecondaryContainer,
                              ),
                              for (final c in f.colores)
                                _Etiqueta(texto: c, fondo: t.colorScheme.surfaceContainerHighest, color: t.colorScheme.onSurface),
                            ]),
                          ]),
                        ),
                      ]),
                      if (f.porQue.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(f.porQue),
                      ],
                      if (f.combinaCon.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text('Combinaría con ${prendas(f.combinaCon).length} de tus prendas',
                            style: t.textTheme.labelLarge?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                        const SizedBox(height: 6),
                        miniaturas(prendas(f.combinaCon)),
                      ],
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, runSpacing: 4, children: [
                        TextButton.icon(
                          onPressed: () => _buscar(f.busqueda),
                          icon: const Icon(Icons.search, size: 18),
                          label: const Text('Buscar ideas'),
                        ),
                        TextButton.icon(
                          onPressed: () => abrirMeSirve(context),
                          icon: const Icon(Icons.shopping_bag_outlined, size: 18),
                          label: const Text('¿Encontraste una? ¿Te sirve?'),
                        ),
                      ]),
                    ]),
                  ),
                ),
              if (a.sobra.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('Lo que ya tienes de sobra', style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                for (final s in a.sobra)
                  Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    color: t.colorScheme.tertiaryContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Row(children: [
                          Icon(Icons.inventory_2_outlined, color: t.colorScheme.onTertiaryContainer),
                          const SizedBox(width: 10),
                          Expanded(child: Text(s.texto, style: TextStyle(color: t.colorScheme.onTertiaryContainer))),
                        ]),
                        if (prendas(s.prendas).isNotEmpty) ...[
                          const SizedBox(height: 8),
                          miniaturas(prendas(s.prendas)),
                        ],
                      ]),
                    ),
                  ),
              ],
              const SizedBox(height: 24),
            ]),
          ),
        ),
      );
    }

    return Scaffold(appBar: AppBar(title: const Text('Lo que me falta')), body: cuerpo);
  }
}

class _Etiqueta extends StatelessWidget {
  const _Etiqueta({required this.texto, required this.fondo, required this.color});
  final String texto;
  final Color fondo, color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(20)),
        child: Text(texto, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color)),
      );
}
