import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../modelos.dart';
import 'imagenes.dart';

/// Acceso a los datos del armario en Supabase. Las reglas de seguridad de la base garantizan
/// que cada usuario sólo vea lo suyo; los "stream" mantienen sincronizados PC y celular en vivo.
class Repositorio {
  Repositorio._();
  static final instancia = Repositorio._();

  SupabaseClient get _db => Supabase.instance.client;
  String get uid => _db.auth.currentUser!.id;
  static const _bucket = 'armario';

  /// Avisa qué tabla cambió desde ESTE dispositivo, para releerla al instante sin esperar a Realtime
  /// (Realtime tarda y, con el filtro por usuario, ni siquiera avisa los borrados).
  final _cambios = StreamController<String>.broadcast();
  Stream<String> get cambios => _cambios.stream;
  Future<void> _hecho(String tabla, Future<void> escritura) async {
    await escritura;
    _cambios.add(tabla);
  }

  Future<List<Prenda>> leerPrendas() async =>
      (await _db.from('prendas').select().eq('usuario', uid).order('creado', ascending: false)).map(Prenda.desdeMapa).toList();

  Future<List<Conjunto>> leerConjuntos() async =>
      (await _db.from('conjuntos').select().eq('usuario', uid).order('creado', ascending: false)).map(Conjunto.desdeMapa).toList();

  Future<Perfil?> leerPerfil() async {
    final fila = await _db.from('perfiles').select().eq('id', uid).maybeSingle();
    return fila == null ? null : Perfil.desdeMapa(fila);
  }

  // ---------------------------------------------------------------- Prendas
  Stream<List<Prenda>> prendas() => _db
      .from('prendas')
      .stream(primaryKey: ['id'])
      .eq('usuario', uid)
      .order('creado', ascending: false)
      .map((filas) => filas.map(Prenda.desdeMapa).toList());

  Future<void> crearPrenda(Prenda p) => _hecho('prendas', _db.from('prendas').insert(p.aMapa()));

  Future<void> actualizarPrenda(Prenda p) => _hecho('prendas', _db.from('prendas').update(p.aMapa()).eq('id', p.id!));

  /// Genera, sube y guarda la miniatura de [p] a partir de su foto visible (bytes ya descargados o recién tomados).
  /// No avisa el cambio: quien llama decide cuándo releer (p. ej. una sola vez al terminar un lote).
  Future<void> crearMiniatura(Prenda p, Uint8List fotoVisible) async {
    final mini = await Imagenes.miniatura(fotoVisible);
    final ruta = await subirFoto(mini.bytes, carpeta: 'prendas', extension: mini.extension);
    final anterior = p.miniatura;
    p.miniatura = ruta;
    if (p.id != null) {
      try {
        await _db.from('prendas').update({'miniatura': ruta}).eq('id', p.id!);
      } catch (_) {
        p.miniatura = anterior;
        borrarFoto(ruta).ignore();
        rethrow;
      }
    }
    if (anterior != null) borrarFoto(anterior).ignore();
  }

  /// Fuerza a releer una tabla (tras cambios hechos fuera de los métodos de escritura).
  void avisarCambio(String tabla) => _cambios.add(tabla);

  /// Genera en segundo plano las miniaturas que faltan (prendas creadas antes de existir esta función).
  /// Una por una y sin bloquear la app; si algo falla se reintenta la próxima vez que se abra.
  Future<void> completarMiniaturas(List<Prenda> prendas) async {
    var hechas = 0;
    for (final p in prendas.where((p) => p.miniatura == null && p.id != null)) {
      try {
        await crearMiniatura(p, await bajarFoto(p.fotoVisible));
        hechas++;
      } catch (_) {}
    }
    if (hechas > 0) _cambios.add('prendas');
  }

  /// Cambia el estado (disponible / en el cesto / prestada) al momento.
  Future<void> guardarEstado(Prenda p) => _hecho(
        'prendas',
        _db.from('prendas').update({'estado': p.estado, 'prestada_a': p.estado == 'prestada' ? p.prestadaA : null}).eq('id', p.id!),
      );

  /// «Ya lavé todo»: lo que estaba en el cesto vuelve a estar disponible.
  Future<void> vaciarCesto() =>
      _hecho('prendas', _db.from('prendas').update({'estado': 'disponible'}).eq('usuario', uid).eq('estado', 'cesto'));

  /// Guarda sólo la foto sin fondo de una prenda ya creada.
  Future<void> guardarRecorte(Prenda p) =>
      _hecho('prendas', _db.from('prendas').update({'foto_recorte': p.fotoRecorte}).eq('id', p.id!));

  /// Guarda sólo la lista de fotos extra (se sube/borra al momento, sin esperar «Guardar cambios»).
  Future<void> guardarFotosExtra(Prenda p) =>
      _hecho('prendas', _db.from('prendas').update({'fotos_extra': p.fotosExtra}).eq('id', p.id!));

