// Contexto que comparten el asesor (sugerir-conjuntos) y el chat (estilista):
// inventario con códigos cortos, perfil + análisis, clima real del día e historial de gustos.
import { ErrorVisible } from "./ia.ts";
import type { SupabaseClient } from "jsr:@supabase/supabase-js@2";

export interface Prenda {
  id: string; categoria: string; subcategoria: string | null; nombre: string | null; colores: string[];
  patron: string | null; estilos: string[]; formalidad: number | null; temporadas: string[];
  material: string | null; ajuste: string | null; veces_usada: number; favorita: boolean;
  estado?: string; // disponible | cesto | prestada
}

export interface Clima { lugar: string; tmin: number; tmax: number; lluvia: number; categoria: string; texto: string }

export interface Contexto {
  prendas: Prenda[];
  porId: Map<string, Prenda>;
  codigo: Map<string, string>;   // uuid → p1
  real: Map<string, string>;     // p1 → uuid
  inventario: Record<string, unknown>[];
  persona: Record<string, unknown>;
  clima: Clima | null;
  gustos: { guardados: string[][]; descartados: string[][]; usados_semana: string[][] };
}

/** Clima de hoy en la ciudad del perfil (Open-Meteo: gratis y sin clave). null si no se puede. */
export async function climaDe(ciudad: string | null | undefined): Promise<Clima | null> {
  if (!ciudad?.trim()) return null;
  const conTiempo = (url: string) => fetch(url, { signal: AbortSignal.timeout(5000) }).then((r) => (r.ok ? r.json() : null));
  try {
    const geo = await conTiempo(`https://geocoding-api.open-meteo.com/v1/search?count=1&language=es&name=${encodeURIComponent(ciudad.trim())}`);
    const lugar = geo?.results?.[0];
    if (!lugar) return null;
    const p = await conTiempo(
      `https://api.open-meteo.com/v1/forecast?latitude=${lugar.latitude}&longitude=${lugar.longitude}` +
        "&daily=temperature_2m_max,temperature_2m_min,precipitation_probability_max&timezone=auto&forecast_days=1",
    );
    const d = p?.daily;
    if (!d) return null;
    const tmax = Math.round(d.temperature_2m_max[0]), tmin = Math.round(d.temperature_2m_min[0]);
    const lluvia = Math.round(d.precipitation_probability_max?.[0] ?? 0);
    const media = (tmax + tmin) / 2;
    const categoria = lluvia >= 60 ? "lluvia" : media >= 24 ? "calido" : media >= 15 ? "templado" : "frio";
    const nombre = [lugar.name, lugar.country].filter(Boolean).join(", ");
    return { lugar: nombre, tmin, tmax, lluvia, categoria, texto: `${lugar.name}: ${tmin}–${tmax} °C, ${lluvia} % de lluvia` };
  } catch {
    return null;
  }
}

export interface DiaClima { fecha: string; tmin: number; tmax: number; lluvia: string; estimado: boolean }

const sumarDias = (iso: string, n: number) => new Date(Date.parse(iso + "T00:00:00Z") + n * 864e5).toISOString().slice(0, 10);
const haceUnAno = (iso: string) => {
  const [a, m, d] = iso.split("-");
  return `${Number(a) - 1}-${m}-${m === "02" && d === "29" ? "28" : d}`;
};

/** Clima día por día de un viaje (Open-Meteo, gratis): pronóstico real para los próximos 16 días y,
 *  más allá, lo que hizo en esas mismas fechas el año pasado (marcado como estimado). */
