import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import '../estado.dart';
import '../modelos.dart';
import '../servicios/recordatorio.dart';
import '../servicios/ia.dart';
import '../servicios/imagenes.dart';
import '../servicios/repositorio.dart';
import '../widgets/comunes.dart';

/// Perfil corporal + análisis de estilo (tipo de cuerpo, subtono, paleta) + invitados (sólo el dueño).
class PantallaPerfil extends StatefulWidget {
  const PantallaPerfil({super.key});

  @override
  State<PantallaPerfil> createState() => _PantallaPerfilState();
}

class _PantallaPerfilState extends State<PantallaPerfil> {
  final _altura = TextEditingController(), _peso = TextEditingController(), _edad = TextEditingController(), _ciudad = TextEditingController(), _nombre = TextEditingController();
  String? _genero;
  List<String> _estilos = [];
  String? _cargadoDe; // id del perfil ya volcado en el formulario
  bool _guardando = false, _analizando = false;

  void _cargar(Perfil p) {
    if (_cargadoDe == p.id) return;
    _cargadoDe = p.id;
    _altura.text = p.alturaCm?.toString() ?? '';
    _peso.text = p.pesoKg?.toString() ?? '';
    _edad.text = p.edad?.toString() ?? '';
    _ciudad.text = p.ciudad ?? '';
    _nombre.text = nombreParaSaludar(p.nombre, Supabase.instance.client.auth.currentUser?.email).isEmpty ? '' : (p.nombre ?? '');
    _genero = p.genero;
    _estilos = [...p.estilos];
  }

