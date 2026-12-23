import 'package:flutter/material.dart';

/// Categorías del armario (mismos valores que la columna prendas.categoria).
enum Categoria {
  superior('Superiores', Icons.checkroom),
  inferior('Inferiores', Icons.straighten),
  vestido('Vestidos', Icons.woman),
  abrigo('Abrigos', Icons.dry_cleaning),
  calzado('Calzado', Icons.ice_skating),
  bolso('Bolsos', Icons.shopping_bag_outlined),
  accesorio('Accesorios', Icons.watch_outlined),
  joyeria('Joyería', Icons.diamond_outlined);

  const Categoria(this.titulo, this.icono);
  final String titulo;
  final IconData icono;

  static Categoria de(String? v) => Categoria.values.firstWhere((c) => c.name == v, orElse: () => Categoria.accesorio);
}

const estilosDisponibles = ['casual', 'formal', 'deportivo', 'elegante', 'urbano', 'bohemio', 'minimalista', 'clasico', 'playero'];
const climasDisponibles = {'calido': 'Cálido', 'templado': 'Templado', 'frio': 'Frío', 'lluvia': 'Lluvia'};
const materialesDisponibles = {
  'algodon': 'Algodón', 'denim': 'Denim', 'lino': 'Lino', 'lana': 'Lana', 'punto': 'Punto', 'seda': 'Seda', 'satin': 'Satín',
  'cuero': 'Cuero', 'cuero sintetico': 'Cuero sintético', 'gamuza': 'Gamuza', 'terciopelo': 'Terciopelo', 'pana': 'Pana',
  'poliester': 'Poliéster', 'nylon': 'Nylon', 'metal': 'Metal', 'plastico': 'Plástico', 'otro': 'Otro',
};
/// Estado de una prenda: el asesor y el estilista sólo sugieren las disponibles.
const estadosPrenda = {'disponible': 'Disponible', 'cesto': 'En el cesto', 'prestada': 'Prestada'};
const ajustesDisponibles = {'ajustado': 'Ajustado', 'regular': 'Regular', 'holgado': 'Holgado'};
const armonias = {
  'monocromatica': 'Monocromática', 'analoga': 'Análoga', 'complementaria': 'Complementaria',
  'triadica': 'Triádica', 'neutros_con_acento': 'Neutros + acento', 'neutra': 'Neutra',
};

List<String> _lista(dynamic v) => (v as List?)?.map((e) => e.toString()).toList() ?? [];

/// Ocasiones para looks (asesor y looks armados a mano).
const ocasiones = ['Día a día', 'Trabajo', 'Universidad', 'Cita', 'Fiesta', 'Evento formal', 'Deporte', 'Viaje', 'Playa'];

class Prenda {
  Prenda({
    this.id,
    required this.categoria,
    this.subcategoria,
    this.nombre,
    this.colores = const [],
    this.coloresHex = const [],
    this.patron,
    this.estilos = const [],
    this.formalidad,
    this.temporadas = const [],
    required this.foto,
    this.fotoRecorte,
    this.fotosExtra = const [],
    this.miniatura,
    this.estado = 'disponible',
    this.prestadaA,
    this.favorita = false,
    this.vecesUsada = 0,
    this.material,
    this.ajuste,
    this.creado,
  });

  final String? id;
  Categoria categoria;
  String? subcategoria;
  String? nombre;
  List<String> colores;
  List<String> coloresHex;
  String? patron;
  List<String> estilos;
  int? formalidad;
  List<String> temporadas;
  String foto;
  String? fotoRecorte;
  /// Hasta 3 fotos más (espalda, detalle del estampado…).
  List<String> fotosExtra;
  /// Versión liviana de [fotoVisible] (null en prendas viejas: se genera sola en segundo plano).
  String? miniatura;
  String estado; // disponible | cesto | prestada
  String? prestadaA;
  bool favorita;
  int vecesUsada;
  String? material;
  String? ajuste;
  final DateTime? creado;

  /// Foto que se muestra: la recortada (sin fondo) si existe.
  String get fotoVisible => fotoRecorte ?? foto;

  /// Para mostrar en pequeño (cuadrícula, chips, collages): la miniatura si ya existe.
  String get fotoMiniatura => miniatura ?? fotoVisible;

  bool get disponible => estado == 'disponible';

  /// Máximo de fotos extra por prenda (igual que la restricción de la base de datos).
  static const maxFotosExtra = 3;
  String get titulo => (nombre?.isNotEmpty ?? false) ? nombre! : (subcategoria ?? categoria.titulo);

