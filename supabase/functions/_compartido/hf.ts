// Generación de imágenes en Hugging Face (Spaces con ZeroGPU gratuito).
// El token (HF_TOKEN) vive sólo aquí, como secreto de Supabase: nunca dentro de la app.
import { Client } from "npm:@gradio/client@1";
import { decode, Image } from "https://deno.land/x/imagescript@1.3.0/mod.ts";
import { ErrorVisible } from "./ia.ts";

// Qwen-Image-Edit-2511 admite varias imágenes de entrada (persona + prendas) en una sola edición.
const ESPACIO_EDICION = () => Deno.env.get("HF_ESPACIO_EDICION") ?? "Qwen/Qwen-Image-Edit-2511";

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
  if (/GPU duration|maximum allowed/i.test(m)) {
    return new ErrorVisible("El generador gratuito pidió más GPU de la que permite el plan gratis. Avísale al administrador.", 429);
  }
  if (/quota/i.test(m)) {
    const r = m.match(/try again in (\d+):(\d+):(\d+)/i);
    const espera = r ? `${Number(r[1])} h ${Number(r[2])} min` : "unas horas";
    return new ErrorVisible(`Se acabó la cuota gratuita de imágenes de hoy (es compartida por toda la app). Se libera en ${espera}.`, 429);
  }
  if (/sleep|paused|building|runtime_error|config|not found|404|503|queue is full/i.test(m)) {
    return new ErrorVisible("El generador gratuito está apagado, reiniciándose o con fila llena. Intenta en unos minutos.", 503);
  }
  return new ErrorVisible("No se pudo generar la imagen. Intenta de nuevo; si persiste, prueba con otra foto de cuerpo.", 502);
}

/** Descarga un archivo que devolvió el Space. */
async function descargar(archivo: unknown): Promise<Uint8Array> {
  const a = archivo as { url?: string } | null | undefined;
  if (!a?.url) throw new ErrorVisible("El generador no devolvió ninguna imagen. Intenta de nuevo.", 502);
  const r = await fetch(a.url, { headers: { Authorization: `Bearer ${token()}` } });
  if (!r.ok) throw new ErrorVisible(`No se pudo descargar la imagen generada (${r.status}).`, 502);
  return new Uint8Array(await r.arrayBuffer());
}

async function abrir(bytes: Uint8Array): Promise<Image> {
  try {
    return (await decode(bytes)) as Image;
  } catch {
    throw new ErrorVisible("No se pudo leer una de las fotos. Vuelve a subirla.", 422);
  }
}

/** Encaja la imagen dentro de ancho×alto (sin deformarla) sobre fondo blanco. */
function encajar(img: Image, ancho: number, alto: number, escala = 1): Image {
  const f = Math.min((ancho * escala) / img.width, (alto * escala) / img.height);
  img.resize(Math.max(1, Math.round(img.width * f)), Math.max(1, Math.round(img.height * f)));
  const lienzo = new Image(ancho, alto).fill(0xffffffff);
  lienzo.composite(img, Math.round((ancho - img.width) / 2), Math.round((alto - img.height) / 2));
  return lienzo;
}

/** Foto de la persona en 3:4 (768×1024), sin estirar. */
export async function fotoPersona(bytes: Uint8Array): Promise<Uint8Array> {
  return await encajar(await abrir(bytes), 768, 1024).encodeJPEG(90);
}

/** Collage de catálogo con TODAS las prendas (recortadas, sobre blanco) para mostrárselas al modelo. */
export async function collagePrendas(fotos: Uint8Array[]): Promise<Uint8Array> {
  const n = fotos.length;
  const cols = n <= 1 ? 1 : n <= 4 ? 2 : 3;
  const filas = Math.ceil(n / cols);
  const celda = 512;
  const lienzo = new Image(cols * celda, filas * celda).fill(0xffffffff);
  for (let i = 0; i < n; i++) {
    const c = encajar(await abrir(fotos[i]), celda, celda, 0.88);
    lienzo.composite(c, (i % cols) * celda, Math.floor(i / cols) * celda);
  }
  return await lienzo.encodeJPEG(88);
}

/** PNG/WebP → JPEG (más liviano para guardar). Si no se puede leer, se devuelve tal cual. */
export async function aJpeg(bytes: Uint8Array): Promise<{ bytes: Uint8Array; tipo: string; ext: string }> {
  if (bytes[0] === 0xff && bytes[1] === 0xd8) return { bytes, tipo: "image/jpeg", ext: "jpg" };
  try {
    return { bytes: await ((await decode(bytes)) as Image).encodeJPEG(88), tipo: "image/jpeg", ext: "jpg" };
  } catch {
    return { bytes, tipo: "image/webp", ext: "webp" };
  }
}

/**
 * Viste a la persona (imagen 1) con todas las prendas del collage (imagen 2) en una sola edición.
 * `instruccion` describe cada prenda para que el modelo no omita ninguna.
 */
export async function vestirConjunto(persona: Uint8Array, collage: Uint8Array, instruccion: string): Promise<Uint8Array> {
  let c: Client;
  try {
    c = await Client.connect(ESPACIO_EDICION(), { hf_token: token() });
  } catch (e) {
    throw traducirError(e);
  }
  try {
    const r = await c.predict("/infer", {
      images: [
        { image: new Blob([persona], { type: "image/jpeg" }), caption: null },
        { image: new Blob([collage], { type: "image/jpeg" }), caption: null },
      ],
      prompt: instruccion,
      seed: 42,
      randomize_seed: false,
      true_guidance_scale: 4.0,
      num_inference_steps: 30,   // menos pasos que el valor por defecto (40): ahorra cuota con calidad casi igual
      height: 1024,
      width: 768,
      rewrite_prompt: false,     // la instrucción ya va completa (y el reescritor del Space usa otro servicio)
    });
    const datos = r.data as unknown[];
    // El resultado puede venir como imagen suelta o como galería [{image: …}].
    const primero = Array.isArray(datos[0]) ? (datos[0] as unknown[])[0] : datos[0];
    const archivo = (primero as { image?: unknown })?.image ?? primero;
    return await descargar(archivo);
  } catch (e) {
    throw traducirError(e);
  }
}