export async function climaViaje(destino: string, desde: string, hasta: string): Promise<{ lugar: string; dias: DiaClima[] } | null> {
  const conTiempo = (url: string) => fetch(url, { signal: AbortSignal.timeout(6000) }).then((r) => (r.ok ? r.json() : null)).catch(() => null);
  const geo = await conTiempo(`https://geocoding-api.open-meteo.com/v1/search?count=1&language=es&name=${encodeURIComponent(destino.trim())}`);
  const sitio = geo?.results?.[0];
  if (!sitio) return null;
  const lugar = [sitio.name, sitio.admin1 !== sitio.name ? sitio.admin1 : null, sitio.country].filter(Boolean).join(", ");
  const coords = `latitude=${sitio.latitude}&longitude=${sitio.longitude}&timezone=auto`;
  const hoy = new Date().toISOString().slice(0, 10);
  const finPronostico = sumarDias(hoy, 15);
  const porFecha = new Map<string, DiaClima>();

  // Tramo con pronóstico real (los días que vengan vacíos se completan abajo)
  const pIni = desde > hoy ? desde : hoy, pFin = hasta < finPronostico ? hasta : finPronostico;
  if (pIni <= pFin) {
    const r = await conTiempo(`https://api.open-meteo.com/v1/forecast?${coords}&start_date=${pIni}&end_date=${pFin}` +
      "&daily=temperature_2m_max,temperature_2m_min,precipitation_probability_max");
    const d = r?.daily;
    d?.time?.forEach((f: string, i: number) => {
      if (d.temperature_2m_max[i] == null || d.temperature_2m_min[i] == null) return;
      porFecha.set(f, {
        fecha: f, tmin: Math.round(d.temperature_2m_min[i]), tmax: Math.round(d.temperature_2m_max[i]),
        lluvia: `${Math.round(d.precipitation_probability_max?.[i] ?? 0)} %`, estimado: false,
      });
    });
  }
  // Días sin pronóstico: mismas fechas del año pasado
  const todas: string[] = [];
  for (let f = desde; f <= hasta; f = sumarDias(f, 1)) todas.push(f);
  const faltan = todas.filter((f) => !porFecha.has(f));
  if (faltan.length) {
    const aIni = faltan[0], aFin = faltan[faltan.length - 1];
    const r = await conTiempo(`https://archive-api.open-meteo.com/v1/archive?${coords}&start_date=${haceUnAno(aIni)}` +
      `&end_date=${haceUnAno(aFin)}&daily=temperature_2m_max,temperature_2m_min,precipitation_sum`);
    const d = r?.daily;
    const pasado = new Map<string, number>((d?.time ?? []).map((f: string, i: number) => [f, i]));
    for (const fecha of faltan) {
      const i = pasado.get(haceUnAno(fecha));
      if (i === undefined || d.temperature_2m_max[i] == null) continue;
      const mm = Math.round((d.precipitation_sum?.[i] ?? 0) * 10) / 10;
      porFecha.set(fecha, {
        fecha, tmin: Math.round(d.temperature_2m_min[i]), tmax: Math.round(d.temperature_2m_max[i]),
        lluvia: mm >= 1 ? `${mm} mm` : "seco", estimado: true,
      });
    }
  }
  const dias = todas.map((f) => porFecha.get(f)).filter((x): x is DiaClima => !!x);
  return { lugar, dias };
}