  factory Prenda.desdeMapa(Map<String, dynamic> m) => Prenda(
        id: m['id'] as String?,
        categoria: Categoria.de(m['categoria'] as String?),
        subcategoria: m['subcategoria'] as String?,
        nombre: m['nombre'] as String?,
        colores: _lista(m['colores']),
        coloresHex: _lista(m['colores_hex']),
        patron: m['patron'] as String?,
        estilos: _lista(m['estilos']),
        formalidad: (m['formalidad'] as num?)?.toInt(),
        temporadas: _lista(m['temporadas']),
        foto: m['foto'] as String,
        fotoRecorte: m['foto_recorte'] as String?,
        fotosExtra: _lista(m['fotos_extra']),
        miniatura: m['miniatura'] as String?,
        estado: estadosPrenda.containsKey(m['estado']) ? m['estado'] as String : 'disponible',
        prestadaA: m['prestada_a'] as String?,
        favorita: m['favorita'] as bool? ?? false,
        vecesUsada: (m['veces_usada'] as num?)?.toInt() ?? 0,
        material: m['material'] as String?,
        ajuste: m['ajuste'] as String?,
        creado: DateTime.tryParse(m['creado']?.toString() ?? ''),
      );

  Map<String, dynamic> aMapa() => {
        'categoria': categoria.name,
        'subcategoria': subcategoria,
        'nombre': nombre,
        'colores': colores,
        'colores_hex': coloresHex,
        'patron': patron,
        'estilos': estilos,
        'formalidad': formalidad,
        'temporadas': temporadas,
        'foto': foto,
        'foto_recorte': fotoRecorte,
        'fotos_extra': fotosExtra,
        'miniatura': miniatura,
        'estado': estado,
        'prestada_a': estado == 'prestada' ? prestadaA : null,
        'favorita': favorita,
        'material': material,
        'ajuste': ajuste,
      };

  /// Aplica la ficha que devolvió la IA (clasificar-prenda).
  void aplicarFicha(Map<String, dynamic> f) {
    categoria = Categoria.de(f['categoria'] as String?);
    subcategoria = f['subcategoria'] as String?;
    nombre = f['nombre'] as String?;
    colores = _lista(f['colores']);
    coloresHex = _lista(f['colores_hex']);
    patron = f['patron'] as String?;
    estilos = _lista(f['estilos']);
    formalidad = (f['formalidad'] as num?)?.toInt();
    temporadas = _lista(f['temporadas']);
    final mat = f['material'] as String?;
    material = materialesDisponibles.containsKey(mat) ? mat : null;
    final aj = f['ajuste'] as String?;
    ajuste = ajustesDisponibles.containsKey(aj) ? aj : null;
  }
}

class Conjunto {
  Conjunto({this.id, required this.nombre, this.ocasion, required this.prendas, this.explicacion, this.origen = 'manual', this.puntuacion, this.armonia, this.pruebaFoto});

  final String? id;
  String nombre;
  String? ocasion;
  List<String> prendas;
  String? explicacion;
  String origen;
  int? puntuacion; // sólo en propuestas de la IA, no se guarda
  String? armonia; // esquema de color según la IA (no se guarda)
  String? pruebaFoto; // imagen realista del usuario con el conjunto puesto (bucket)

  factory Conjunto.desdeMapa(Map<String, dynamic> m) => Conjunto(
        id: m['id'] as String?,
        nombre: m['nombre'] as String? ?? 'Conjunto',
        ocasion: m['ocasion'] as String?,
        prendas: _lista(m['prendas']),
        explicacion: m['explicacion'] as String?,
        origen: m['origen'] as String? ?? 'manual',
        puntuacion: (m['puntuacion'] as num?)?.toInt(),
        armonia: m['armonia'] as String?,
        pruebaFoto: m['prueba_foto'] as String?,
      );

  Map<String, dynamic> aMapa() =>
      {'nombre': nombre, 'ocasion': ocasion, 'prendas': prendas, 'explicacion': explicacion, 'origen': origen, 'prueba_foto': pruebaFoto};
}

/// Nombre para saludar, o '' si no hay uno real. Las cuentas viejas guardaban la parte del correo antes
/// de la @ («juanperez» de juanperez@correo.com): eso no cuenta como nombre.
String nombreParaSaludar(String? nombre, String? correo) {
  final n = (nombre ?? '').trim();
  if (n.isEmpty) return '';
  final usuario = (correo ?? '').split('@').first.toLowerCase();
  if (usuario.isNotEmpty && n.toLowerCase() == usuario) return '';
  final primero = n.split(RegExp(r'\s+')).first;
  return primero[0].toUpperCase() + primero.substring(1);
}

class Perfil {
  Perfil({required this.id, this.nombre, this.alturaCm, this.pesoKg, this.edad, this.genero, this.estilos = const [], this.fotoCuerpo, this.analisis, this.ciudad});

