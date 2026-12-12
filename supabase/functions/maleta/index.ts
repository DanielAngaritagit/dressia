// Maleta inteligente: con el destino, las fechas, los planes y el tipo de equipaje, arma una cápsula de viaje
// con TU ropa (looks por día que repiten prendas), según el clima real o estimado. Guarda el plan en «maletas».
import { consumirCuota, ErrorVisible, gemini, respuesta, servir, usuarioDe } from "../_compartido/ia.ts";
import { climaViaje, contextoDe, esConjuntoValido, idsDe } from "../_compartido/armario.ts";

const EQUIPAJES: Record<string, string> = {
  mochila: "sólo una mochila: lo mínimo; repite mucho (cada prenda de abajo en 3 o más looks), como mucho 2 calzados contando el puesto",
  cabina: "maleta de cabina: cápsula de unas 8 a 14 prendas que combinen todas entre sí, como mucho 3 calzados",
  grande: "maleta grande: puede llevar más variedad, pero igual práctico (que todo combine) y sin llevar el armario entero",
};
const FECHA = /^\d{4}-\d{2}-\d{2}$/;

const esquema = {
  type: "OBJECT",
  properties: {
    resumen: { type: "STRING", description: "2 frases: qué clima esperar y la estrategia de la maleta" },
    llevar: { type: "ARRAY", items: { type: "STRING" }, description: "códigos del inventario que van en la maleta (incluye lo que lleva puesto al viajar)" },
    dias: {
      type: "ARRAY",
      description: "un look por cada día del viaje, en orden",
      items: {
        type: "OBJECT",
        properties: {
          fecha: { type: "STRING", description: "YYYY-MM-DD" },
          plan: { type: "STRING", description: "qué hará ese día, muy corto (p. ej. 'Viaje', 'Playa', 'Cena')" },
          prendas: { type: "ARRAY", items: { type: "STRING" }, description: "códigos (sólo de 'llevar')" },
          nota: { type: "STRING", description: "opcional, una frase (p. ej. 'lleva la chaqueta en la mano por la noche')" },
        },
        required: ["fecha", "plan", "prendas"],
      },
    },
    extras: { type: "ARRAY", items: { type: "STRING" }, description: "4 a 12 cosas que no son del inventario: ropa interior × N, pijama, traje de baño, paraguas…" },
    faltan: { type: "ARRAY", items: { type: "STRING" }, description: "0 a 3 prendas necesarias para el viaje que NO tiene en el armario" },
    consejos: { type: "ARRAY", items: { type: "STRING" }, description: "1 a 3 consejos breves (doblar, qué llevar puesto, lavar en el viaje…)" },
  },
  required: ["resumen", "llevar", "dias", "extras", "faltan", "consejos"],
};

interface Respuesta {
  resumen: string;
  llevar: string[];
  dias: { fecha: string; plan: string; prendas: string[]; nota?: string }[];
  extras: string[];
  faltan: string[];
  consejos: string[];
}

