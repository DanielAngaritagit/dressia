// Recibe la foto de una prenda y devuelve su ficha: categoría, colores, patrón, estilos, formalidad y clima.
import { consumirCuota, gemini, imagenDe, respuesta, servir, usuarioDe } from "../_compartido/ia.ts";

const CATEGORIAS = ["superior", "inferior", "vestido", "abrigo", "calzado", "bolso", "accesorio", "joyeria"];
const ESTILOS = ["casual", "formal", "deportivo", "elegante", "urbano", "bohemio", "minimalista", "clasico", "playero"];
const CLIMAS = ["calido", "templado", "frio", "lluvia"];
const MATERIALES = ["algodon", "denim", "lino", "lana", "punto", "seda", "satin", "cuero", "cuero sintetico", "gamuza",
  "terciopelo", "pana", "poliester", "nylon", "metal", "plastico", "otro"];
const AJUSTES = ["ajustado", "regular", "holgado"];

const esquema = {
  type: "OBJECT",
  properties: {
    es_prenda: { type: "BOOLEAN", description: "false si la foto no muestra ropa, calzado ni accesorios" },
    categoria: { type: "STRING", enum: CATEGORIAS },
    subcategoria: { type: "STRING", description: "p. ej. camiseta, jean, tenis, collar, reloj" },
    nombre: { type: "STRING", description: "nombre corto y descriptivo en español, máx. 5 palabras" },
    colores: { type: "ARRAY", items: { type: "STRING" }, description: "colores principales en español, del más al menos dominante (máx. 3)" },
    colores_hex: { type: "ARRAY", items: { type: "STRING" }, description: "hex #RRGGBB de cada color, mismo orden" },
    patron: { type: "STRING", description: "liso, rayas, cuadros, estampado, floral, animal print, denim, etc." },
    estilos: { type: "ARRAY", items: { type: "STRING", enum: ESTILOS } },
    formalidad: { type: "INTEGER", description: "1 muy informal … 5 muy formal" },
    temporadas: { type: "ARRAY", items: { type: "STRING", enum: CLIMAS }, description: "climas en los que es adecuada" },
    material: { type: "STRING", enum: MATERIALES, description: "material principal según textura, brillo y caída" },
    ajuste: { type: "STRING", enum: AJUSTES, description: "corte de la ropa; en calzado, bolsos, accesorios y joyería usa 'regular'" },
  },
  required: ["es_prenda", "categoria", "subcategoria", "nombre", "colores", "colores_hex", "patron", "estilos", "formalidad", "temporadas", "material", "ajuste"],
};

servir(async (req) => {
  const { supabase } = await usuarioDe(req);
  const cuerpo = await req.json().catch(() => ({}));
  // `imagenes`: varias fotos de la MISMA prenda (frente, espalda, detalle). `imagen`: versión anterior de la app.
  const fuentes: unknown[] = Array.isArray(cuerpo.imagenes) ? cuerpo.imagenes.slice(0, 4) : [cuerpo.imagen];
  const imgs = fuentes.map((x) => imagenDe(x)!);
  await consumirCuota(supabase);

  const ficha = await gemini<Record<string, unknown>>({
    instrucciones: "Eres un estilista profesional que cataloga prendas para un armario digital. " +
      "Responde sólo con datos observables en la foto, en español neutro. " +
      "Categorías: superior (camisetas, camisas, blusas, sacos de lana), inferior (pantalones, faldas, shorts), " +
      "vestido (vestidos y enterizos), abrigo (chaquetas, abrigos, blazers), calzado, bolso, " +
      "accesorio (gorras, cinturones, gafas, relojes, bufandas) y joyeria (anillos, collares, aretes, pulseras). " +
      "Colores: sólo los de la prenda (ignora el fondo, sombras y reflejos), con nombres precisos " +
      "(azul marino, verde oliva, beige, vinotinto…) y su hex aproximado bajo luz neutra. " +
      "Con los tonos claros sé fino: distingue 'blanco' (frío o neutro, tipo hoja de papel, hex ~#F7F7F5) de " +
      "'blanco hueso' (levemente amarillento o grisáceo, ~#EDE6D6), 'marfil' (~#F3EBD3), 'crema' (~#F1E3C0) y 'beige' (~#D9C7A7). " +
      "Para decidir, compara la prenda con lo que en la foto sea blanco de verdad (papel, pared, etiqueta, costuras) " +
      "y descuenta el tinte de la luz; si hay poca luz o mucha sobreexposición y no se puede asegurar, usa 'blanco'. " +
      "Lo mismo con negros y grises (negro vs. gris oscuro/carbón) y azules oscuros (azul marino vs. negro). " +
      "Nombre: tipo + rasgo distintivo + color (p. ej. 'Camisa de lino blanca', 'Jean recto azul claro'). " +
      "Si tiene estampado, logo o texto, el nombre lo menciona en pocas palabras para distinguirla de otras parecidas " +
      "(p. ej. 'Camiseta blanca estampado tigre', 'Camiseta blanca logo NASA'). " +
      "Si recibes varias fotos, son la MISMA prenda desde distintos ángulos (frente, espalda, detalle): combínalas en una sola ficha. " +
      "Formalidad: 1 deportivo/playa, 2 casual, 3 smart casual, 4 oficina formal, 5 gala.",
    texto: imgs.length > 1
      ? `Cataloga esta prenda. Las ${imgs.length} fotos son la misma prenda (la primera es la principal).`
      : "Cataloga la prenda o accesorio principal de esta foto.",
    imagenes: imgs,
    esquema,
    temperatura: 0.2,
  });

  if (ficha.es_prenda === false) {
    return respuesta({ error: "No parece una prenda ni un accesorio. Toma la foto de la prenda sola, sobre un fondo liso." }, 422);
  }
  const f = Math.round(Number(ficha.formalidad));
  ficha.formalidad = Math.min(5, Math.max(1, Number.isFinite(f) ? f : 2));
  return respuesta(ficha);
});