  Future<void> eliminarPrenda(Prenda p) async {
    await _hecho('prendas', _db.from('prendas').delete().eq('id', p.id!));
    final rutas = [p.foto, if (p.fotoRecorte != null) p.fotoRecorte!, if (p.miniatura != null) p.miniatura!, ...p.fotosExtra];
    _db.storage.from(_bucket).remove(rutas).ignore(); // las fotos se borran en segundo plano
  }

  // ---------------------------------------------------------------- Conjuntos
  Stream<List<Conjunto>> conjuntos() => _db
      .from('conjuntos')
      .stream(primaryKey: ['id'])
      .eq('usuario', uid)
      .order('creado', ascending: false)
      .map((filas) => filas.map(Conjunto.desdeMapa).toList());

  Future<void> guardarConjunto(Conjunto c) => _hecho(
        'conjuntos',
        c.id == null ? _db.from('conjuntos').insert(c.aMapa()) : _db.from('conjuntos').update(c.aMapa()).eq('id', c.id!),
      );

  Future<void> eliminarConjunto(Conjunto c) async {
    await _hecho('conjuntos', _db.from('conjuntos').delete().eq('id', c.id!));
    if (c.pruebaFoto != null) _db.storage.from(_bucket).remove([c.pruebaFoto!]).ignore();
  }

  /// Anota si una propuesta del asesor te gustó o no (el asesor evita repetir lo descartado).
  Future<void> valorar(List<String> prendas, {required bool gusta, String? ocasion}) =>
      _db.from('valoraciones').insert({'prendas': prendas, 'gusta': gusta, 'ocasion': ocasion});

  // ---------------------------------------------------------------- Historial (lo que te pusiste)
  Stream<List<Uso>> usos() => _db
      .from('usos')
      .stream(primaryKey: ['id'])
      .eq('usuario', uid)
      .order('fecha', ascending: false)
      .map((filas) => filas.map(Uso.desdeMapa).toList());

  Future<List<Uso>> leerUsos() async =>
      (await _db.from('usos').select().eq('usuario', uid).order('fecha', ascending: false).limit(1000)).map(Uso.desdeMapa).toList();

  /// Registra un look en el historial y suma un uso a cada prenda (sirve para sugerir lo que menos usas).
  Future<void> registrarUso(Uso u, List<Prenda> armario) async {
    await _db.from('usos').insert(u.aMapa());
    _cambios.add('usos');
    try {
      await _sumarUsos(u.prendas, armario, 1);
    } catch (e) {
      // El look YA quedó anotado: no se lanza el error, o el usuario reintentaría y quedaría duplicado.
      // Sólo el conteo de usos de alguna prenda queda una vez por debajo.
      debugPrint('registrarUso: no se sumaron los usos: $e');
    }
  }

  /// Borra un look del historial y descuenta ese uso de cada prenda.
  Future<void> eliminarUso(Uso u, List<Prenda> armario) async {
    await _db.from('usos').delete().eq('id', u.id!);
    await _sumarUsos(u.prendas, armario, -1);
    _cambios.add('usos');
  }

  Future<void> _sumarUsos(List<String> ids, List<Prenda> armario, int delta) async {
    for (final p in armario.where((p) => ids.contains(p.id))) {
      await _db.from('prendas').update({'veces_usada': (p.vecesUsada + delta).clamp(0, 1 << 30)}).eq('id', p.id!);
    }
    _cambios.add('prendas');
  }

  /// Al "usar" un conjunto: queda en el historial de hoy y cada prenda suma un uso.
  Future<void> marcarUsado(Conjunto c, List<Prenda> armario, {String? con, DateTime? fecha}) => registrarUso(
        Uso(fecha: soloFecha(fecha ?? DateTime.now()), prendas: c.prendas, conjunto: c.id, nombre: c.nombre, con: con),
        armario,
      );

  // ---------------------------------------------------------------- ¿Cuál me pongo? (votaciones)
  Future<({List<Votacion> votaciones, List<Voto> votos})> leerVotaciones() async {
    final v = (await _db.from('votaciones').select().eq('usuario', uid).order('creado', ascending: false).limit(100))
        .map(Votacion.desdeMapa)
        .toList();
    // RLS: sólo llegan los votos de MIS votaciones.
    final votos = v.isEmpty
        ? <Voto>[]
        : (await _db.from('votos').select('votacion, opcion, nombre, comentario, creado').inFilter('votacion', [for (final x in v) x.id!]))
            .map(Voto.desdeMapa)
            .toList();
    return (votaciones: v, votos: votos);
  }

