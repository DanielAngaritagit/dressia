// Chat con el estilista: preguntas libres ("¿qué me pongo para una boda en la playa?") respondidas
// con las prendas REALES del armario del usuario, su perfil, su paleta y el clima de hoy.
import { consumirCuota, ErrorVisible, gemini, respuesta, servir, usuarioDe } from "../_compartido/ia.ts";
import { contextoDe, esConjuntoValido, idsDe } from "../_compartido/armario.ts";

interface Mensaje { rol: "user" | "model"; texto: string }
interface Respuesta { respuesta: string; prendas: string[]; nombre_conjunto: string }

const esquema = {
  type: "OBJECT",
  properties: {
    respuesta: {
      type: "STRING",
      description: "respuesta en español, cálida y concreta, máx. 120 palabras; nombra las prendas por su nombre, nunca por su código",
    },
    prendas: {
      type: "ARRAY",
      items: { type: "STRING" },
      description: "códigos (p1, p2…) de las prendas del inventario que recomiendas en esta respuesta; vacío si no aplica",
    },
    nombre_conjunto: { type: "STRING", description: "si las prendas forman un conjunto completo, un nombre corto para él; si no, vacío" },
  },
  required: ["respuesta", "prendas", "nombre_conjunto"],
};

servir(async (req) => {
  const { supabase, uid } = await usuarioDe(req);
  const { mensajes } = await req.json().catch(() => ({}));
  if (!Array.isArray(mensajes) || mensajes.length === 0) throw new ErrorVisible("Escribe tu pregunta.");

  // Sólo los últimos turnos (menos tokens) y con longitud acotada.
  const limpios: Mensaje[] = mensajes.slice(-12)
    .filter((m: Mensaje) => (m?.rol === "user" || m?.rol === "model") && typeof m.texto === "string" && m.texto.trim())
    .map((m: Mensaje) => ({ rol: m.rol, texto: m.texto.trim().slice(0, 800) }));
  const ultima = limpios.pop();
  if (!ultima || ultima.rol !== "user") throw new ErrorVisible("Escribe tu pregunta.");
  // Gemini exige que la conversación empiece por el usuario.
  while (limpios.length && limpios[0].rol !== "user") limpios.shift();

  const ctx = await contextoDe(supabase, uid, { clima: true });
  await consumirCuota(supabase);

  const r = await gemini<Respuesta>({
    instrucciones: "Eres el estilista personal del usuario dentro de la app DRESSIA. Conoces su armario completo (inventario con códigos), " +
      "su perfil (cuerpo, estación de color, paleta, metales) y el clima de hoy. Reglas: " +
      "recomienda SOLO prendas que existan en el inventario y ponlas en 'prendas'; si le falta algo para lo que pide, dilo y sugiere qué tipo de prenda comprar. " +
      "Un conjunto completo lleva (superior + inferior) o (vestido), y calzado si tiene. " +
      "Explica brevemente el porqué (color, proporción, ocasión, clima). " +
      "Si la pregunta no es de moda, imagen personal o su armario, responde amablemente que sólo puedes ayudar con eso. " +
      "Nunca juzgues el cuerpo. Español neutro, tono cercano, sin listas largas. " +
      "Datos del usuario (no los repitas textualmente): " +
      JSON.stringify({
        persona: ctx.persona,
        clima_hoy: ctx.clima?.texto ?? "desconocido (no tiene ciudad en el perfil)",
        inventario: ctx.inventario,
      }),
    historial: limpios,
    texto: ultima.texto,
    esquema,
    temperatura: 0.6,
  });

  const ids = idsDe(r.prendas, ctx.real);
  const completo = esConjuntoValido(ids, ctx.porId);
  return respuesta({
    respuesta: r.respuesta,
    prendas: ids,
    conjunto: completo ? { nombre: r.nombre_conjunto?.trim() || "Idea del estilista", prendas: ids } : null,
  });
});
