// Generación en Hugging Face (Spaces con ZeroGPU gratuito): try-on realista y modelos 3D.
// El token (HF_TOKEN) vive sólo aquí, como secreto de Supabase: nunca dentro de la app.
import { Client } from "npm:@gradio/client@1";
import { decode, Image } from "https://deno.land/x/imagescript@1.3.0/mod.ts";
import { ErrorVisible } from "./ia.ts";

const ESPACIO_3D = () => Deno.env.get("HF_ESPACIO_3D") ?? "trellis-community/TRELLIS";
const ESPACIO_PRUEBA = () => Deno.env.get("HF_ESPACIO_PRUEBA") ?? "yisol/IDM-VTON";

function token(): `hf_${string}` {
  const t = Deno.env.get("HF_TOKEN")?.trim();
  if (!t) throw new ErrorVisible("Falta configurar el token de Hugging Face (secreto HF_TOKEN en Supabase).", 500);
  return t as `hf_${string}`;
}

function textoDe(e: unknown): string {
  if (e instanceof Error) return e.message;
  if (e && typeof e === "object" && "message" in e) return String((e as { message: unknown }).message);
  try { return JSON.stringify(e); } catch { return String(e); }
}

/** Convierte los errores de Hugging Face/Gradio en mensajes claros para la app. */
export function traducirError(e: unknown): ErrorVisible {
  if (e instanceof ErrorVisible) return e;
  const m = textoDe(e);
  console.error("Hugging Face:", m.slice(0, 600));
  if (/quota/i.test(m)) {
    const r = m.match(/try again in (\d+):(\d+):(\d+)/i);
    const espera = r ? `${Number(r[1])} h ${Number(r[2])} min` : "unas horas";
    return new ErrorVisible(`Se acabó la cuota gratuita de GPU de hoy (es compartida por toda la app). Se libera en ${espera}.`, 429);
  }
  if (/GPU duration|maximum allowed/i.test(m)) {
    return new ErrorVisible("El servicio 3D pidió más GPU de la que permite el plan gratuito. Intenta más tarde.", 429);
  }
  if (/sleep|paused|building|runtime_error|config|not found|404|503|queue is full/i.test(m)) {
    return new ErrorVisible("El servicio gratuito de IA 3D está apagado, reiniciándose o con fila llena. Intenta en unos minutos.", 503);
  }
  return new ErrorVisible("El servicio de IA 3D no pudo generar el resultado. Intenta de nuevo; si persiste, prueba con otra foto.", 502);
}

async function conectar(espacio: string): Promise<Client> {
  try {
    return await Client.connect(espacio, { hf_token: token() });
  } catch (e) {
    throw traducirError(e);
  }
}

type ArchivoGradio = { url?: string; path?: string } | null | undefined;

async function predecir(c: Client, endpoint: string, datos: Record<string, unknown>): Promise<unknown[]> {
  try {
    const r = await c.predict(endpoint, datos);
    return r.data as unknown[];
  } catch (e) {
    throw traducirError(e);
  }
}

/** Descarga un archivo que devolvió el Space. */
async function descargar(archivo: unknown): Promise<Uint8Array> {
  const a = archivo as ArchivoGradio;
  if (!a?.url) throw new ErrorVisible("El servicio de IA 3D no devolvió ningún archivo. Intenta de nuevo.", 502);
  const r = await fetch(a.url, { headers: { Authorization: `Bearer ${token()}` } });
  if (!r.ok) throw new ErrorVisible(`No se pudo descargar el resultado (${r.status}). Intenta de nuevo.`, 502);
  return new Uint8Array(await r.arrayBuffer());
}

const blob = (bytes: Uint8Array, tipo: string) => new Blob([bytes], { type: tipo });

/**
 * Encaja una foto en un lienzo blanco de ancho×alto sin deformarla.
 * IDM-VTON trabaja a 768×1024 (3:4): si la foto no tiene esa proporción, se estira.
 * `escala` < 1 deja margen alrededor (para la prenda, como una foto de catálogo).
 */
export async function enLienzo(bytes: Uint8Array, ancho = 768, alto = 1024, escala = 1): Promise<Uint8Array> {
  let img: Image;
  try {
    img = (await decode(bytes)) as Image;
  } catch {
    throw new ErrorVisible("No se pudo leer una de las fotos. Vuelve a subirla.", 422);
  }
  const factor = Math.min((ancho * escala) / img.width, (alto * escala) / img.height);
  img.resize(Math.max(1, Math.round(img.width * factor)), Math.max(1, Math.round(img.height * factor)));
  const lienzo = new Image(ancho, alto).fill(0xffffffff);
  lienzo.composite(img, Math.round((ancho - img.width) / 2), Math.round((alto - img.height) / 2));
  return await lienzo.encodeJPEG(90);
}

/** PNG/JPEG → JPEG (más liviano para guardar). */
export async function aJpeg(bytes: Uint8Array): Promise<Uint8Array> {
  const img = (await decode(bytes)) as Image;
  return await img.encodeJPEG(88);
}

/** Try-on: viste a la persona con la prenda (superior). Devuelve la imagen resultante. */
export async function probarPrenda(persona: Uint8Array, prenda: Uint8Array, descripcion: string): Promise<Uint8Array> {
  const c = await conectar(ESPACIO_PRUEBA());
  const r = await predecir(c, "/tryon", {
    dict: { background: blob(persona, "image/jpeg"), layers: [], composite: null },
    garm_img: blob(prenda, "image/jpeg"),
    garment_des: descripcion.slice(0, 80),
    is_checked: true,        // máscara automática del torso
    is_checked_crop: false,  // la foto ya viene en 3:4
    denoise_steps: 30,
    seed: 42,
  });
  return await descargar(r[0]);
}

/** Imagen → modelo 3D (GLB). Primero se quita el fondo en el propio Space (si no, sale un "cilindro" blanco). */
export async function modelo3D(imagen: Uint8Array, tipo: string): Promise<Uint8Array> {
  const c = await conectar(ESPACIO_3D());
  try { await c.predict("/start_session", {}); } catch { /* algunos Spaces no la necesitan */ }
  const pre = await predecir(c, "/preprocess_image", { image: blob(imagen, tipo) });
  const recorte = await descargar(pre[0]);
  const r = await predecir(c, "/generate_and_extract_glb", {
    image: blob(recorte, "image/png"),
    multiimages: [],
    seed: 0,
    ss_guidance_strength: 7.5,
    ss_sampling_steps: 12,
    slat_guidance_strength: 3,
    slat_sampling_steps: 12,
    multiimage_algo: "stochastic",
    mesh_simplify: 0.95,
    texture_size: 1024,
  });
  const glb = await descargar(r[2] ?? r[1]);
  if (new TextDecoder().decode(glb.subarray(0, 4)) !== "glTF") {
    throw new ErrorVisible("El servicio 3D devolvió un archivo inválido. Intenta de nuevo.", 502);
  }
  return glb;
}
