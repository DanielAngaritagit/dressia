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

/** Error con mensaje para el usuario. `codigo` es estable (la app decide por él, no por el texto). */
export class ErrorVisible extends Error {
  constructor(mensaje: string, public estado = 400, public codigo?: "saturada" | "limite_minuto" | "cuota_dia" | "respuesta_incompleta") {
    super(mensaje);
  }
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
  if (data !== true) throw new ErrorVisible(`Llegaste al límite de ${limite} consultas de IA por hoy. Vuelve mañana.`, 429, "cuota_dia");
}

/** Devuelve la consulta a la cuota (Gemini falló: no es culpa del usuario). Con la clave de servicio. */
async function devolverCuota(uid: string): Promise<void> {
  try {
    const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    const { error } = await admin.rpc("devolver_ia", { u: uid });
    if (error) console.error("No se pudo devolver la cuota de IA:", error.message);
  } catch (e) {
    console.error("No se pudo devolver la cuota de IA:", e);
  }
}

/** Descuenta la cuota, consulta a Gemini y, si Gemini falla, devuelve la consulta. */
export async function geminiConCuota<T>(supabase: SupabaseClient, uid: string, opciones: Parameters<typeof gemini>[0]): Promise<T> {
  await consumirCuota(supabase);
  try {
    return await gemini<T>(opciones);
  } catch (e) {
    await devolverCuota(uid);
    throw e;
  }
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

  // Google retira modelos con el tiempo y a veces satura uno solo: se prueba el configurado y luego otros
  // (cada modelo tiene su propia capacidad y su propio límite gratuito). Los inexistentes (404) se saltan.
  const modelos = [...new Set([Deno.env.get("GEMINI_MODEL"), "gemini-flash-latest", "gemini-flash-lite-latest", "gemini-2.5-flash",
    "gemini-2.5-flash-lite", "gemini-3.5-flash", "gemini-3.5-flash-lite"]
    .filter((m): m is string => !!m))];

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
  let saturado = false, limitado = false;
  // Supabase corta la función a los ~150 s (error 504 sin explicación): se reserva margen para responder algo claro.
  const limite = Date.now() + 100_000;
  for (const modelo of modelos) {
    const quedan = limite - Date.now();
    if (quedan < 8_000) break;
    const corte = new AbortController();
    const reloj = setTimeout(() => corte.abort(), Math.min(45_000, quedan));
    try {
      r = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${modelo}:generateContent`, {
        method: "POST",
        headers: { "Content-Type": "application/json", "x-goog-api-key": clave },
        body: cuerpo,
        signal: corte.signal,
      });
    } catch (e) {
      // Google no respondió a tiempo (o se cortó la conexión): se pasa al siguiente modelo.
      console.warn(`Modelo ${modelo} sin respuesta: ${e instanceof Error ? e.name : e}`);
      saturado = true;
      r = null;
      continue;
    } finally {
      clearTimeout(reloj);
    }
    if (r.status === 404 || r.status === 503 || r.status === 500 || r.status === 429) {
      detalle = await r.text();
      if (r.status === 429) limitado = true;
      else if (r.status !== 404) saturado = true;
      console.warn(`Modelo ${modelo} respondió ${r.status}: ${detalle.slice(0, 160)}`);
      r = null;
      continue;
    }
    break; // respuesta útil (o un error que no se arregla cambiando de modelo)
  }

  if (!r) {
    if (saturado) throw new ErrorVisible("La IA de Google está saturada en este momento. Intenta de nuevo en un minuto.", 503, "saturada");
    if (limitado) throw new ErrorVisible("La IA gratuita llegó a su límite por ahora. Intenta en unos minutos.", 429, "limite_minuto");
    throw new Error("Ningún modelo de Gemini disponible: " + detalle.slice(0, 200));
  }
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
  const candidato = datos?.candidates?.[0];
  const texto = candidato?.content?.parts?.map((p: { text?: string }) => p.text ?? "").join("") ?? "";
  if (!texto) throw new ErrorVisible("La IA no devolvió respuesta (puede haber bloqueado la imagen). Prueba con otra foto.", 422);
  try {
    return JSON.parse(texto) as T;
  } catch {
    // Respuesta cortada (MAX_TOKENS) o bloqueada a mitad (SAFETY): se explica en vez de un «error interno».
    console.error(`Gemini devolvió JSON inválido (finishReason=${candidato?.finishReason}): ${texto.slice(0, 300)}`);
    throw new ErrorVisible("La IA devolvió una respuesta incompleta. Intenta de nuevo.", 502, "respuesta_incompleta");
  }
}

/** Envoltura común: CORS, método, errores legibles para la app. */
export function servir(manejador: (req: Request) => Promise<Response>) {
  Deno.serve(async (req) => {
    if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
    if (req.method !== "POST") return respuesta({ error: "Método no permitido" }, 405);
    try {
      return await manejador(req);
    } catch (e) {
      if (e instanceof ErrorVisible) return respuesta({ error: e.message, ...(e.codigo ? { codigo: e.codigo } : {}) }, e.estado);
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