/** Reúne todo lo que la IA necesita saber del usuario. */
export async function contextoDe(
  supabase: SupabaseClient,
  uid: string,
  opciones: { clima?: boolean; todas?: boolean } = {},
): Promise<Contexto> {
  let consultaPrendas = supabase.from("prendas")
    .select("id, categoria, subcategoria, nombre, colores, patron, estilos, formalidad, temporadas, material, ajuste, veces_usada, favorita, estado")
    .eq("usuario", uid);
  // Para sugerir sólo cuenta lo disponible (no lo que está en el cesto o prestado); `todas` = todo lo que posee.
  if (!opciones.todas) consultaPrendas = consultaPrendas.eq("estado", "disponible");
  const haceUnaSemana = new Date(Date.now() - 7 * 864e5).toISOString().slice(0, 10);
  const [prendasR, perfilR, conjuntosR, valoracionesR, usosR] = await Promise.all([
    consultaPrendas.limit(300),
    supabase.from("perfiles").select("altura_cm, peso_kg, edad, genero, estilos, analisis, ciudad").eq("id", uid).maybeSingle(),
    supabase.from("conjuntos").select("prendas").eq("usuario", uid).order("creado", { ascending: false }).limit(30),
    supabase.from("valoraciones").select("prendas, gusta").eq("usuario", uid).eq("gusta", false)
      .order("creado", { ascending: false }).limit(40),
    // Lo que se puso esta semana (historial): para no repetirlo
    supabase.from("usos").select("prendas").eq("usuario", uid).gte("fecha", haceUnaSemana).limit(30),
  ]);
  if (prendasR.error) throw new Error(prendasR.error.message);
  // Sin perfil (colorimetría, cuerpo, ciudad) la IA aconsejaría a ciegas: mejor fallar con un mensaje claro.
  if (perfilR.error) {
    console.error("contextoDe perfiles:", perfilR.error.message);
    throw new ErrorVisible("No se pudo leer tu perfil. Intenta de nuevo en un momento.", 500);
  }
  // El historial y los gustos sólo afinan la sugerencia: si fallan se sigue, pero queda en el log.
  for (const [tabla, r] of [["conjuntos", conjuntosR], ["valoraciones", valoracionesR], ["usos", usosR]] as const) {
    if (r.error) console.error(`contextoDe ${tabla}:`, r.error.message);
  }

  const prendas = (prendasR.data ?? []) as Prenda[];
  // Códigos cortos (p1, p2…) en lugar de UUID: menos tokens y menos errores de la IA al copiarlos.
  const codigo = new Map<string, string>(), real = new Map<string, string>();
  prendas.forEach((p, i) => { codigo.set(p.id, `p${i + 1}`); real.set(`p${i + 1}`, p.id); });

  const inventario = prendas.map((p) => ({
    c: codigo.get(p.id), cat: p.categoria, tipo: p.subcategoria, nombre: p.nombre, colores: p.colores,
    patron: p.patron, material: p.material, ajuste: p.ajuste, estilos: p.estilos, formalidad: p.formalidad,
    clima: p.temporadas, usos: p.veces_usada, favorita: p.favorita || undefined,
    estado: p.estado && p.estado !== "disponible" ? p.estado : undefined,
  }));

  const aCodigos = (filas: { prendas: string[] }[] | null) =>
    (filas ?? []).map((f) => f.prendas.map((id) => codigo.get(id)).filter((c): c is string => !!c)).filter((l) => l.length > 0);

  const perfil = (perfilR.data ?? {}) as {
    altura_cm?: number; peso_kg?: number; edad?: number; genero?: string; estilos?: string[];
    analisis?: Record<string, unknown>; ciudad?: string;
  };
  const analisis = (perfil as { analisis?: Record<string, unknown> }).analisis ?? null;
  const persona: Record<string, unknown> = {
    altura_cm: perfil.altura_cm, peso_kg: perfil.peso_kg, edad: perfil.edad, genero: perfil.genero,
    estilos_preferidos: perfil.estilos,
    ...(analisis
      ? {
        tipo_cuerpo: analisis.tipo_cuerpo, subtono: analisis.subtono, contraste: analisis.contraste,
        estacion: analisis.estacion, subestacion: analisis.subestacion, metales: analisis.metales,
        paleta: (analisis.paleta as { nombre: string }[] | undefined)?.map((c) => c.nombre),
        colores_evitar: analisis.colores_evitar, siluetas: analisis.siluetas,
      }
      : {}),
  };

  return {
    prendas,
    porId: new Map(prendas.map((p) => [p.id, p])),
    codigo,
    real,
    inventario,
    persona,
    clima: opciones.clima ? await climaDe((perfil as { ciudad?: string }).ciudad) : null,
    gustos: {
      guardados: aCodigos(conjuntosR.data),
      descartados: aCodigos(valoracionesR.data),
      usados_semana: aCodigos(usosR.data),
    },
  };
}

/** ¿Las prendas forman un conjunto vestible? (superior + inferior, o vestido; como máximo un calzado/abrigo/bolso). */
export function esConjuntoValido(ids: string[], porId: Map<string, Prenda>): boolean {
  const cats = ids.map((id) => porId.get(id)?.categoria).filter(Boolean) as string[];
  const base = cats.includes("vestido") || (cats.includes("superior") && cats.includes("inferior"));
  const unicos = ["calzado", "abrigo", "bolso", "vestido", "inferior"].every((k) => cats.filter((x) => x === k).length <= 1);
  return base && unicos;
}

/** Convierte códigos (p1…) devueltos por la IA en ids reales, sin duplicados ni inventos. */
export function idsDe(codigos: unknown, real: Map<string, string>): string[] {
  if (!Array.isArray(codigos)) return [];
  return [...new Set(codigos.map((x) => real.get(String(x).trim().toLowerCase())).filter((x): x is string => !!x))];
}
