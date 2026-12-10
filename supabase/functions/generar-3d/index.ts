// Fase 2/3 de DRESS3D:
//   tipo "prenda" → modelo 3D (GLB) de una prenda o accesorio
//   tipo "prueba" → foto realista del usuario con la prenda superior del conjunto (try-on)
//   tipo "figura" → figura 3D girable a partir de esa foto
// Todo se guarda en el bucket privado del usuario y se anota el uso aproximado de GPU.
import type { SupabaseClient } from "jsr:@supabase/supabase-js@2";
import { consumirCuota, ErrorVisible, respuesta, servir, usuarioDe } from "../_compartido/ia.ts";
import { aJpeg, enLienzo, modelo3D, probarPrenda } from "../_compartido/hf.ts";

const BUCKET = "armario";

async function bajar(supabase: SupabaseClient, ruta: string): Promise<Uint8Array> {
  const { data, error } = await supabase.storage.from(BUCKET).download(ruta);
  if (error || !data) throw new ErrorVisible("No se encontró una de las fotos guardadas. Vuelve a subirla.", 404);
  return new Uint8Array(await data.arrayBuffer());
}

async function subir(supabase: SupabaseClient, ruta: string, bytes: Uint8Array, tipo: string) {
  const { error } = await supabase.storage.from(BUCKET).upload(ruta, bytes, { contentType: tipo, upsert: false });
  if (error) throw new ErrorVisible("No se pudo guardar el resultado: " + error.message, 500);
}

async function borrar(supabase: SupabaseClient, ...rutas: (string | null | undefined)[]) {
  const validas = rutas.filter((r): r is string => !!r);
  if (validas.length) await supabase.storage.from(BUCKET).remove(validas);
}

const tipoImagen = (ruta: string) => (ruta.endsWith(".png") ? "image/png" : "image/jpeg");

async function perfilAceptado(supabase: SupabaseClient, uid: string) {
  const { data } = await supabase.from("perfiles").select("foto_cuerpo, acepta_3d").eq("id", uid).single();
  if (!data?.acepta_3d) throw new ErrorVisible("Primero acepta el aviso de privacidad de «Pruébamelo».", 403);
  return data as { foto_cuerpo: string | null; acepta_3d: string };
}

async function conjuntoDe(supabase: SupabaseClient, id: string) {
  const { data } = await supabase.from("conjuntos").select("id, prendas, prueba_foto, modelo_3d").eq("id", id).maybeSingle();
  if (!data) throw new ErrorVisible("No se encontró el conjunto.", 404);
  return data as { id: string; prendas: string[]; prueba_foto: string | null; modelo_3d: string | null };
}

// ---------------------------------------------------------------- Prenda → 3D
async function prenda3D(supabase: SupabaseClient, uid: string, id: string) {
  const { data: p } = await supabase.from("prendas").select("id, foto, foto_recorte, modelo_3d").eq("id", id).maybeSingle();
  if (!p) throw new ErrorVisible("No se encontró la prenda.", 404);
  const origen = p.foto_recorte ?? p.foto;
  const glb = await modelo3D(await bajar(supabase, origen), tipoImagen(origen));
  const ruta = `${uid}/3d/prenda_${id}_${Date.now()}.glb`;
  await subir(supabase, ruta, glb, "model/gltf-binary");
  const { error } = await supabase.from("prendas").update({ modelo_3d: ruta }).eq("id", id);
  if (error) { await borrar(supabase, ruta); throw new ErrorVisible("No se pudo guardar el modelo 3D.", 500); }
  await borrar(supabase, p.modelo_3d);
  return { modelo_3d: ruta };
}

// ---------------------------------------------------------------- Conjunto → foto realista (try-on)
// IDM-VTON viste una prenda de la parte de arriba por llamada: se elige la superior; si no hay, vestido o abrigo.
const PRIORIDAD = ["superior", "vestido", "abrigo"];

