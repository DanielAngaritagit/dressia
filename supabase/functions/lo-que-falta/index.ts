// «Lo que me falta»: analiza el armario completo y propone las piezas que más combinaciones nuevas abrirían,
// además de lo que sobra (duplicados). Una consulta a Gemini; no guarda nada en la base.
import { consumirCuota, ErrorVisible, gemini, respuesta, servir, usuarioDe } from "../_compartido/ia.ts";
import { contextoDe, idsDe } from "../_compartido/armario.ts";

const CATEGORIAS = ["superior", "inferior", "vestido", "abrigo", "calzado", "bolso", "accesorio", "joyeria"];

const esquema = {
  type: "OBJECT",
  properties: {
    resumen: { type: "STRING", description: "1–2 frases: cómo está el armario hoy (equilibrio, estilo dominante)" },
    fortalezas: { type: "ARRAY", items: { type: "STRING" }, description: "1 a 3 cosas que el armario ya hace bien" },
    faltan: {
      type: "ARRAY",
      description: "3 a 5 piezas que más suman, de la más a la menos importante",
      items: {
        type: "OBJECT",
        properties: {
          nombre: { type: "STRING", description: "pieza concreta: tipo + material/corte + color (p. ej. 'Tenis blancos de cuero')" },
          categoria: { type: "STRING", enum: CATEGORIAS },
          colores: { type: "ARRAY", items: { type: "STRING" }, description: "1 a 3 colores recomendados que le favorecen" },
          por_que: { type: "STRING", description: "1–2 frases: qué problema resuelve en SU armario" },
          combina_con: { type: "ARRAY", items: { type: "STRING" }, description: "códigos del inventario con los que combinaría" },
          prioridad: { type: "INTEGER", description: "1 = imprescindible, 2 = muy útil, 3 = buen extra" },
          busqueda: { type: "STRING", description: "texto corto para buscarla en una tienda en línea (en español)" },
        },
        required: ["nombre", "categoria", "colores", "por_que", "combina_con", "prioridad", "busqueda"],
      },
    },
    sobra: {
      type: "ARRAY",
      description: "0 a 3 avisos de exceso: tipos de prenda que ya tiene de más (no comprar más de eso)",
      items: {
        type: "OBJECT",
        properties: {
          texto: { type: "STRING", description: "p. ej. 'Tienes 5 camisetas blancas: no necesitas más'" },
          prendas: { type: "ARRAY", items: { type: "STRING" }, description: "códigos de esas prendas" },
        },
        required: ["texto", "prendas"],
      },
    },
  },
  required: ["resumen", "fortalezas", "faltan", "sobra"],
};

interface Respuesta {
  resumen: string;
  fortalezas: string[];
  faltan: { nombre: string; categoria: string; colores: string[]; por_que: string; combina_con: string[]; prioridad: number; busqueda: string }[];
  sobra: { texto: string; prendas: string[] }[];
}

servir(async (req) => {
  const { supabase, uid } = await usuarioDe(req);
  const ctx = await contextoDe(supabase, uid, { todas: true });
  if (ctx.prendas.length < 5) throw new ErrorVisible("Agrega al menos 5 prendas para analizar qué le falta a tu armario.");

  // Conteo por categoría: ayuda a la IA a ver el equilibrio sin tener que contar ella.
  const porCategoria: Record<string, number> = {};
  for (const p of ctx.prendas) porCategoria[p.categoria] = (porCategoria[p.categoria] ?? 0) + 1;

  await consumirCuota(supabase);
  const r = await gemini<Respuesta>({
    instrucciones: "Eres un estilista que planifica armarios cápsula: pocas prendas que combinan entre sí. " +
      "Analiza el inventario real de la persona (con códigos), sus estilos, su análisis de color y cuánto usa cada prenda ('usos'). " +
      "Propón las piezas que MÁS combinaciones nuevas abrirían con lo que ya tiene (prendas puente: neutros versátiles, " +
      "calzado que sirva para varios estilos, una capa exterior, una parte de abajo que combine con muchas de arriba…). " +
      "Reglas: 1) nada que ya tenga casi igual; 2) colores dentro de su paleta y evitando 'colores_evitar'; " +
      "3) coherente con sus estilos preferidos y la formalidad de lo que más usa; " +
      "4) si le falta algo básico para vestirse (p. ej. no tiene calzado, o sólo tiene una parte de abajo) eso va primero con prioridad 1; " +
      "5) 'combina_con' sólo con códigos reales del inventario; 6) en 'sobra' señala duplicados reales (mismo tipo y color). " +
      "Sé concreto, práctico y amable; nada de marcas. Español neutro.",
    texto: JSON.stringify({ por_categoria: porCategoria, persona: ctx.persona, inventario: ctx.inventario }),
    esquema,
    temperatura: 0.5,
  });

  const faltan = (r.faltan ?? []).slice(0, 5).map((f) => ({
    nombre: f.nombre,
    categoria: CATEGORIAS.includes(f.categoria) ? f.categoria : "accesorio",
    colores: (f.colores ?? []).slice(0, 3),
    por_que: f.por_que,
    combina_con: idsDe(f.combina_con, ctx.real),
    prioridad: Math.min(3, Math.max(1, Math.round(Number(f.prioridad)) || 2)),
    busqueda: (f.busqueda || f.nombre || "").slice(0, 80),
  })).sort((a, b) => a.prioridad - b.prioridad || b.combina_con.length - a.combina_con.length);

  return respuesta({
    resumen: r.resumen ?? "",
    fortalezas: (r.fortalezas ?? []).slice(0, 3),
    faltan,
    sobra: (r.sobra ?? []).slice(0, 3).map((s) => ({ texto: s.texto, prendas: idsDe(s.prendas, ctx.real) })),
  });
});