  final String id;
  String? nombre;
  int? alturaCm;
  double? pesoKg;
  int? edad;
  String? genero;
  List<String> estilos;
  String? fotoCuerpo;
  Map<String, dynamic>? analisis;
  String? ciudad; // para el clima real del día

  bool get completo => alturaCm != null && pesoKg != null;

  factory Perfil.desdeMapa(Map<String, dynamic> m) => Perfil(
        id: m['id'] as String,
        nombre: m['nombre'] as String?,
        alturaCm: (m['altura_cm'] as num?)?.toInt(),
        pesoKg: (m['peso_kg'] as num?)?.toDouble(),
        edad: (m['edad'] as num?)?.toInt(),
        genero: m['genero'] as String?,
        estilos: _lista(m['estilos']),
        fotoCuerpo: m['foto_cuerpo'] as String?,
        analisis: m['analisis'] as Map<String, dynamic>?,
        ciudad: m['ciudad'] as String?,
      );

  Map<String, dynamic> aMapa() => {
        'nombre': nombre,
        'altura_cm': alturaCm,
        'peso_kg': pesoKg,
        'edad': edad,
        'genero': genero,
        'estilos': estilos,
        'foto_cuerpo': fotoCuerpo,
        'ciudad': ciudad,
      };
}

/// Convierte "#RRGGBB" en Color (gris si no es válido).
Color colorDeHex(String? hex) {
  final h = (hex ?? '').replaceAll('#', '');
  final v = int.tryParse(h.length == 6 ? 'FF$h' : '', radix: 16);
  return v == null ? Colors.grey : Color(v);
}

/// Un look del historial: lo que te pusiste un día (y opcionalmente dónde o con quién).
class Uso {
  Uso({this.id, required this.fecha, required this.prendas, this.conjunto, this.nombre, this.con});

  final int? id;
  final DateTime fecha; // sólo la fecha (sin hora)
  final List<String> prendas;
  final String? conjunto, nombre, con;

  factory Uso.desdeMapa(Map<String, dynamic> m) => Uso(
        id: (m['id'] as num?)?.toInt(),
        fecha: DateTime.parse(m['fecha'] as String),
        prendas: _lista(m['prendas']),
        conjunto: m['conjunto'] as String?,
        nombre: m['nombre'] as String?,
        con: m['con'] as String?,
      );

  Map<String, dynamic> aMapa() => {
        'fecha': fechaIso(fecha),
        'prendas': prendas,
        'conjunto': conjunto,
        'nombre': nombre,
        'con': (con ?? '').trim().isEmpty ? null : con!.trim(),
      };

  /// ¿Es el mismo look? (mismo conjunto guardado o exactamente las mismas prendas)
  bool mismoQue({String? conjuntoId, required List<String> prendasLook}) =>
      (conjuntoId != null && conjunto == conjuntoId) ||
      (prendas.length == prendasLook.length && prendas.toSet().containsAll(prendasLook));
}

String fechaIso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime soloFecha(DateTime d) => DateTime(d.year, d.month, d.day);

/// «hoy», «ayer», «hace 5 días», «hace 3 semanas»…
String haceCuanto(DateTime fecha) {
  final dias = soloFecha(DateTime.now()).difference(soloFecha(fecha)).inDays;
  if (dias <= 0) return 'hoy';
  if (dias == 1) return 'ayer';
  if (dias < 14) return 'hace $dias días';
  if (dias < 60) return 'hace ${dias ~/ 7} semanas';
  return 'hace ${dias ~/ 30} meses';
}

/// «¿Cuál me pongo?»: 2–4 looks que tus amigos votan desde un enlace.
class Votacion {
  Votacion({this.id, required this.pregunta, required this.opciones, required this.cierra, this.elegida, DateTime? creado})
      : creado = creado ?? DateTime.now();

  static const minOpciones = 2, maxOpciones = 4;

  final String? id;
  final String pregunta;
  final List<({String nombre, List<String> prendas, String? conjunto})> opciones;
  final DateTime cierra;
  final int? elegida;
  final DateTime creado;

  bool get cerrada => elegida != null || !cierra.isAfter(DateTime.now());

  factory Votacion.desdeMapa(Map<String, dynamic> m) => Votacion(
        id: m['id'] as String?,
        pregunta: m['pregunta'] as String? ?? '¿Cuál me pongo?',
        opciones: [
          for (final o in (m['opciones'] as List? ?? const []))
            (
              nombre: (o as Map)['nombre']?.toString() ?? 'Look',
              prendas: _lista(o['prendas']),
              conjunto: o['conjunto'] as String?,
            ),
        ],
        cierra: DateTime.tryParse(m['cierra'] as String? ?? '')?.toLocal() ?? DateTime.now(),
        elegida: (m['elegida'] as num?)?.toInt(),
        creado: DateTime.tryParse(m['creado'] as String? ?? '')?.toLocal(),
      );

