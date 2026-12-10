// Utilidades compartidas por las funciones de IA del armario.
// La clave de Gemini (GEMINI_API_KEY) vive sólo aquí, como secreto de Supabase: nunca dentro de la app.
import { createClient, SupabaseClient } from "jsr:@supabase/supabase-js@2";

export const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

export function respuesta(datos: unknown, estado = 200): Response {
  return new Response(JSON.stringify(datos), { status: estado, headers: { ...cors, "Content-Type": "application/json" } });
}

export class ErrorVisible extends Error {
  constructor(mensaje: string, public estado = 400) { super(mensaje); }
}

/** Cliente de Supabase que actúa COMO el usuario (respeta las reglas de seguridad de la base). */
export async function usuarioDe(req: Request): Promise<{ supabase: SupabaseClient; uid: string }> {
  // Clave pública del proyecto (anon heredada o publishable nueva); la identidad la da el token del usuario.
  const clavePublica = Deno.env.get("SUPABASE_ANON_KEY") ?? Deno.env.get("SUPABASE_PUBLISHABLE_KEY") ?? "";
  const supabase = createClient(Deno.env.get("SUPABASE_URL")!, clavePublica, {
    global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } },
  });
  const { data, error } = await supabase.auth.getUser();
  if (error || !data.user) throw new ErrorVisible("Sesión no válida.", 401);
  return { supabase, uid: data.user.id };
}

/** Descuenta una llamada de la cuota diaria del usuario (protege el plan gratuito de Gemini). */
export async function consumirCuota(supabase: SupabaseClient): Promise<void> {
  const limite = Number(Deno.env.get("IA_LIMITE_DIARIO") ?? "60");
  const { data, error } = await supabase.rpc("consumir_ia", { limite });
  if (error) throw new Error("No se pudo registrar el uso de IA: " + error.message);
  if (data !== true) throw new ErrorVisible(`Llegaste al límite de ${limite} consultas de IA por hoy. Vuelve mañana.`, 429);
}

export interface Imagen { mime: string; base64: string }

/** Llama a Gemini y devuelve la respuesta ya convertida a objeto según el esquema JSON pedido. */
export async function gemini<T>(opciones: {
  instrucciones: string;
  texto: string;
  imagenes?: Imagen[];
  esquema: Record<string, unknown>;
  temperatura?: number;
  /** Turnos anteriores de una conversación (chat con el estilista). */
  historial?: { rol: "user" | "model"; texto: string }[];
}): Promise<T> {
  const clave = Deno.env.get("GEMINI_API_KEY")?.trim();
  if (!clave) throw new ErrorVisible("Falta configurar la clave de la IA (secreto GEMINI_API_KEY en Supabase).", 500);

  // Google retira modelos con el tiempo: se prueba el configurado, luego el alias que siempre apunta al Flash vigente.
  // Si el modelo está saturado (503), se pasa a Flash-Lite, que suele tener capacidad libre.
  const modelos = [...new Set([Deno.env.get("GEMINI_MODEL"), "gemini-flash-latest", "gemini-3.5-flash", "gemini-flash-lite-latest", "gemini-3.5-flash-lite", "gemini-2.5-flash"]
    .filter((m): m is string => !!m))];
  const espera = (ms: number) => new Promise((ok) => setTimeout(ok, ms));

  const partes: unknown[] = (opciones.imagenes ?? []).map((i) => ({ inline_data: { mime_type: i.mime, data: i.base64 } }));
  partes.push({ text: opciones.texto });
  const cuerpo = JSON.stringify({
    system_instruction: { parts: [{ text: opciones.instrucciones }] },
    contents: [
      ...(opciones.historial ?? []).map((h) => ({ role: h.rol, parts: [{ text: h.texto }] })),
      { role: "user", parts: partes },
    ],
    generationConfig: {
      temperature: opciones.temperatura ?? 0.4,
      responseMimeType: "application/json",
      responseSchema: opciones.esquema,
    },
  });

  let r: Response | null = null;
  let detalle = "";
  modelos: for (const modelo of modelos) {
    // Hasta 2 intentos por modelo ante saturación temporal (503/500), con espera creciente.
    for (let intento = 0; intento < 2; intento++) {
      r = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${modelo}:generateContent`, {
        method: "POST",
        headers: { "Content-Type": "application/json", "x-goog-api-key": clave },
        body: cuerpo,
      });
      if (r.status === 404) {                        // modelo inexistente o retirado: probar el siguiente
        detalle = await r.text();
        console.warn(`Modelo ${modelo} no disponible: ${detalle.slice(0, 200)}`);
        continue modelos;
      }
      if (r.status !== 503 && r.status !== 500) break modelos;
      detalle = await r.text();
      console.warn(`Modelo ${modelo} saturado (${r.status}), intento ${intento + 1}`);
      await espera(1500 * (intento + 1));
    }
  }
  if (!r) throw new Error("Sin modelos configurados.");

  if (r.status === 503 || r.status === 500) {
    throw new ErrorVisible("La IA de Google está saturada en este momento. Intenta de nuevo en un minuto.", 503);
  }
  if (r.status === 429) throw new ErrorVisible("La IA gratuita está ocupada (límite por minuto o por día). Intenta en un momento.", 429);
  if (!r.ok) {
    detalle = detalle || await r.text();
    console.error(`Gemini respondió ${r.status}: ${detalle.slice(0, 600)}`);
    let mensaje = "";
    try { mensaje = JSON.parse(detalle)?.error?.message ?? ""; } catch { /* respuesta no JSON */ }
    if (r.status === 400 && /api key/i.test(mensaje)) {
      throw new ErrorVisible("La clave de Gemini no es válida. Revisa el secreto GEMINI_API_KEY en Supabase.", 502);
    }
    if (r.status === 403) {
      throw new ErrorVisible("Google rechazó la clave de Gemini (403). Verifica que la API de Gemini esté habilitada para esa clave.", 502);
    }
    throw new ErrorVisible(`La IA respondió con error ${r.status}${mensaje ? `: ${mensaje.slice(0, 200)}` : ""}.`, 502);
  }
  const datos = await r.json();
  const texto = datos?.candidates?.[0]?.content?.parts?.map((p: { text?: string }) => p.text ?? "").join("") ?? "";
  if (!texto) throw new ErrorVisible("La IA no devolvió respuesta (puede haber bloqueado la imagen). Prueba con otra foto.", 422);
  return JSON.parse(texto) as T;
}

/** Envoltura común: CORS, método, errores legibles para la app. */
export function servir(manejador: (req: Request) => Promise<Response>) {
  Deno.serve(async (req) => {
    if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
    if (req.method !== "POST") return respuesta({ error: "Método no permitido" }, 405);
    try {
      return await manejador(req);
    } catch (e) {
      if (e instanceof ErrorVisible) return respuesta({ error: e.message }, e.estado);
      console.error(e);
      return respuesta({ error: "Error interno al consultar la IA." }, 500);
    }
  });
}

/** Valida una imagen base64 (JPEG/PNG/WebP) de tamaño razonable. */
export function imagenDe(valor: unknown, obligatoria = true): Imagen | null {
  if (typeof valor !== "string" || valor.length === 0) {
    if (obligatoria) throw new ErrorVisible("Falta la imagen.");
    return null;
  }
  const m = valor.match(/^data:(image\/(?:jpeg|png|webp));base64,(.+)$/);
  const mime = m ? m[1] : "image/jpeg";
  const base64 = m ? m[2] : valor;
  if (base64.length > 4_000_000) throw new ErrorVisible("La imagen es demasiado grande (máx. ~3 MB).");
  return { mime, base64 };
}
