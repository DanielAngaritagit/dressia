import 'package:flutter/material.dart';

/// Colores para corregir a mano lo que leyó la IA. Los blancos y neutros van separados porque
/// en foto se confunden fácil (blanco vs. hueso vs. marfil vs. crema).
const coloresComunes = <String, List<(String, String)>>{
  'Blancos y neutros': [
    ('Blanco', '#F7F7F5'),
    ('Blanco hueso', '#EDE6D6'),
    ('Marfil', '#F3EBD3'),
    ('Crema', '#F1E3C0'),
    ('Beige', '#D9C7A7'),
    ('Arena', '#C8B48E'),
    ('Gris claro', '#C9C9C9'),
    ('Gris', '#8C8C8C'),
    ('Gris oscuro', '#4A4A4A'),
    ('Negro', '#1A1A1A'),
  ],
  'Cafés': [
    ('Camel', '#B9874F'),
    ('Caqui', '#A89F6B'),
    ('Café claro', '#A47551'),
    ('Café', '#6F4E37'),
    ('Chocolate', '#4B2E1F'),
  ],
  'Azules y verdes': [
    ('Celeste', '#A9CDEB'),
    ('Azul claro', '#7FA7D9'),
    ('Azul', '#2F5DA8'),
    ('Azul marino', '#1F2A44'),
    ('Turquesa', '#3AB7B0'),
    ('Menta', '#B4E0C8'),
    ('Verde', '#3E8E4E'),
    ('Verde esmeralda', '#1E7F5C'),
    ('Verde oliva', '#6B6B3A'),
    ('Verde militar', '#4B5320'),
  ],
  'Rojos, rosas y morados': [
    ('Rojo', '#C62828'),
    ('Vinotinto', '#6E1E2C'),
    ('Coral', '#F08070'),
    ('Rosado', '#F2B6C6'),
    ('Fucsia', '#D63384'),
    ('Lila', '#C3A6E0'),
    ('Morado', '#6B3FA0'),
  ],
  'Amarillos y naranjas': [
    ('Amarillo', '#F2D04A'),
    ('Mostaza', '#C9A227'),
    ('Naranja', '#E8772E'),
    ('Terracota', '#B5573B'),
  ],
  'Metálicos': [
    ('Dorado', '#C9A54B'),
    ('Plateado', '#BFC3C7'),
  ],
};

/// Resultado del selector: un color elegido, o [quitar] si el usuario borró ese color.
class EleccionColor {
  const EleccionColor(this.nombre, this.hex) : quitar = false;
  const EleccionColor.quitar()
      : nombre = '',
        hex = '',
        quitar = true;
  final String nombre;
  final String hex;
  final bool quitar;
}

/// Hoja inferior para elegir (o cambiar) un color. [actual] marca el color que ya tenía.
Future<EleccionColor?> elegirColor(BuildContext context, {String? actual, bool sePuedeQuitar = false}) {
  return showModalBottomSheet<EleccionColor>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (context) {
      final t = Theme.of(context);
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .8),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(actual == null ? 'Agregar color' : 'Cambiar «$actual»', style: t.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text('Si dudas entre dos blancos, compara la prenda con una hoja de papel: si se ve más amarilla, es hueso o marfil.',
                  style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
              for (final grupo in coloresComunes.entries) ...[
                Padding(padding: const EdgeInsets.only(top: 18, bottom: 10), child: Text(grupo.key, style: t.textTheme.titleSmall)),
                Wrap(spacing: 6, runSpacing: 12, children: [
                  for (final (nombre, hex) in grupo.value)
                    _Muestra(
                      nombre: nombre,
                      hex: hex,
                      elegido: nombre.toLowerCase() == actual?.toLowerCase(),
                      onTap: () => Navigator.pop(context, EleccionColor(nombre, hex)),
                    ),
                ]),
              ],
              if (sePuedeQuitar) ...[
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  onPressed: () => Navigator.pop(context, const EleccionColor.quitar()),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Quitar este color'),
                ),
              ],
            ]),
          ),
        ),
      );
    },
  );
}

class _Muestra extends StatelessWidget {
  const _Muestra({required this.nombre, required this.hex, required this.elegido, required this.onTap});
  final String nombre;
  final String hex;
  final bool elegido;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final color = Color(int.parse('FF${hex.substring(1)}', radix: 16));
    return Semantics(
      button: true,
      selected: elegido,
      label: nombre,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          width: 74,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: elegido ? t.colorScheme.primary : t.colorScheme.outline,
                    width: elegido ? 3 : 1,
                  ),
                ),
                child: elegido ? Icon(Icons.check, size: 20, color: color.computeLuminance() > .5 ? Colors.black87 : Colors.white) : null,
              ),
              const SizedBox(height: 6),
              Text(nombre, textAlign: TextAlign.center, maxLines: 2, style: t.textTheme.labelSmall),
            ]),
          ),
        ),
      ),
    );
  }
}