async function prueba(supabase: SupabaseClient, uid: string, id: string) {
  const perfil = await perfilAceptado(supabase, uid);
  if (!perfil.foto_cuerpo) throw new ErrorVisible("Sube tu foto de cuerpo completo en Perfil para usar «Pruébamelo».", 400);
  const c = await conjuntoDe(supabase, id);
  const { data: prendas } = await supabase.from("prendas")
    .select("id, categoria, nombre, subcategoria, foto, foto_recorte").in("id", c.prendas);
  const elegida = PRIORIDAD.map((cat) => (prendas ?? []).find((p) => p.categoria === cat)).find(Boolean);
  if (!elegida) throw new ErrorVisible("Este conjunto no tiene una prenda de arriba (camisa, blusa, vestido o abrigo) para probarte.", 400);

  const [persona, prenda] = await Promise.all([
    bajar(supabase, perfil.foto_cuerpo).then((b) => enLienzo(b)),
    bajar(supabase, elegida.foto_recorte ?? elegida.foto).then((b) => enLienzo(b, 768, 1024, 0.9)),
  ]);
  const descripcion = elegida.nombre || elegida.subcategoria || elegida.categoria;
  const resultado = await aJpeg(await probarPrenda(persona, prenda, descripcion));

  const ruta = `${uid}/pruebas/conjunto_${id}_${Date.now()}.jpg`;
  await subir(supabase, ruta, resultado, "image/jpeg");
  // La figura 3D anterior ya no corresponde a la nueva foto: se descarta.
  const { error } = await supabase.from("conjuntos").update({ prueba_foto: ruta, modelo_3d: null }).eq("id", id);
  if (error) { await borrar(supabase, ruta); throw new ErrorVisible("No se pudo guardar la foto.", 500); }
  await borrar(supabase, c.prueba_foto, c.modelo_3d);
  return { prueba_foto: ruta, prenda: descripcion };
}

// ---------------------------------------------------------------- Foto realista → figura 3D
async function figura(supabase: SupabaseClient, uid: string, id: string) {
  await perfilAceptado(supabase, uid);
  const c = await conjuntoDe(supabase, id);
  if (!c.prueba_foto) throw new ErrorVisible("Primero genera «Pruébamelo» para este conjunto.", 400);
  const glb = await modelo3D(await bajar(supabase, c.prueba_foto), tipoImagen(c.prueba_foto));
  const ruta = `${uid}/3d/conjunto_${id}_${Date.now()}.glb`;
  await subir(supabase, ruta, glb, "model/gltf-binary");
  const { error } = await supabase.from("conjuntos").update({ modelo_3d: ruta }).eq("id", id);
  if (error) { await borrar(supabase, ruta); throw new ErrorVisible("No se pudo guardar la figura 3D.", 500); }
  await borrar(supabase, c.modelo_3d);
  return { modelo_3d: ruta };
}

const TAREAS = { prenda: prenda3D, prueba, figura } as const;

servir(async (req) => {
  const { supabase, uid } = await usuarioDe(req);
  const { tipo, id } = await req.json().catch(() => ({}));
  if (!(tipo in TAREAS) || typeof id !== "string" || !/^[0-9a-f-]{36}$/i.test(id)) {
    throw new ErrorVisible("Solicitud inválida.");
  }
  await consumirCuota(supabase);

  const inicio = Date.now();
  let agotada = false;
  try {
    const resultado = await TAREAS[tipo as keyof typeof TAREAS](supabase, uid, id);
    return respuesta({ ...resultado, segundos: Math.round((Date.now() - inicio) / 1000) });
  } catch (e) {
    agotada = e instanceof ErrorVisible && e.estado === 429;
    throw e;
  } finally {
    // Uso aproximado de GPU (tiempo total de la generación); si la cuota ya estaba agotada no se gastó nada.
    if (!agotada) {
      await supabase.rpc("registrar_gpu", { p_tipo: tipo, p_segundos: (Date.now() - inicio) / 1000 })
        .then(({ error }) => error && console.warn("registrar_gpu:", error.message));
    }
  }
});