  /// Devuelve false si no se pudo guardar (para no analizar con datos viejos).
  Future<bool> _guardar(Perfil p) async {
    final antes = (p.alturaCm, p.pesoKg, p.edad, p.genero, p.estilos, p.ciudad, p.nombre);
    p
      ..alturaCm = int.tryParse(_altura.text)
      ..pesoKg = double.tryParse(_peso.text.replaceAll(',', '.'))
      ..edad = int.tryParse(_edad.text)
      ..genero = _genero
      ..estilos = _estilos
      ..ciudad = _ciudad.text.trim().isEmpty ? null : _ciudad.text.trim()
      ..nombre = _nombre.text.trim().isEmpty ? p.nombre : _nombre.text.trim();
    setState(() => _guardando = true);
    try {
      await Repositorio.instancia.guardarPerfil(p);
      if (mounted) avisar(context, 'Perfil guardado.');
      return true;
    } catch (e) {
      // Se deshace en memoria: el resto de la app no debe usar datos que no quedaron guardados.
      p
        ..alturaCm = antes.$1
        ..pesoKg = antes.$2
        ..edad = antes.$3
        ..genero = antes.$4
        ..estilos = antes.$5
        ..ciudad = antes.$6
        ..nombre = antes.$7;
      final datosMalos = e is PostgrestException && (e.code == '23514' || e.code == '22003');
      if (mounted) {
        avisar(
          context,
          datosMalos ? 'Revisa los datos: altura 80–250 cm, peso 20–300 kg.' : 'No se pudo guardar el perfil. ${causaError(e)}',
          error: true,
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _foto(Perfil p) async {
    final anterior = p.fotoCuerpo;
    String? nueva;
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2048, maxHeight: 2048);
      if (x == null) return;
      final jpeg = await Imagenes.jpeg(await x.readAsBytes(), lado: 1280);
      nueva = await Repositorio.instancia.subirFoto(jpeg, carpeta: 'cuerpo', extension: 'jpg');
      p.fotoCuerpo = nueva;
      await Repositorio.instancia.guardarPerfil(p);
      if (anterior != null) Repositorio.instancia.borrarFoto(anterior).ignore();
      if (mounted) avisar(context, 'Foto actualizada.');
    } catch (e) {
      if (nueva != null) {
        p.fotoCuerpo = anterior; // no apuntar a una foto que no quedó guardada en el perfil
        Repositorio.instancia.borrarFoto(nueva).ignore();
      }
      if (mounted) avisar(context, 'No se pudo subir la foto. ${causaError(e)}', error: true);
    }
  }

  Future<void> _analizar(Perfil p) async {
    if (!await _guardar(p)) return;
    if (!p.completo) {
      if (mounted) avisar(context, 'Ingresa al menos tu altura y tu peso.', error: true);
      return;
    }
    setState(() => _analizando = true);
    try {
      Uint8List? jpeg;
      if (p.fotoCuerpo != null) {
        final bytes = await Supabase.instance.client.storage.from('armario').download(p.fotoCuerpo!);
        jpeg = await Imagenes.jpeg(bytes, lado: 768, calidad: 80);
      }
      await ServicioIA.instancia.analizarPerfil(jpeg);
      if (mounted) avisar(context, 'Análisis listo.');
    } on ErrorIA catch (e) {
      if (mounted) avisar(context, e.mensaje, error: true);
    } catch (e) {
      if (mounted) avisar(context, 'No se pudo completar el análisis. ${causaError(e)}', error: true);
    } finally {
      if (mounted) setState(() => _analizando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final datos = Armario.de(context);
    final p = datos.perfil;
    final t = Theme.of(context);
    final correo = Supabase.instance.client.auth.currentUser?.email ?? '';
    final esDueno = Config.correoDueno.isNotEmpty && correo.toLowerCase() == Config.correoDueno.toLowerCase();
    if (p == null) return Scaffold(appBar: AppBar(title: const Text('Tu perfil')), body: const Center(child: CircularProgressIndicator()));
    _cargar(p);

    Widget seccion(String titulo, List<Widget> hijos) => Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(titulo, style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              ...hijos,
            ]),
          ),
        );

    final datosCuerpo = seccion('Tus datos', [
      TextField(
        controller: _nombre,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(labelText: 'Nombre', hintText: 'Cómo quieres que te salude la app'),
      ),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: TextField(controller: _altura, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Altura', suffixText: 'cm'))),
        const SizedBox(width: 12),
        Expanded(child: TextField(controller: _peso, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Peso', suffixText: 'kg'))),
        const SizedBox(width: 12),
        Expanded(child: TextField(controller: _edad, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Edad'))),
      ]),
      const SizedBox(height: 12),
      TextField(
        controller: _ciudad,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(
          labelText: 'Ciudad',
          hintText: 'p. ej. Cúcuta',
          prefixIcon: Icon(Icons.location_city_outlined),
          helperText: 'El asesor usa el clima real de hoy en tu ciudad.',
        ),
      ),
      const SizedBox(height: 12),
      SegmentedButton<String>(
        emptySelectionAllowed: true,
        segments: const [
          ButtonSegment(value: 'femenino', label: Text('Femenino')),
          ButtonSegment(value: 'masculino', label: Text('Masculino')),
          ButtonSegment(value: 'otro', label: Text('Otro')),
        ],
        selected: {?_genero},
        onSelectionChanged: (s) => setState(() => _genero = s.isEmpty ? null : s.first),
      ),
      const SizedBox(height: 12),
      Text('Estilos que te gustan', style: t.textTheme.titleSmall),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final e in estilosDisponibles)
          FilterChip(
            label: Text(e),
            selected: _estilos.contains(e),
            onSelected: (s) => setState(() => s ? _estilos.add(e) : _estilos.remove(e)),
          ),
      ]),
      const SizedBox(height: 16),
      FilledButton.tonal(onPressed: _guardando ? null : () => _guardar(p), child: const Text('Guardar datos')),
    ]);

    final fotoCuerpo = seccion('Foto de cuerpo completo (opcional)', [
      AspectRatio(
        aspectRatio: .75,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: p.fotoCuerpo == null
              ? ColoredBox(color: t.colorScheme.surfaceContainerHighest, child: Icon(Icons.accessibility_new, size: 64, color: t.colorScheme.outline))
              : FotoPrivada(p.fotoCuerpo!, ajuste: BoxFit.cover),
        ),
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(onPressed: () => _foto(p), icon: const Icon(Icons.upload_outlined), label: Text(p.fotoCuerpo == null ? 'Subir foto' : 'Cambiar foto')),
      const SizedBox(height: 8),
      Text(
        'Privacidad: la foto se guarda en tu armario privado. Sólo se envía a la IA de Google (Gemini) cuando pides el análisis de estilo.',
        style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
      ),
    ]);

    final a = p.analisis;
    final analisis = seccion('Tu análisis de estilo', [
      if (a == null)
        Text('Descubre tu tipo de cuerpo, tu subtono de piel y los colores y cortes que más te favorecen.', style: t.textTheme.bodyMedium)
      else ...[
        Text('${a['tipo_cuerpo']} · subtono ${a['subtono']} · contraste ${a['contraste']}', style: t.textTheme.titleSmall),
        const SizedBox(height: 4),
        Text('${a['descripcion']}'),
        if (a['estacion'] != null) ...[
          const SizedBox(height: 12),
          Card(
            margin: EdgeInsets.zero,
            color: t.colorScheme.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(Icons.palette_outlined, color: t.colorScheme.onSecondaryContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Eres ${_capital('${a['subestacion'] ?? a['estacion']}')}',
                      style: t.textTheme.titleSmall?.copyWith(color: t.colorScheme.onSecondaryContainer),
                    ),
                  ),
                ]),
                if (a['explicacion_color'] != null) ...[
                  const SizedBox(height: 4),
                  Text('${a['explicacion_color']}', style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSecondaryContainer)),
                ],
                if (a['metales'] != null) ...[
                  const SizedBox(height: 4),
                  Text('Metales que te favorecen: ${a['metales'] == 'ambos' ? 'dorado y plateado' : a['metales']}',
                      style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSecondaryContainer)),
                ],
              ]),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Text('Tu paleta', style: t.textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final c in (a['paleta'] as List? ?? []))
            Tooltip(
              message: '${c['nombre']}',
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: colorDeHex('${c['hex']}'), borderRadius: BorderRadius.circular(10), border: Border.all(color: t.colorScheme.outlineVariant)),
              ),
            ),
        ]),
        if ((a['colores_evitar'] as List? ?? []).isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Mejor lejos de la cara: ${(a['colores_evitar'] as List).join(', ')}', style: t.textTheme.bodySmall),
        ],
        const SizedBox(height: 12),
        Text('Te favorecen', style: t.textTheme.titleSmall),
        for (final s in (a['siluetas'] as List? ?? [])) Text('• $s'),
        const SizedBox(height: 8),
        Text('Consejos', style: t.textTheme.titleSmall),
        for (final s in (a['consejos'] as List? ?? [])) Text('• $s'),
      ],
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: _analizando ? null : () => _analizar(p),
        icon: _analizando ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.palette_outlined),
        label: Text(a == null ? 'Analizar mi estilo' : 'Actualizar análisis'),
      ),
    ]);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tu perfil'),
        actions: [
          IconButton(tooltip: 'Cerrar sesión', icon: const Icon(Icons.logout), onPressed: () => Supabase.instance.client.auth.signOut()),
        ],
      ),
      body: LayoutBuilder(builder: (context, c) {
        final columnas = c.maxWidth >= 900;
        final izquierda = [datosCuerpo, const _Recordatorio(), if (esDueno) const _Invitados()];
        final derecha = [fotoCuerpo, analisis];
        return SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: columnas
                  ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: Column(children: izquierda)),
                      const SizedBox(width: 12),
                      Expanded(child: Column(children: derecha)),
                    ])
                  : Column(children: [datosCuerpo, const _Recordatorio(), fotoCuerpo, analisis, if (esDueno) const _Invitados()]),
            ),
          ),
        );
      }),
    );
  }
}

