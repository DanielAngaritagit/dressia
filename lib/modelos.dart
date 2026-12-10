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

List<String> _lista(dynamic v) => (v as List?)?.map((e) => e.toString()).toList() ?? [];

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
    this.favorita = false,
    this.vecesUsada = 0,
    this.modelo3d,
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
  bool favorita;
  int vecesUsada;
  String? modelo3d; // GLB en el bucket (lo genera el servidor; no se envía al guardar la ficha)
  final DateTime? creado;

  /// Foto que se muestra: la recortada (sin fondo) si existe.
  String get fotoVisible => fotoRecorte ?? foto;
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
        favorita: m['favorita'] as bool? ?? false,
        vecesUsada: (m['veces_usada'] as num?)?.toInt() ?? 0,
        modelo3d: m['modelo_3d'] as String?,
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
        'favorita': favorita,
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
  }
}

class Conjunto {
  Conjunto({this.id, required this.nombre, this.ocasion, required this.prendas, this.explicacion, this.origen = 'manual', this.puntuacion, this.pruebaFoto, this.modelo3d});

  final String? id;
  String nombre;
  String? ocasion;
  List<String> prendas;
  String? explicacion;
  String origen;
  int? puntuacion; // sólo en propuestas de la IA, no se guarda
  String? pruebaFoto; // foto realista con el conjunto puesto (la genera el servidor)
  String? modelo3d; // figura 3D a partir de esa foto

  factory Conjunto.desdeMapa(Map<String, dynamic> m) => Conjunto(
        id: m['id'] as String?,
        nombre: m['nombre'] as String? ?? 'Conjunto',
        ocasion: m['ocasion'] as String?,
        prendas: _lista(m['prendas']),
        explicacion: m['explicacion'] as String?,
        origen: m['origen'] as String? ?? 'manual',
        puntuacion: (m['puntuacion'] as num?)?.toInt(),
        pruebaFoto: m['prueba_foto'] as String?,
        modelo3d: m['modelo_3d'] as String?,
      );

  Map<String, dynamic> aMapa() =>
      {'nombre': nombre, 'ocasion': ocasion, 'prendas': prendas, 'explicacion': explicacion, 'origen': origen};
}

class Perfil {
  Perfil({required this.id, this.nombre, this.alturaCm, this.pesoKg, this.edad, this.genero, this.estilos = const [], this.fotoCuerpo, this.analisis, this.acepta3d});

  final String id;
  String? nombre;
  int? alturaCm;
  double? pesoKg;
  int? edad;
  String? genero;
  List<String> estilos;
  String? fotoCuerpo;
  Map<String, dynamic>? analisis;
  DateTime? acepta3d; // aceptó enviar su foto a Hugging Face para «Pruébamelo»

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
        acepta3d: DateTime.tryParse(m['acepta_3d']?.toString() ?? ''),
      );

  Map<String, dynamic> aMapa() => {
        'nombre': nombre,
        'altura_cm': alturaCm,
        'peso_kg': pesoKg,
        'edad': edad,
        'genero': genero,
        'estilos': estilos,
        'foto_cuerpo': fotoCuerpo,
      };
}

/// Convierte "#RRGGBB" en Color (gris si no es válido).
Color colorDeHex(String? hex) {
  final h = (hex ?? '').replaceAll('#', '');
  final v = int.tryParse(h.length == 6 ? 'FF$h' : '', radix: 16);
  return v == null ? Colors.grey : Color(v);
}
