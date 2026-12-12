// El asesor de moda: arma conjuntos SÓLO con prendas del armario del usuario, según la ocasión,
// el clima (real del día si hay ciudad en el perfil), su perfil (cuerpo, paleta, estación de color),
// lo que ya guardó o descartó antes y lo poco que ha usado cada prenda. Opcional: una prenda "ancla".
import { consumirCuota, ErrorVisible, gemini, respuesta, servir, usuarioDe } from "../_compartido/ia.ts";
import { contextoDe, esConjuntoValido, idsDe } from "../_compartido/armario.ts";

const ARMONIAS = ["monocromatica", "analoga", "complementaria", "triadica", "neutros_con_acento", "neutra"];

interface Propuesta { nombre: string; prendas: string[]; explicacion: string; armonia: string; puntuacion: number }

const esquema = {
  type: "OBJECT",
  properties: {
    conjuntos: {
      type: "ARRAY",
      items: {
        type: "OBJECT",
        properties: {
          nombre: { type: "STRING", description: "nombre corto y atractivo del look (máx. 4 palabras)" },
          prendas: { type: "ARRAY", items: { type: "STRING" }, description: "códigos de prenda (p1, p2…)" },
          armonia: { type: "STRING", enum: ARMONIAS, description: "esquema de color del conjunto" },
          explicacion: {
            type: "STRING",
            description: "máx. 2 frases: por qué funcionan los colores (y si están en su paleta), el corte para su cuerpo y la ocasión/clima",
          },
          puntuacion: { type: "INTEGER", description: "1–10, qué tan bien funciona; sé exigente" },
        },
        required: ["nombre", "prendas", "armonia", "explicacion", "puntuacion"],
      },
    },
  },
  required: ["conjuntos"],
};

servir(async (req) => {
  const { supabase, uid } = await usuarioDe(req);
  const { ancla, ocasion, clima, cantidad } = await req.json();
  const n = Math.min(10, Math.max(3, Number(cantidad) || 6));
  const automatico = !clima || clima === "auto";

  const ctx = await contextoDe(supabase, uid, { clima: automatico });
  const tieneBase = ctx.prendas.some((p) => p.categoria === "vestido") ||
    (ctx.prendas.some((p) => p.categoria === "superior") && ctx.prendas.some((p) => p.categoria === "inferior"));
  if (!tieneBase) throw new ErrorVisible("Agrega al menos una prenda superior y una inferior (o un vestido) para armar conjuntos.");
  if (ancla && !ctx.porId.has(ancla)) throw new ErrorVisible("La prenda elegida no está disponible (está en el cesto, prestada o ya no está en tu armario).");

  const climaTexto = ctx.clima
    ? `${ctx.clima.categoria} (hoy en ${ctx.clima.lugar}: ${ctx.clima.tmin}–${ctx.clima.tmax} °C, ${ctx.clima.lluvia} % de probabilidad de lluvia)`
    : (automatico ? "templado" : clima);

  await consumirCuota(supabase);
  // Se piden algunas de más: la validación descarta las que no cumplen las reglas.
  const { conjuntos } = await gemini<{ conjuntos: Propuesta[] }>({
    instrucciones: "Eres un estilista experto en teoría del color, proporciones y códigos de vestimenta. " +
      "Armas conjuntos USANDO ÚNICAMENTE las prendas del inventario (por su código). Reglas: " +
      "1) cada conjunto tiene (superior + inferior) o (vestido); como máximo un calzado, un abrigo y un bolso; " +
      "si hay calzado en el inventario, inclúyelo siempre. " +
      "2) Respeta la ocasión (formalidad coherente entre piezas) y el clima: con frío o lluvia agrega abrigo si existe; con calor evita telas pesadas. " +
      "3) Color: usa armonías reales (monocromática, análoga, complementaria, neutros con un acento); máximo un estampado protagonista; " +
      "prioriza colores de su paleta y evita los de 'colores_evitar' cerca de la cara. " +
      "4) Proporciones: si la parte de arriba es holgada, la de abajo más ajustada y viceversa; aprovecha las siluetas que le favorecen. " +
      "5) Variedad: no repitas conjuntos de 'ya_guardados' ni combines de nuevo las prendas de 'descartados'; " +
      "evita repetir looks de 'usados_esta_semana' (lo que se puso en los últimos 7 días) y, si el armario lo permite, no juntes de nuevo varias prendas de un mismo look reciente; " +
      "a igual calidad, prefiere prendas con pocos 'usos' para que rote su armario. " +
      "6) Joyería y accesorios son opcionales; los metales deben coincidir con los que le favorecen. " +
      "Escribe en español neutro, con calidez y sin juzgar el cuerpo.",
    texto: JSON.stringify({
      ocasion: ocasion || "día a día",
      clima: climaTexto,
      prenda_obligatoria: ancla ? ctx.codigo.get(ancla) : null,
      cantidad: n + 2,
      persona: ctx.persona,
      ya_guardados: ctx.gustos.guardados,
      descartados: ctx.gustos.descartados,
      usados_esta_semana: ctx.gustos.usados_semana,
      inventario: ctx.inventario,
    }),
    esquema,
    temperatura: 0.7,
  });

  // Validación: sólo prendas reales del usuario, estructura completa, ancla incluida, sin duplicados
  // ni repeticiones de conjuntos que ya tiene guardados.
  const clave = (ids: string[]) => [...ids].sort().join(",");
  const yaGuardados = new Set(ctx.gustos.guardados.map((c) => clave(idsDe(c, ctx.real))));
  const vistos = new Set<string>();
  const validos = (conjuntos ?? []).map((c) => ({ ...c, prendas: idsDe(c.prendas, ctx.real) }))
    .filter((c) => {
      const k = clave(c.prendas);
      if (!esConjuntoValido(c.prendas, ctx.porId) || (ancla && !c.prendas.includes(ancla))) return false;
      if (vistos.has(k) || yaGuardados.has(k)) return false;
      vistos.add(k);
      return true;
    })
    .sort((a, b) => (b.puntuacion ?? 0) - (a.puntuacion ?? 0))
    .slice(0, n);

  if (validos.length === 0) throw new ErrorVisible("No salieron combinaciones nuevas válidas. Agrega más prendas o cambia la ocasión.", 422);
  return respuesta({ conjuntos: validos, clima: ctx.clima?.texto ?? null });
});