String _capital(String texto) {
  final s = texto.replaceAll('otono', 'otoño');
  return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

/// Invitaciones: sólo el dueño puede agregar los correos que pueden crear cuenta.
class _Invitados extends StatefulWidget {
  const _Invitados();

  @override
  State<_Invitados> createState() => _InvitadosState();
}

class _InvitadosState extends State<_Invitados> {
  late Future<List<Map<String, dynamic>>> _lista = Repositorio.instancia.invitados();
  final _correo = TextEditingController();

  Future<void> _invitar() async {
    final c = _correo.text.trim();
    if (!c.contains('@')) return;
    try {
      await Repositorio.instancia.invitar(c);
      _correo.clear();
      setState(() => _lista = Repositorio.instancia.invitados());
    } catch (_) {
      if (mounted) avisar(context, 'No se pudo invitar (¿ya estaba invitado?).', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Invitados', style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('Sólo estos correos pueden crear cuenta. Cada persona ve únicamente su propio armario.', style: t.textTheme.bodySmall),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: TextField(controller: _correo, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(hintText: 'correo@ejemplo.com', isDense: true))),
            const SizedBox(width: 8),
            FilledButton(onPressed: _invitar, child: const Text('Invitar')),
          ]),
          FutureBuilder(
            future: _lista,
            builder: (context, s) => Column(children: [
              for (final i in s.data ?? <Map<String, dynamic>>[])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(i['es_dueno'] == true ? Icons.verified_user_outlined : Icons.person_outline),
                  title: Text('${i['email']}'),
                  trailing: i['es_dueno'] == true
                      ? const Text('Dueño')
                      : IconButton(
                          tooltip: 'Quitar invitación',
                          icon: const Icon(Icons.close),
                          onPressed: () async {
                            await Repositorio.instancia.quitarInvitado('${i['email']}');
                            setState(() => _lista = Repositorio.instancia.invitados());
                          },
                        ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Recordatorio diario «Tu conjunto de hoy» (notificación programada en el celular; sólo Android).
class _Recordatorio extends StatefulWidget {
  const _Recordatorio();

  @override
  State<_Recordatorio> createState() => _RecordatorioState();
}

class _RecordatorioState extends State<_Recordatorio> {
  bool? _activo;
  TimeOfDay _hora = const TimeOfDay(hour: 7, minute: 0);
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    if (Recordatorio.disponible) {
      Recordatorio.leer().then((v) {
        if (mounted) {
          setState(() {
            _activo = v.$1;
            _hora = v.$2;
          });
        }
      });
    }
  }

  Future<void> _aplicar(bool activo, TimeOfDay hora) async {
    setState(() => _ocupado = true);
    try {
      if (activo) {
        final ok = await Recordatorio.activar(hora);
        if (!ok) {
          if (mounted) avisar(context, 'Sin permiso de notificaciones. Actívalo en Ajustes del celular → Apps → DRESSIA.', error: true);
          return;
        }
      } else {
        await Recordatorio.desactivar();
      }
      setState(() {
        _activo = activo;
        _hora = hora;
      });
      if (mounted && activo) avisar(context, 'Listo: te aviso todos los días a las ${hora.format(context)}.');
    } catch (_) {
      if (mounted) avisar(context, 'No se pudo programar el recordatorio.', error: true);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: !Recordatorio.disponible
            ? ListTile(
                leading: const Icon(Icons.notifications_none),
                title: const Text('Recordatorio diario'),
                subtitle: const Text('Disponible en la app de Android. Aquí verás tu conjunto de hoy arriba en el Armario.'),
              )
            : Column(children: [
                SwitchListTile(
                  secondary: const Icon(Icons.notifications_active_outlined),
                  title: const Text('Recordatorio diario'),
                  subtitle: const Text('Una notificación para ver tu conjunto de hoy según el clima.'),
                  value: _activo ?? false,
                  onChanged: _activo == null || _ocupado ? null : (v) => _aplicar(v, _hora),
                ),
                ListTile(
                  enabled: _activo == true && !_ocupado,
                  leading: const Icon(Icons.schedule),
                  title: const Text('Hora'),
                  trailing: Text(_hora.format(context), style: t.textTheme.titleMedium),
                  onTap: () async {
                    final h = await showTimePicker(context: context, initialTime: _hora);
                    if (h != null) _aplicar(true, h);
                  },
                ),
              ]),
      ),
    );
  }
}
