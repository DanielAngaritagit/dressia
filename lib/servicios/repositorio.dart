import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../modelos.dart';

/// Acceso a los datos del armario en Supabase. Las reglas de seguridad de la base garantizan
/// que cada usuario sólo vea lo suyo; los "stream" mantienen sincronizados PC y celular en vivo.
class Repositorio {
  Repositorio._();
  static final instancia = Repositorio._();

  SupabaseClient get _db => Supabase.instance.client;
  String get uid => _db.auth.currentUser!.id;
  static const _bucket = 'armario';

  // ---------------------------------------------------------------- Prendas
  Stream<List<Prenda>> prendas() => _db
      .from('prendas')
      .stream(primaryKey: ['id'])
      .eq('usuario', uid)
      .order('creado', ascending: false)
      .map((filas) => filas.map(Prenda.desdeMapa).toList());

  Future<void> crearPrenda(Prenda p) => _db.from('prendas').insert(p.aMapa());

  Future<void> actualizarPrenda(Prenda p) => _db.from('prendas').update(p.aMapa()).eq('id', p.id!);

  Future<void> eliminarPrenda(Prenda p) async {
    await _db.from('prendas').delete().eq('id', p.id!);
    final rutas = [p.foto, if (p.fotoRecorte != null) p.fotoRecorte!, if (p.modelo3d != null) p.modelo3d!];
    await _db.storage.from(_bucket).remove(rutas);
  }

  // ---------------------------------------------------------------- Conjuntos
  Stream<List<Conjunto>> conjuntos() => _db
      .from('conjuntos')
      .stream(primaryKey: ['id'])
      .eq('usuario', uid)
      .order('creado', ascending: false)
      .map((filas) => filas.map(Conjunto.desdeMapa).toList());

  Future<void> guardarConjunto(Conjunto c) => c.id == null
      ? _db.from('conjuntos').insert(c.aMapa())
      : _db.from('conjuntos').update(c.aMapa()).eq('id', c.id!);

  Future<void> eliminarConjunto(Conjunto c) async {
    await _db.from('conjuntos').delete().eq('id', c.id!);
    final rutas = [if (c.pruebaFoto != null) c.pruebaFoto!, if (c.modelo3d != null) c.modelo3d!];
    if (rutas.isNotEmpty) await _db.storage.from(_bucket).remove(rutas);
  }

  /// Al "usar" un conjunto, cada prenda suma un uso (sirve para sugerir lo que menos usas).
  Future<void> marcarUsado(Conjunto c, List<Prenda> armario) async {
    for (final p in armario.where((p) => c.prendas.contains(p.id))) {
      await _db.from('prendas').update({'veces_usada': p.vecesUsada + 1}).eq('id', p.id!);
    }
  }

  // ---------------------------------------------------------------- Perfil
  Stream<Perfil?> perfil() => _db
      .from('perfiles')
      .stream(primaryKey: ['id'])
      .eq('id', uid)
      .map((filas) => filas.isEmpty ? null : Perfil.desdeMapa(filas.first));

  Future<void> guardarPerfil(Perfil p) => _db.from('perfiles').update(p.aMapa()).eq('id', uid);

  /// Registra que el usuario aceptó enviar su foto a Hugging Face para «Pruébamelo».
  Future<void> aceptar3d() => _db.from('perfiles').update({'acepta_3d': DateTime.now().toUtc().toIso8601String()}).eq('id', uid);

  /// Segundos de GPU gratuita usados por toda la app en las últimas 24 h (estimado).
  Future<double> gpuUsada() async => ((await _db.rpc('gpu_usada')) as num? ?? 0).toDouble();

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