  Map<String, dynamic> aMapa() => {
        'pregunta': pregunta,
        'opciones': [
          for (final o in opciones) {'nombre': o.nombre, 'prendas': o.prendas, 'conjunto': o.conjunto},
        ],
        'cierra': cierra.toUtc().toIso8601String(),
        'elegida': elegida,
      };

  /// Votos por opción (los votos de opciones inexistentes se ignoran).
  List<int> conteo(List<Voto> votos) {
    final c = List.filled(opciones.length, 0);
    for (final v in votos) {
      if (v.votacion == id && v.opcion >= 0 && v.opcion < c.length) c[v.opcion]++;
    }
    return c;
  }
}

class Voto {
  Voto({required this.votacion, required this.opcion, this.nombre, this.comentario, required this.creado});

  final String votacion;
  final int opcion;
  final String? nombre, comentario;
  final DateTime creado;

  factory Voto.desdeMapa(Map<String, dynamic> m) => Voto(
        votacion: m['votacion'] as String,
        opcion: (m['opcion'] as num).toInt(),
        nombre: m['nombre'] as String?,
        comentario: m['comentario'] as String?,
        creado: DateTime.tryParse(m['creado'] as String? ?? '')?.toLocal() ?? DateTime.now(),
      );
}

/// Maleta inteligente: el plan de un viaje (lo arma la IA) y lo que ya empacaste.
class Maleta {
  Maleta({
    required this.id,
    required this.destino,
    required this.desde,
    required this.hasta,
    this.planes = const [],
    this.equipaje = 'cabina',
    required this.lugar,
    this.clima = const [],
    this.resumen = '',
    this.llevar = const [],
    this.dias = const [],
    this.extras = const [],
    this.faltan = const [],
    this.consejos = const [],
    Set<String>? marcadas,
  }) : marcadas = marcadas ?? {};

  static const equipajes = {'mochila': 'Mochila', 'cabina': 'De cabina', 'grande': 'Maleta grande'};

  final String id, destino, lugar, equipaje, resumen;
  final DateTime desde, hasta;
  final List<String> planes, llevar, extras, faltan, consejos;
  final List<({DateTime fecha, int tmin, int tmax, String lluvia, bool estimado})> clima;
  final List<({DateTime fecha, String plan, List<String> prendas, String nota})> dias;
  final Set<String> marcadas; // ids de prenda o 'extra:<texto>'

  int get noches => hasta.difference(desde).inDays;
  int get totalPorEmpacar => llevar.length + extras.length;
  int get empacadas => llevar.where(marcadas.contains).length + extras.where((e) => marcadas.contains('extra:$e')).length;
  bool get termino => soloFecha(DateTime.now()).isAfter(hasta);

  factory Maleta.desdeMapa(Map<String, dynamic> m) {
    final p = Map<String, dynamic>.from(m['plan'] as Map? ?? const {});
    DateTime fecha(Object? v) => DateTime.tryParse(v?.toString() ?? '') ?? DateTime.now();
    return Maleta(
      id: m['id'] as String,
      destino: m['destino'] as String? ?? '',
      desde: fecha(m['desde']),
      hasta: fecha(m['hasta']),
      planes: _lista(m['planes']),
      equipaje: m['equipaje'] as String? ?? 'cabina',
      lugar: p['lugar']?.toString() ?? m['destino'] as String? ?? '',
      clima: [
        for (final c in (p['clima'] as List? ?? const []))
          (
            fecha: fecha((c as Map)['fecha']),
            tmin: (c['tmin'] as num?)?.toInt() ?? 0,
            tmax: (c['tmax'] as num?)?.toInt() ?? 0,
            lluvia: c['lluvia']?.toString() ?? '',
            estimado: c['estimado'] == true,
          ),
      ],
      resumen: p['resumen']?.toString() ?? '',
      llevar: _lista(p['llevar']),
      dias: [
        for (final d in (p['dias'] as List? ?? const []))
          (
            fecha: fecha((d as Map)['fecha']),
            plan: d['plan']?.toString() ?? '',
            prendas: _lista(d['prendas']),
            nota: d['nota']?.toString() ?? '',
          ),
      ],
      extras: _lista(p['extras']),
      faltan: _lista(p['faltan']),
      consejos: _lista(p['consejos']),
      marcadas: _lista(m['marcadas']).toSet(),
    );
  }
}
