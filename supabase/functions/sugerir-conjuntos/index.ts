// El asesor de moda: arma conjuntos SÓLO con prendas del armario del usuario, según la ocasión,
// el clima, su perfil (tipo de cuerpo, paleta) y, opcionalmente, una prenda "ancla" que debe incluirse.
import { consumirCuota, ErrorVisible, gemini, respuesta, servir, usuarioDe } from "../_compartido/ia.ts";

interface Prenda {
  id: string; categoria: string; subcategoria: string | null; nombre: string | null; colores: string[];
  patron: string | null; estilos: string[]; formalidad: number | null; temporadas: string[];
}
interface Propuesta { nombre: string; prendas: string[]; explicacion: string; puntuacion: number }

const esquema = {
  type: "OBJECT",
  properties: {
    conjuntos: {
      type: "ARRAY",
      items: {
        type: "OBJECT",
        properties: {
          nombre: { type: "STRING", description: "nombre corto y atractivo del look" },
          prendas: { type: "ARRAY", items: { type: "STRING" }, description: "códigos de prenda (p1, p2…)" },
          explicacion: { type: "STRING", description: "por qué funciona: colores, proporciones y ocasión (máx. 2 frases)" },
          puntuacion: { type: "INTEGER", description: "1–10, qué tan bien funciona" },
        },
        required: ["nombre", "prendas", "explicacion", "puntuacion"],
      },
    },
  },
  required: ["conjuntos"],
};

servir(async (req) => {
  const { supabase, uid } = await usuarioDe(req);
  const { ancla, ocasion, clima, cantidad } = await req.json();
  const n = Math.min(10, Math.max(3, Number(cantidad) || 6));

  const [{ data: prendas, error }, { data: perfil }] = await Promise.all([
    supabase.from("prendas").select("id, categoria, subcategoria, nombre, colores, patron, estilos, formalidad, temporadas")
      .eq("usuario", uid).limit(300),
    supabase.from("perfiles").select("altura_cm, peso_kg, edad, genero, estilos, analisis").eq("id", uid).single(),
  ]);
  if (error) throw new Error(error.message);
  const lista = (prendas ?? []) as Prenda[];
  const tieneBase = lista.some((p) => p.categoria === "vestido") ||
    (lista.some((p) => p.categoria === "superior") && lista.some((p) => p.categoria === "inferior"));
  if (!tieneBase) throw new ErrorVisible("Agrega al menos una prenda superior y una inferior (o un vestido) para armar conjuntos.");
  if (ancla && !lista.some((p) => p.id === ancla)) throw new ErrorVisible("La prenda elegida no está en tu armario.");

  // Códigos cortos (p1, p2…) en lugar de UUID: menos tokens y menos errores de la IA al copiarlos.
  const codigo = new Map<string, string>(), real = new Map<string, string>();
  lista.forEach((p, i) => { codigo.set(p.id, `p${i + 1}`); real.set(`p${i + 1}`, p.id); });
  const inventario = lista.map((p) => ({
    c: codigo.get(p.id), cat: p.categoria, tipo: p.subcategoria, nombre: p.nombre, colores: p.colores,
    patron: p.patron, estilos: p.estilos, formalidad: p.formalidad, clima: p.temporadas,
  }));

  await consumirCuota(supabase);
  const { conjuntos } = await gemini<{ conjuntos: Propuesta[] }>({
    instrucciones: "Eres un estilista experto en teoría del color, proporciones y códigos de vestimenta. " +
      "Armas conjuntos USANDO ÚNICAMENTE las prendas del inventario (por su código). Reglas: " +
      "cada conjunto tiene (superior + inferior) o (vestido); como máximo un calzado, un abrigo y un bolso; " +
      "joyería y accesorios son opcionales y deben combinar; respeta la ocasión y el clima; " +
      "aprovecha la paleta y las siluetas que favorecen a la persona; no repitas el mismo conjunto. " +
      "Escribe en español neutro, con calidez y sin juzgar el cuerpo.",
    texto: JSON.stringify({
      ocasion: ocasion || "día a día",
      clima: clima || "templado",
      prenda_obligatoria: ancla ? codigo.get(ancla) : null,
      cantidad: n,
      persona: perfil ?? {},
      inventario,
    }),
    esquema,
    temperatura: 0.8,
  });

  // Validación: sólo prendas reales del usuario, estructura completa, ancla incluida y sin duplicados.
  const porId = new Map(lista.map((p) => [p.id, p]));
  const vistos = new Set<string>();
  const validos = (conjuntos ?? []).map((c) => {
    const ids = [...new Set((c.prendas ?? []).map((x) => real.get(String(x).trim())).filter((x): x is string => !!x))];
    return { ...c, prendas: ids };
  }).filter((c) => {
    const cats = c.prendas.map((id) => porId.get(id)!.categoria);
    const base = cats.includes("vestido") || (cats.includes("superior") && cats.includes("inferior"));
    const unicos = ["calzado", "abrigo", "bolso"].every((k) => cats.filter((x) => x === k).length <= 1);
    const conAncla = !ancla || c.prendas.includes(ancla);
    const clave = [...c.prendas].sort().join(",");
    if (!base || !unicos || !conAncla || vistos.has(clave)) return false;
    vistos.add(clave);
    return true;
  }).sort((a, b) => (b.puntuacion ?? 0) - (a.puntuacion ?? 0));

  if (validos.length === 0) throw new ErrorVisible("No salieron combinaciones válidas. Agrega más prendas o cambia la ocasión.", 422);
  return respuesta({ conjuntos: validos });
});
