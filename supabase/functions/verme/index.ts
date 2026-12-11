// «Verme con este conjunto»: imagen realista del usuario (su foto de cuerpo) vistiendo TODAS las prendas
// de un conjunto —ropa, calzado, bolso, accesorios y joyería— con Qwen-Image-Edit en Hugging Face.
// Sirve para propuestas del asesor aún sin guardar (sólo `prendas`) y para conjuntos guardados (`conjunto_id`).
import type { SupabaseClient } from "jsr:@supabase/supabase-js@2";
import { consumirCuota, ErrorVisible, respuesta, servir, usuarioDe } from "../_compartido/ia.ts";
import { lienzoPrueba, mitadPersona, vestirConjunto } from "../_compartido/hf.ts";

const BUCKET = "armario";
const UUID = /^[0-9a-f-]{36}$/i;

// Orden de arriba abajo y cómo se lleva cada categoría (en inglés: el modelo sigue mejor la instrucción).
const ROL: Record<string, string> = {
  abrigo: "outer layer (jacket/coat) worn over the top",
  superior: "top",
  vestido: "dress",
  inferior: "bottoms",
  calzado: "shoes, worn on both feet",
  bolso: "bag, carried naturally in the hand or on the shoulder",
  accesorio: "accessory, worn where it belongs (cap on the head, watch on the wrist, belt at the waist, glasses on the face)",
  joyeria: "jewelry, worn where it belongs",
};
const ORDEN = Object.keys(ROL);

interface Fila {
  id: string; categoria: string; subcategoria: string | null; nombre: string | null;
  colores: string[]; material: string | null; patron: string | null; foto: string; foto_recorte: string | null;
}

async function bajar(supabase: SupabaseClient, ruta: string): Promise<Uint8Array> {
  const { data, error } = await supabase.storage.from(BUCKET).download(ruta);
  if (error || !data) throw new ErrorVisible("No se encontró una de las fotos guardadas. Vuelve a subirla.", 404);
  return new Uint8Array(await data.arrayBuffer());
}

function instruccion(prendas: Fila[]): string {
  const lista = prendas.map((p, i) => {
    const detalle = [p.subcategoria, p.colores?.join(" and "), p.material, p.patron && p.patron !== "liso" ? p.patron : null]
      .filter(Boolean).join(", ");
    return `${i + 1}) ${ROL[p.categoria] ?? "item"}: "${p.nombre ?? p.subcategoria ?? p.categoria}" (${detalle})`;
  }).join("; ");
  return "The image has two panels. The LEFT panel is a photo of a person. The RIGHT panel is a catalog of clothing items. " +
    `Edit only the LEFT panel: dress the person in ALL ${prendas.length} items from the right panel, worn together as one outfit: ${lista}. ` +
    "Remove every piece of the person's original clothing and accessories and replace them completely with these items; do not omit any item. " +
    "Reproduce each item faithfully: same colors, prints, logos, textures and cut as in the right panel, with a natural fit. " +
    "Keep the person's face, identity, hairstyle, skin tone, body shape and proportions exactly the same. " +
    "In the left panel show the full body from head to feet, standing naturally facing the camera, in a clean light-gray photo studio with soft daylight. " +
    "Keep the right panel and the two-panel layout unchanged. Photorealistic fashion photograph, sharp details.";
}

servir(async (req) => {
  const { supabase, uid } = await usuarioDe(req);
  const { prendas: ids, conjunto_id } = await req.json().catch(() => ({}));
  if (!Array.isArray(ids) || ids.length === 0 || ids.length > 10 || !ids.every((x) => typeof x === "string" && UUID.test(x))) {
    throw new ErrorVisible("Solicitud inválida.");
  }
  if (conjunto_id !== undefined && conjunto_id !== null && !(typeof conjunto_id === "string" && UUID.test(conjunto_id))) {
    throw new ErrorVisible("Solicitud inválida.");
  }

  const { data: perfil } = await supabase.from("perfiles").select("foto_cuerpo, acepta_imagen").eq("id", uid).single();
  if (!perfil?.acepta_imagen) throw new ErrorVisible("Primero acepta el aviso de privacidad de «Verme con este conjunto».", 403);
  if (!perfil.foto_cuerpo) throw new ErrorVisible("Sube tu foto de cuerpo completo en Perfil para verte con el conjunto.", 400);

  const { data } = await supabase.from("prendas")
    .select("id, categoria, subcategoria, nombre, colores, material, patron, foto, foto_recorte").in("id", ids);
  const prendas = ((data ?? []) as Fila[]).sort((a, b) => ORDEN.indexOf(a.categoria) - ORDEN.indexOf(b.categoria));
  if (prendas.length === 0) throw new ErrorVisible("No se encontraron las prendas del conjunto.", 404);

  let anterior: string | null = null;
  if (conjunto_id) {
    const { data: c } = await supabase.from("conjuntos").select("prueba_foto").eq("id", conjunto_id).maybeSingle();
    if (!c) throw new ErrorVisible("No se encontró el conjunto.", 404);
    anterior = c.prueba_foto;
  }

  await consumirCuota(supabase);
  const inicio = Date.now();
  const [persona, fotos] = await Promise.all([
    bajar(supabase, perfil.foto_cuerpo),
    Promise.all(prendas.map((p) => bajar(supabase, p.foto_recorte ?? p.foto))),
  ]);
  const lienzo = await lienzoPrueba(persona, fotos);
  const imagen = await mitadPersona(await vestirConjunto(lienzo, instruccion(prendas)));

  const ruta = `${uid}/pruebas/${Date.now()}.${imagen.ext}`;
  const { error } = await supabase.storage.from(BUCKET).upload(ruta, imagen.bytes, { contentType: imagen.tipo, upsert: false });
  if (error) throw new ErrorVisible("No se pudo guardar la imagen: " + error.message, 500);

  if (conjunto_id) {
    const { error: e2 } = await supabase.from("conjuntos").update({ prueba_foto: ruta }).eq("id", conjunto_id);
    if (e2) {
      await supabase.storage.from(BUCKET).remove([ruta]);
      throw new ErrorVisible("No se pudo guardar la imagen en el conjunto.", 500);
    }
    if (anterior) await supabase.storage.from(BUCKET).remove([anterior]);
  }
  return respuesta({ prueba_foto: ruta, segundos: Math.round((Date.now() - inicio) / 1000) });
});