  /// Votaciones y votos al día: se releen al llegar un voto (Realtime) o al cambiar algo desde la app.
  Stream<({List<Votacion> votaciones, List<Voto> votos})> vigilarVotaciones() {
    late final StreamController<({List<Votacion> votaciones, List<Voto> votos})> control;
    RealtimeChannel? canal;
    StreamSubscription<String>? local;
    Timer? espera;
    Future<void> releer() async {
      try {
        final datos = await leerVotaciones();
        if (!control.isClosed) control.add(datos);
      } catch (e) {
        if (!control.isClosed) control.addError(e);
      }
    }

    // Varios votos seguidos → una sola relectura.
    void pronto() {
      espera?.cancel();
      espera = Timer(const Duration(milliseconds: 400), releer);
    }

    control = StreamController(
      onListen: () {
        releer();
        local = cambios.where((t) => t == 'votaciones').listen((_) => pronto());
        canal = _db
            .channel('votos-$uid-${DateTime.now().microsecondsSinceEpoch}')
            .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'votos', callback: (_) => pronto())
            .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'votaciones', callback: (_) => pronto())
            .subscribe();
      },
      onCancel: () async {
        espera?.cancel();
        await local?.cancel();
        if (canal != null) await _db.removeChannel(canal!);
      },
    );
    return control.stream;
  }

  /// Crea la votación y devuelve su id (va en el enlace que se comparte).
  Future<String> crearVotacion(Votacion v) async {
    final fila = await _db.from('votaciones').insert(v.aMapa()).select('id').single();
    _cambios.add('votaciones');
    return fila['id'] as String;
  }

  /// Cierra la votación: «elegida» es la opción que te pusiste (null = sólo cerrar).
  Future<void> cerrarVotacion(Votacion v, {int? elegida}) => _hecho(
        'votaciones',
        _db.from('votaciones').update({
          'elegida': elegida,
          if (!v.cierra.isBefore(DateTime.now())) 'cierra': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', v.id!),
      );

  Future<void> eliminarVotacion(Votacion v) => _hecho('votaciones', _db.from('votaciones').delete().eq('id', v.id!));

  // ---------------------------------------------------------------- Maleta inteligente
  Future<List<Maleta>> leerMaletas() async =>
      (await _db.from('maletas').select().eq('usuario', uid).order('desde', ascending: false).limit(50)).map(Maleta.desdeMapa).toList();

  /// Guarda lo que ya está empacado (se llama al marcar/desmarcar).
  Future<void> guardarMarcadas(Maleta m) => _db.from('maletas').update({'marcadas': m.marcadas.toList()}).eq('id', m.id);

  Future<void> eliminarMaleta(Maleta m) => _hecho('maletas', _db.from('maletas').delete().eq('id', m.id));

  /// Avisa a la lista de viajes que hay uno nuevo (lo creó el servidor).
  void maletaNueva() => _cambios.add('maletas');

  // ---------------------------------------------------------------- Perfil
  Stream<Perfil?> perfil() => _db
      .from('perfiles')
      .stream(primaryKey: ['id'])
      .eq('id', uid)
      .map((filas) => filas.isEmpty ? null : Perfil.desdeMapa(filas.first));

  Future<void> guardarPerfil(Perfil p) => _hecho('perfiles', _db.from('perfiles').update(p.aMapa()).eq('id', uid));

  // ---------------------------------------------------------------- Fotos (bucket privado)
  final _urls = <String, (String, DateTime)>{};

  /// Sube la imagen a `uid/carpeta/marca.ext` y devuelve la ruta.
  Future<String> subirFoto(Uint8List bytes, {required String carpeta, required String extension}) async {
    final ruta = '$uid/$carpeta/${DateTime.now().microsecondsSinceEpoch}.$extension';
    await _db.storage.from(_bucket).uploadBinary(
          ruta,
          bytes,
          fileOptions: FileOptions(contentType: extension == 'png' ? 'image/png' : 'image/jpeg', upsert: false),
        );
    return ruta;
  }

  /// Bytes de una foto privada (para compartirla).
  Future<Uint8List> bajarFoto(String ruta) => _db.storage.from(_bucket).download(ruta);

  Future<void> borrarFoto(String ruta) => _db.storage.from(_bucket).remove([ruta]);

  /// URL temporal (1 h) para mostrar una foto privada; se reutiliza mientras no venza.
  Future<String> urlFoto(String ruta) async {
    final guardada = _urls[ruta];
    if (guardada != null && guardada.$2.isAfter(DateTime.now())) return guardada.$1;
    final url = await _db.storage.from(_bucket).createSignedUrl(ruta, 3600);
    _urls[ruta] = (url, DateTime.now().add(const Duration(minutes: 55)));
    return url;
  }

  // ---------------------------------------------------------------- Invitados (sólo el dueño)
  Future<List<Map<String, dynamic>>> invitados() async =>
      List<Map<String, dynamic>>.from(await _db.from('invitados').select().order('creado'));

  Future<void> invitar(String email) => _db.from('invitados').insert({'email': email.trim().toLowerCase()});

  Future<void> quitarInvitado(String email) => _db.from('invitados').delete().eq('email', email).eq('es_dueno', false);
}