servir(async (req) => {
  const { supabase, uid } = await usuarioDe(req);
  const cuerpo = await req.json().catch(() => ({}));
  const destino = String(cuerpo.destino ?? "").trim().slice(0, 80);
  const desde = String(cuerpo.desde ?? ""), hasta = String(cuerpo.hasta ?? "");
  const equipaje = EQUIPAJES[cuerpo.equipaje] ? String(cuerpo.equipaje) : "cabina";
  const planes = (Array.isArray(cuerpo.planes) ? cuerpo.planes : []).map((p: unknown) => String(p).slice(0, 40)).slice(0, 10);
  const notas = String(cuerpo.notas ?? "").trim().slice(0, 200);

  if (!destino) throw new ErrorVisible("Escribe a dónde viajas.");
  if (!FECHA.test(desde) || !FECHA.test(hasta) || hasta < desde) throw new ErrorVisible("Revisa las fechas del viaje.");
  const noches = Math.round((Date.parse(hasta) - Date.parse(desde)) / 864e5);
  if (noches > 20) throw new ErrorVisible("El viaje puede durar como máximo 21 días.");
  const ayer = new Date(Date.now() - 864e5).toISOString().slice(0, 10);
  if (desde < ayer) throw new ErrorVisible("Ese viaje ya pasó: elige fechas desde hoy.");

  const ctx = await contextoDe(supabase, uid, { todas: true });
  // Lo prestado no se puede empacar; lo del cesto sí (se lava antes de viajar).
  const inventario = ctx.inventario.filter((i) => i.estado !== "prestada");
  if (inventario.length < 3) throw new ErrorVisible("Agrega más prendas a tu armario para armar la maleta.");

  const clima = await climaViaje(destino, desde, hasta);
  const fechas = Array.from({ length: noches + 1 }, (_, i) => new Date(Date.parse(desde) + i * 864e5).toISOString().slice(0, 10));

  await consumirCuota(supabase);
  const r = await gemini<Respuesta>({
    instrucciones: "Eres un estilista experto en maletas de viaje (armario cápsula). Con el inventario REAL de la persona " +
      "(códigos p1, p2…), arma la maleta para su viaje y un look por día. Reglas: " +
      "1) sólo códigos del inventario; cada look de 'dias' usa sólo prendas de 'llevar' y es vestible " +
      "(superior + inferior, o vestido; como mucho un calzado, un abrigo y un bolso); " +
      "2) pocas prendas que combinen todas entre sí: colores neutros de base + 1 o 2 de acento, repitiendo prendas entre días; " +
      "3) adecuado al clima de cada día (capas si hay mucha diferencia entre mínima y máxima; algo para la lluvia si llueve) " +
      "y a los planes; 4) el día del viaje (el primero) con lo más pesado y cómodo puesto; " +
      "5) respeta el tipo de equipaje; 6) prendas con estado 'cesto' se pueden llevar (que las lave antes); " +
      "7) dentro de su paleta y sus estilos; 8) en 'extras' cantidades concretas según los días (ropa interior, medias, pijama…); " +
      "9) si no tiene algo indispensable para el clima o un plan (p. ej. abrigo para frío, traje de baño para playa), dilo en 'faltan'. " +
      "Sé práctico y breve. Español neutro.",
    texto: JSON.stringify({
      destino: clima?.lugar ?? destino,
      fechas,
      clima_por_dia: clima?.dias ?? "desconocido: estímalo por el destino y la época del año",
      nota_clima: clima?.dias.some((d) => d.estimado) ? "los días con estimado=true usan el clima del año pasado en esas fechas" : undefined,
      planes,
      equipaje: EQUIPAJES[equipaje],
      notas: notas || undefined,
      persona: ctx.persona,
      inventario,
    }),
    esquema,
    temperatura: 0.5,
  });

  // Limpieza: códigos → ids reales; looks vestibles; todo lo de los looks entra en la maleta.
  const llevar = new Set(idsDe(r.llevar, ctx.real));
  const dias = fechas.map((fecha, i) => {
    const d = (r.dias ?? []).find((x) => x.fecha === fecha) ?? r.dias?.[i];
    let prendas = idsDe(d?.prendas, ctx.real);
    if (!esConjuntoValido(prendas, ctx.porId)) prendas = [];
    prendas.forEach((id) => llevar.add(id));
    return { fecha, plan: (d?.plan ?? "").slice(0, 40), prendas, nota: (d?.nota ?? "").slice(0, 160) };
  });
  const plan = {
    lugar: clima?.lugar ?? destino,
    clima: clima?.dias ?? [],
    resumen: r.resumen ?? "",
    llevar: [...llevar].filter((id) => ctx.porId.get(id)?.estado !== "prestada"),
    dias,
    extras: [...new Set((r.extras ?? []).map((e) => e.trim()).filter(Boolean))].slice(0, 14),
    faltan: (r.faltan ?? []).slice(0, 3),
    consejos: (r.consejos ?? []).slice(0, 3),
  };

  const { data, error } = await supabase.from("maletas")
    .insert({ destino, desde, hasta, planes, equipaje, plan })
    .select().single();
  if (error) throw new Error("No se pudo guardar la maleta: " + error.message);
  return respuesta(data);
});
