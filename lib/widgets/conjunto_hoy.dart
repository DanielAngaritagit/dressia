import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../estado.dart';
import '../modelos.dart';
import '../servicios/ia.dart';
import '../servicios/repositorio.dart';
import '../tema.dart';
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

  String get _clave {
    String uid;
    try {
      uid = Repositorio.instancia.uid;
    } catch (_) {
      uid = 'demo'; // sin sesión (vitrina de diseño)
    }
    return 'conjunto_hoy_$uid';
  }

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
        Expanded(child: Text(_error!, style: const TextStyle(color: Paleta.suave))),
        TextButton(onPressed: _pedir, child: const Text('Reintentar')),
      ]);
    } else if (!vigente || _pensando) {
      contenido = const SizedBox(
        height: 120,
        child: Row(children: [
          SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5)),
          SizedBox(width: 14),
          Expanded(child: Text('Armando tu look de hoy…', style: TextStyle(color: Paleta.texto))),
        ]),
      );
    } else {
      contenido = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 112,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, p) in prendas.take(4).indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: Tooltip(
                  message: p.titulo,
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: Paleta.realceAlto, borderRadius: BorderRadius.circular(20)),
                    child: FotoPrivada(p.fotoMiniatura),
                  ),
                ),
              ),
            ],
          ]),
        ),
        const SizedBox(height: 12),
        Text(c.nombre, style: t.textTheme.titleMedium?.copyWith(color: Paleta.texto)),
        if ((c.explicacion ?? '').isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(c.explicacion!, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Paleta.suave, fontSize: 13)),
          ),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: _usado
                ? Container(
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: Paleta.realceAlto, borderRadius: BorderRadius.circular(24)),
                    child: const Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.check_rounded, size: 20, color: Paleta.durazno),
                      SizedBox(width: 8),
                      Text('Te lo pusiste hoy', style: TextStyle(fontWeight: FontWeight.w600, color: Paleta.texto)),
                    ]),
                  )
                : FilledButton(onPressed: _meLoPongo, child: const Text('Me lo pongo')),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            tooltip: 'Verme con este look',
            style: IconButton.styleFrom(backgroundColor: Paleta.realceAlto, foregroundColor: Paleta.texto, minimumSize: const Size(48, 48)),
            onPressed: () => abrirVerme(context, c),
            icon: const Icon(Icons.person_outline_rounded),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            tooltip: 'Otro look',
            style: IconButton.styleFrom(backgroundColor: Paleta.realceAlto, foregroundColor: Paleta.texto, minimumSize: const Size(48, 48)),
            onPressed: _pedir,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ]),
      ]);
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 12, 8, 18),
      decoration: BoxDecoration(color: Paleta.realce, borderRadius: BorderRadius.circular(28)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Text('LOOK DE HOY', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1, color: Paleta.durazno)),
          const SizedBox(width: 10),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: _clima == null
                  ? null
                  : Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: Paleta.realceAlto, borderRadius: BorderRadius.circular(20)),
                      child: Text(_clima!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Color(0xFFE4D6F2))),
                    ),
            ),
          ),
          IconButton(
            tooltip: 'Ocultar por hoy',
            icon: const Icon(Icons.close_rounded, size: 20, color: Paleta.suave),
            onPressed: _ocultar,
          ),
        ]),
        Padding(padding: const EdgeInsets.only(right: 10, top: 4), child: contenido),
      ]),
    );
  }
}
