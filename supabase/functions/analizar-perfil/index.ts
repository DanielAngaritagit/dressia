// Análisis de estilo personal: tipo de cuerpo, subtono, paleta de colores y siluetas que favorecen.
// Usa los datos del perfil y, si existe, la foto de cuerpo completo. Guarda el resultado en perfiles.analisis.
import { consumirCuota, ErrorVisible, gemini, imagenDe, respuesta, servir, usuarioDe } from "../_compartido/ia.ts";

const esquema = {
  type: "OBJECT",
  properties: {
    tipo_cuerpo: { type: "STRING", description: "p. ej. reloj de arena, triángulo, triángulo invertido, rectángulo, óvalo" },
    descripcion: { type: "STRING", description: "1–2 frases positivas sobre las proporciones" },
    subtono: { type: "STRING", enum: ["calido", "frio", "neutro"] },
    contraste: { type: "STRING", enum: ["bajo", "medio", "alto"] },
    estacion: { type: "STRING", enum: ["primavera", "verano", "otono", "invierno"], description: "estación de colorimetría (sistema de 12 estaciones)" },
    subestacion: { type: "STRING", description: "p. ej. 'otoño profundo', 'verano suave', 'invierno brillante', 'primavera cálida'" },
    explicacion_color: { type: "STRING", description: "1–2 frases: por qué esa estación (subtono, valor, intensidad, contraste)" },
    metales: { type: "STRING", enum: ["dorado", "plateado", "ambos"], description: "metales de joyería que favorecen" },
    paleta: {
      type: "ARRAY",
      items: { type: "OBJECT", properties: { nombre: { type: "STRING" }, hex: { type: "STRING" } }, required: ["nombre", "hex"] },
      description: "8 colores que favorecen",
    },
    colores_evitar: { type: "ARRAY", items: { type: "STRING" } },
    siluetas: { type: "ARRAY", items: { type: "STRING" }, description: "cortes y prendas que favorecen" },
    consejos: { type: "ARRAY", items: { type: "STRING" }, description: "4–6 consejos prácticos y concretos" },
  },
  required: ["tipo_cuerpo", "descripcion", "subtono", "contraste", "estacion", "subestacion", "explicacion_color", "metales", "paleta", "colores_evitar", "siluetas", "consejos"],
};

servir(async (req) => {
  const { supabase, uid } = await usuarioDe(req);
  const { imagen } = await req.json();
  const img = imagenDe(imagen, false);

  const { data: perfil, error } = await supabase.from("perfiles")
    .select("altura_cm, peso_kg, edad, genero, estilos").eq("id", uid).single();
  if (error || !perfil) throw new ErrorVisible("Completa tu perfil antes del análisis.");
  if (!perfil.altura_cm || !perfil.peso_kg) throw new ErrorVisible("Ingresa tu altura y tu peso para el análisis.");

  await consumirCuota(supabase);
  const analisis = await gemini<Record<string, unknown>>({
    instrucciones: "Eres asesor de imagen y colorimetría. Tu tono es respetuoso, positivo y práctico: " +
      "nunca juzgues el cuerpo ni sugieras cambiarlo, sólo cómo vestirlo para que la persona se sienta bien. " +
      "Si hay foto, úsala para el subtono de piel, el contraste y las proporciones; si no, básate en los datos. " +
      "Colorimetría: determina subtono (venas, cómo se ve la piel junto a blanco puro vs. hueso), valor (claro/oscuro) " +
      "e intensidad (brillante/suave) de piel, cabello y ojos, y con eso la estación del sistema de 12 estaciones; " +
      "la paleta debe ser coherente con esa estación (8 colores variados: neutros base y acentos). " +
      "Si la luz de la foto altera los colores (luz amarilla, de noche), compénsalo y dilo en explicacion_color. " +
      "Tipo de cuerpo: usa hombros, cintura y cadera visibles; si no hay foto, estima con altura, peso y género, con prudencia. " +
      "Responde en español neutro.",
    texto: `Datos: altura ${perfil.altura_cm} cm, peso ${perfil.peso_kg} kg, edad ${perfil.edad ?? "sin dato"}, ` +
      `género ${perfil.genero ?? "sin dato"}, estilos que le gustan: ${(perfil.estilos ?? []).join(", ") || "sin dato"}.` +
      (img ? " Se adjunta una foto de cuerpo completo." : " No hay foto."),
    imagenes: img ? [img] : [],
    esquema,
    temperatura: 0.3,
  });

  const { error: e2 } = await supabase.from("perfiles")
    .update({ analisis, actualizado: new Date().toISOString() }).eq("id", uid);
  if (e2) throw new Error("No se pudo guardar el análisis: " + e2.message);
  return respuesta(analisis);
});
