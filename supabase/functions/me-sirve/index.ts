// «¿Me sirve esta prenda?»: foto de una prenda que el usuario está pensando comprar → veredicto honesto
// comparándola con su armario (combinaciones, duplicados) y con su colorimetría y tipo de cuerpo.
// No guarda nada: sólo una consulta a Gemini.
import { consumirCuota, ErrorVisible, gemini, imagenDe, respuesta, servir, usuarioDe } from "../_compartido/ia.ts";
import { contextoDe, esConjuntoValido, idsDe, type Prenda } from "../_compartido/armario.ts";

const CATEGORIAS = ["superior", "inferior", "vestido", "abrigo", "calzado", "bolso", "accesorio", "joyeria"];
const NUEVA = "nueva"; // código de la prenda de la tienda dentro de los conjuntos

const esquema = {
  type: "OBJECT",
  properties: {
    es_prenda: { type: "BOOLEAN", description: "false si la foto no muestra ropa, calzado ni accesorios" },
    prenda: {
      type: "OBJECT",
      properties: {
        nombre: { type: "STRING", description: "nombre corto: tipo + rasgo + color (máx. 6 palabras)" },
        categoria: { type: "STRING", enum: CATEGORIAS },
        colores: { type: "ARRAY", items: { type: "STRING" } },
        formalidad: { type: "INTEGER", description: "1 muy informal … 5 muy formal" },
      },
      required: ["nombre", "categoria", "colores", "formalidad"],
    },
    veredicto: { type: "STRING", enum: ["comprala", "piensalo", "no_la_necesitas"] },
    puntaje: { type: "INTEGER", description: "1 a 10: cuánto vale la pena para ESTA persona y SU armario" },
    resumen: { type: "STRING", description: "una frase directa con la conclusión" },
    razones: { type: "ARRAY", items: { type: "STRING" }, description: "2 a 4 razones concretas (a favor o en contra)" },
    le_favorece: { type: "STRING", description: "si el color y el corte le favorecen según su estación y su cuerpo (1–2 frases)" },
    parecidas: { type: "ARRAY", items: { type: "STRING" }, description: "códigos de prendas del inventario MUY parecidas (mismo tipo y color similar)" },
    combina_con: { type: "ARRAY", items: { type: "STRING" }, description: "códigos de TODAS las prendas del inventario que combinan bien con ella" },
    conjuntos: {
      type: "ARRAY",
      description: "3 o 4 conjuntos que usan la prenda nueva (código 'nueva') + prendas del inventario",
      items: {
        type: "OBJECT",
        properties: {
          nombre: { type: "STRING" },
          prendas: { type: "ARRAY", items: { type: "STRING" }, description: "incluye 'nueva' y códigos del inventario" },
          explicacion: { type: "STRING", description: "una frase: por qué funciona" },
        },
        required: ["nombre", "prendas", "explicacion"],
      },
    },
  },
  required: ["es_prenda", "prenda", "veredicto", "puntaje", "resumen", "razones", "le_favorece", "parecidas", "combina_con", "conjuntos"],
};

interface Respuesta {
  es_prenda: boolean;
  prenda: { nombre: string; categoria: string; colores: string[]; formalidad: number };
  veredicto: string; puntaje: number; resumen: string; razones: string[]; le_favorece: string;
  parecidas: string[]; combina_con: string[];
  conjuntos: { nombre: string; prendas: string[]; explicacion: string }[];
}

servir(async (req) => {
  const { supabase, uid } = await usuarioDe(req);
  const cuerpo = await req.json().catch(() => ({}));
  const img = imagenDe(cuerpo.imagen)!;
  const precio = typeof cuerpo.precio === "string" ? cuerpo.precio.trim().slice(0, 30) : "";

  const ctx = await contextoDe(supabase, uid, { todas: true });
  if (ctx.prendas.length < 3) throw new ErrorVisible("Agrega al menos 3 prendas a tu armario para poder compararla.");

  await consumirCuota(supabase);
  const r = await gemini<Respuesta>({
    instrucciones: "Eres un asesor de compras y estilista honesto. Tu trabajo es evitar compras que no se van a usar. " +
      "Analiza la prenda de la foto (la que se está pensando comprar) frente al armario real de la persona (inventario con códigos) y su perfil. " +
      "Criterios: 1) ¿Combina con varias prendas que ya tiene? Una prenda que arma muchos conjuntos nuevos vale más. " +
      "2) ¿Ya tiene algo casi igual? Si sí, probablemente no la necesita. " +
      "3) ¿El color le favorece según su estación y paleta, y el corte según su tipo de cuerpo y siluetas? " +
      "4) ¿Encaja con sus estilos preferidos? 5) Si hay precio, considera si se justifica por cuántas veces la usaría. " +
      "Veredicto: 'comprala' si suma de verdad (combina con mucho, no la tiene, le favorece); 'piensalo' si tiene pros y contras; " +
      "'no_la_necesitas' si es casi un duplicado o combina con muy poco. Sé concreto y amable, sin juzgar el cuerpo. " +
      "En los conjuntos usa el código 'nueva' para la prenda de la foto y SOLO códigos reales del inventario; cada conjunto debe tener " +
      "(superior + inferior) o (vestido), como máximo un calzado, un abrigo y un bolso. Español neutro.",
    texto: JSON.stringify({ precio: precio || null, persona: ctx.persona, inventario: ctx.inventario }),
    imagenes: [img],
    esquema,
    temperatura: 0.4,
  });

  if (r.es_prenda === false) {
    throw new ErrorVisible("No parece una prenda ni un accesorio. Toma la foto de la prenda sola y de frente.", 422);
  }

  // Validación: sólo códigos reales; los conjuntos deben ser vestibles contando la prenda nueva.
  const categoria = CATEGORIAS.includes(r.prenda?.categoria) ? r.prenda.categoria : "accesorio";
  const porId = new Map<string, Prenda>(ctx.porId);
  porId.set(NUEVA, { ...(ctx.prendas[0]), id: NUEVA, categoria });
  const conjuntos = (r.conjuntos ?? []).map((c) => {
    const lleva = (c.prendas ?? []).some((x) => String(x).trim().toLowerCase() === NUEVA);
    const ids = idsDe(c.prendas, ctx.real);
    return { nombre: c.nombre, explicacion: c.explicacion, prendas: ids, valido: lleva && esConjuntoValido([NUEVA, ...ids], porId) };
  }).filter((c) => c.valido).slice(0, 4).map(({ valido: _, ...c }) => c);

  const combina = new Set(idsDe(r.combina_con, ctx.real));
  for (const c of conjuntos) for (const id of c.prendas) combina.add(id);

  const veredicto = ["comprala", "piensalo", "no_la_necesitas"].includes(r.veredicto) ? r.veredicto : "piensalo";
  return respuesta({
    prenda: { ...r.prenda, categoria },
    veredicto,
    puntaje: Math.min(10, Math.max(1, Math.round(Number(r.puntaje)) || 5)),
    resumen: r.resumen,
    razones: (r.razones ?? []).slice(0, 4),
    le_favorece: r.le_favorece,
    parecidas: idsDe(r.parecidas, ctx.real),
    combina_con: [...combina],
    conjuntos,
  });
});
