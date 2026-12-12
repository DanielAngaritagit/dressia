import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../estado.dart';
import '../modelos.dart';
import '../servicios/ia.dart';
import '../servicios/repositorio.dart';
import 'comunes.dart';
import 'verme.dart';
import '../pantallas/historial.dart';

/// «Tu conjunto de hoy»: una propuesta al día según el clima real de tu ciudad.
/// Se pide a la IA una sola vez al día y queda guardada en el dispositivo (cuida la cuota gratis).
class TarjetaConjuntoHoy extends StatefulWidget {
  const TarjetaConjuntoHoy({super.key});

  @override
  State<TarjetaConjuntoHoy> createState() => _TarjetaConjuntoHoyState();
}

class _TarjetaConjuntoHoyState extends State<TarjetaConjuntoHoy> {
  static const _ocasion = 'Día a día';
  Conjunto? _conjunto;
  String? _clima, _error;
  bool _cargado = false, _pensando = false, _usado = false, _oculto = false;

  String get _hoy {
    final d = DateTime.now();
    return '${d.year}-${d.month}-${d.day}';
  }

  String get _clave => 'conjunto_hoy_${Repositorio.instancia.uid}';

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
        if (m['fecha'] == _hoy) {
          _conjunto = Conjunto(
            nombre: m['nombre'] as String,
            prendas: List<String>.from(m['prendas'] as List),
            explicacion: m['explicacion'] as String?,
            ocasion: _ocasion,
            origen: 'ia',
          );
          _clima = m['clima'] as String?;
          _usado = m['usado'] == true;
          _oculto = m['oculto'] == true;
        }
      } catch (_) {}
    }
    if (mounted) setState(() => _cargado = true);
  }

  Future<void> _guardarLocal() async {
    final c = _conjunto;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _clave,
      jsonEncode({
        'fecha': _hoy,
        if (c != null) ...{'nombre': c.nombre, 'prendas': c.prendas, 'explicacion': c.explicacion},
        'clima': _clima,
        'usado': _usado,
        'oculto': _oculto,
      }),
    );
  }

  Future<void> _pedir() async {
    final perfil = Armario.de(context).perfil;
    setState(() {
      _pensando = true;
      _error = null;
    });
    try {
      final clima = (perfil?.ciudad?.isNotEmpty ?? false) ? 'auto' : 'templado';
      final r = await ServicioIA.instancia.sugerirConjuntos(ocasion: _ocasion, clima: clima, cantidad: 1);
      if (r.conjuntos.isEmpty) throw ErrorIA('La IA no encontró un conjunto con lo que tienes disponible hoy.');
      _conjunto = r.conjuntos.first..ocasion = _ocasion;
      _clima = r.clima;
      _usado = false;
      await _guardarLocal();
    } on ErrorIA catch (e) {
      _error = e.mensaje;
    } catch (_) {
      _error = 'No se pudo armar tu conjunto de hoy. Revisa tu conexión.';
    } finally {
      if (mounted) setState(() => _pensando = false);
    }
  }

  /// Primero se anota en el historial (el usuario puede cancelar); luego queda guardado en sus conjuntos.
  Future<void> _meLoPongo() async {
    final c = _conjunto!;
    if (!await registrarLook(context, prendas: c.prendas, nombre: c.nombre)) return;
    setState(() => _usado = true);
    await _guardarLocal();
    try {
      await Repositorio.instancia.guardarConjunto(Conjunto(
        nombre: c.nombre,
        prendas: c.prendas,
        explicacion: c.explicacion,
        ocasion: _ocasion,
        origen: 'ia',
        pruebaFoto: c.pruebaFoto,
      ));
    } catch (_) {
      if (mounted) avisar(context, 'Quedó en tu historial, pero no se pudo guardar en tus conjuntos.', error: true);
    }
  }

  Future<void> _ocultar() async {
    setState(() => _oculto = true);
    await _guardarLocal();
  }

  @override
  Widget build(BuildContext context) {
    final datos = Armario.de(context);
    final t = Theme.of(context);
    final disponibles = datos.prendas.where((p) => p.disponible).length;
    if (!_cargado || _oculto || !datos.cargado || datos.perfil == null || disponibles < 3) return const SizedBox.shrink();

    // Si alguna prenda del conjunto ya no está disponible (cesto, prestada, borrada), se pide otro.
    final c = _conjunto;
    final prendas = c == null ? <Prenda>[] : datos.prendasDe(c);
    final vigente = c != null && prendas.length == c.prendas.length && prendas.every((p) => p.disponible);
    if (!vigente && !_pensando && _error == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_pensando) _pedir();
      });
    }

    Widget contenido;
    if (_error != null) {
      contenido = Row(children: [
        Expanded(child: Text(_error!, style: TextStyle(color: t.colorScheme.onSurfaceVariant))),
        TextButton(onPressed: _pedir, child: const Text('Reintentar')),
      ]);
    } else if (!vigente || _pensando) {
      contenido = const Row(children: [
        SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
        SizedBox(width: 12),
        Expanded(child: Text('Armando tu conjunto de hoy…')),
      ]);
    } else {
      contenido = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 64,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: prendas.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) => Tooltip(
              message: prendas[i].titulo,
              child: Container(
                width: 64,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(color: t.colorScheme.surface, borderRadius: BorderRadius.circular(12)),
                child: FotoPrivada(prendas[i].fotoMiniatura),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(c.nombre, style: t.textTheme.titleSmall),
        if ((c.explicacion ?? '').isNotEmpty)
          Text(c.explicacion!, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.textTheme.bodySmall),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          _usado
              ? Chip(avatar: const Icon(Icons.check, size: 18), label: const Text('Te lo pusiste hoy'), visualDensity: VisualDensity.compact)
              : FilledButton.tonalIcon(onPressed: _meLoPongo, icon: const Icon(Icons.check), label: const Text('Me lo pongo')),
          TextButton.icon(onPressed: _pedir, icon: const Icon(Icons.refresh, size: 18), label: const Text('Otro')),
          TextButton.icon(
            onPressed: () => abrirVerme(context, c),
            icon: const Icon(Icons.person_outline, size: 18),
            label: const Text('Verme'),
          ),
        ]),
      ]);
    }

    return Card(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      color: t.colorScheme.primaryContainer.withValues(alpha: .55),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 4, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.wb_sunny_outlined, size: 20, color: t.colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: 'Tu conjunto de hoy', style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  if (_clima != null) TextSpan(text: ' · $_clima', style: t.textTheme.bodySmall),
                ]),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconButton(tooltip: 'Ocultar por hoy', icon: const Icon(Icons.close, size: 20), onPressed: _ocultar),
          ]),
          Padding(padding: const EdgeInsets.only(right: 12), child: contenido),
        ]),
      ),
    );
  }
}
