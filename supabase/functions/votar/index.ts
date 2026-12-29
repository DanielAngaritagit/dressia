// «¿Cuál me pongo?»: función PÚBLICA (sin sesión) que usa la página web votar.html.
//  - accion "ver":   devuelve la pregunta, las opciones con fotos (enlaces firmados por 1 día) y, si ya votaste
//                    o la votación cerró, el conteo.
//  - accion "votar": guarda (o cambia) el voto de este navegador.
// Sólo expone las prendas que el dueño puso en la votación. No usa IA: no gasta cuota de Gemini.
import { createClient } from "jsr:@supabase/supabase-js@2";
import { ErrorVisible, respuesta, servir } from "../_compartido/ia.ts";

const MAX_VOTOS = 300; // por votación: evita que un enlace filtrado llene la base
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
// De arriba abajo, como se ve el look puesto.
const ORDEN = ["abrigo", "superior", "vestido", "inferior", "calzado", "bolso", "accesorio", "joyeria"];

interface Opcion { nombre: string; prendas: string[]; conjunto?: string | null }
interface Votacion { id: string; usuario: string; pregunta: string; opciones: Opcion[]; cierra: string; elegida: number | null }

const texto = (v: unknown, max: number) => (typeof v === "string" ? v.trim().slice(0, max) : "") || null;

servir(async (req) => {
  const cuerpo = await req.json().catch(() => ({}));
  const id = String(cuerpo.id ?? "");
  const votante = typeof cuerpo.votante === "string" && /^[\w-]{8,64}$/.test(cuerpo.votante) ? cuerpo.votante : null;
  if (!UUID.test(id)) throw new ErrorVisible("Enlace no válido.", 404);

  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false },
  });
  const { data: v, error: errorV } = await db.from("votaciones").select("id, usuario, pregunta, opciones, cierra, elegida").eq("id", id)
    .maybeSingle<Votacion>();
  if (errorV) throw new Error("No se pudo leer la votación: " + errorV.message); // no es lo mismo que «no existe»
  if (!v) throw new ErrorVisible("Esta votación no existe o ya fue borrada.", 404);
  const cerrada = v.elegida !== null || new Date(v.cierra).getTime() <= Date.now();

  if (cuerpo.accion === "votar") {
    if (cerrada) throw new ErrorVisible("La votación ya cerró.", 409);
    if (!votante) throw new ErrorVisible("No se pudo identificar tu navegador. Recarga la página.");
    const opcion = Number(cuerpo.opcion);
    if (!Number.isInteger(opcion) || opcion < 0 || opcion >= v.opciones.length) throw new ErrorVisible("Elige una opción.");
    const { count } = await db.from("votos").select("id", { count: "exact", head: true }).eq("votacion", id);
    const { data: previo } = await db.from("votos").select("id").eq("votacion", id).eq("votante", votante).maybeSingle();
    if (!previo && (count ?? 0) >= MAX_VOTOS) throw new ErrorVisible("Esta votación ya recibió el máximo de votos.", 409);
    const { error } = await db.from("votos").upsert(
      { votacion: id, votante, opcion, nombre: texto(cuerpo.nombre, 40), comentario: texto(cuerpo.comentario, 140), creado: new Date().toISOString() },
      { onConflict: "votacion,votante" },
    );
    if (error) throw new Error("No se pudo guardar el voto: " + error.message);
  }

  // Prendas de las opciones (sólo del dueño de la votación) con su foto más liviana.
  const ids = [...new Set(v.opciones.flatMap((o) => o.prendas ?? []))].filter((x) => UUID.test(x));
  const { data: prendas, error: errorP } = await db.from("prendas").select("id, nombre, categoria, foto, foto_recorte, miniatura")
    .eq("usuario", v.usuario).in("id", ids.length ? ids : ["00000000-0000-0000-0000-000000000000"]);
  if (errorP) throw new Error("No se pudieron leer las prendas: " + errorP.message);
  const lista = prendas ?? [];
  const rutas = lista.map((p) => p.miniatura ?? p.foto_recorte ?? p.foto);
  const { data: firmadas } = rutas.length
    ? await db.storage.from("armario").createSignedUrls(rutas, 60 * 60 * 24)
    : { data: [] };
  const urlDe = new Map(lista.map((p, i) => [p.id, firmadas?.[i]?.signedUrl ?? null]));
  const porId = new Map(lista.map((p) => [p.id, p]));

  const { data: perfil } = await db.from("perfiles").select("nombre").eq("id", v.usuario).maybeSingle();
  // Las cuentas viejas guardaban como nombre la parte del correo antes de la @: eso NO se muestra a extraños.
  const { data: dueno } = await db.auth.admin.getUserById(v.usuario);
  const usuarioCorreo = (dueno?.user?.email ?? "").split("@")[0].toLowerCase();
  const nombreDueno = (perfil?.nombre ?? "").trim();
  const nombrePublico = !nombreDueno || nombreDueno.toLowerCase() === usuarioCorreo ? "" : nombreDueno.split(/\s+/)[0];
  const { data: votos, error: errorVotos } = await db.from("votos").select("opcion, votante, nombre, comentario").eq("votacion", id);
  if (errorVotos) throw new Error("No se pudieron leer los votos: " + errorVotos.message); // si no, se verían conteos en 0
  const mio = votante ? (votos ?? []).find((x) => x.votante === votante) : undefined;
  const conteo = v.opciones.map((_, i) => (votos ?? []).filter((x) => x.opcion === i).length);
  const verResultados = cerrada || !!mio; // antes de votar no se muestra quién va ganando (no influye)

  return respuesta({
    pregunta: v.pregunta,
    de: nombrePublico || "Tu amigo",
    cierra: v.cierra,
    cerrada,
    elegida: v.elegida,
    opciones: v.opciones.map((o) => ({
      nombre: o.nombre,
      prendas: (o.prendas ?? []).map((pid) => porId.get(pid)).filter((p) => !!p)
        .sort((a, b) => ORDEN.indexOf(a!.categoria) - ORDEN.indexOf(b!.categoria))
        .map((p) => ({ nombre: p!.nombre, url: urlDe.get(p!.id) })),
    })),
    mi_voto: mio ? { opcion: mio.opcion, nombre: mio.nombre, comentario: mio.comentario } : null,
    conteo: verResultados ? conteo : null,
    total: verResultados ? (votos ?? []).length : null,
  });
});
