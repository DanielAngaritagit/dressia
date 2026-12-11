# DRESSIA

Armario digital con asesor de moda. App de **Android** y versión **web para el PC** (sólo el dueño),
sincronizadas en vivo con Supabase. Uso privado: el dueño y los amigos que él invite.
En **iPhone** se usa la versión web: Safari → *Compartir* → *Añadir a pantalla de inicio* (no hay app nativa: exigiría Mac y cuenta de Apple Developer de pago).

**Funciones**
- Subir prendas y accesorios: el fondo se quita **en el dispositivo** (Android: ML Kit; web: modelo en el navegador)
  y la IA llena la ficha (categoría, colores, patrón, tela, corte, estilo, formalidad, clima). Los colores se
  **miden en la foto** recortada para que coincidan con la prenda real. Todo editable.
- Perfil: altura, peso, edad, ciudad, estilos y foto de cuerpo completo opcional → **análisis de estilo** con IA
  (tipo de cuerpo, subtono, **estación de colorimetría**, paleta, metales, cortes que favorecen, consejos).
- **Asesor**: eliges ocasión, clima (o el **clima real de hoy** en tu ciudad, vía Open-Meteo) y, si quieres, una
  prenda "ancla"; la IA arma conjuntos **sólo con tu ropa** y los recorres en un carrusel (derecha = guardar,
  izquierda = descartar). **Aprende**: no repite lo que guardaste ni lo que descartaste y rota las prendas poco usadas.
  Cada propuesta indica su armonía de color. También se puede armar a mano.
- **Estilista (chat)**: preguntas libres respondidas con tus prendas; si arma un conjunto completo, se guarda con un toque.
- **Verme con este conjunto**: la app arma tus fotos (cuerpo + prendas, numeradas) y una instrucción detallada
  para pedirle la imagen a Gemini, ChatGPT u otra IA (compartir en Android; compartir o descargar en la web).
  La imagen resultante se puede subir y queda guardada con el conjunto.
- Conjuntos guardados, "lo usé hoy", favoritas, búsqueda y filtros.

Se probó un probador virtual y vista 3D con modelos gratuitos de Hugging Face (2026-12); se retiró por calidad
insuficiente en el plan gratuito. Generar la imagen en el servidor (Qwen-Image-Edit) tampoco cabía en la cuota
gratis de GPU, por eso la imagen se pide a la IA que el usuario ya usa.

## Arquitectura

```
App Android ─────┐                     ┌─ Postgres (prendas, conjuntos, perfiles, invitados) con RLS
(Firebase App    │                     ├─ Storage privado "armario" (fotos)
 Distribution)   ├── Supabase ─────────┼─ Realtime (PC ↔ celular en vivo)
Web PC ──────────┘   (gratis)          └─ Edge Functions ──► Gemini (la clave vive sólo aquí)
(Render, sitio estático)
```

| Servicio | Para qué | Por qué |
|---|---|---|
| Supabase | Datos, fotos, login, sincronización e IA | Único gratuito sin tarjeta que guarda fotos y sincroniza en vivo |
| Firebase App Distribution | Instalar y actualizar la APK en el celular | Igual que Visión, en un proyecto propio (`mi-armario-54770`, grupo «yo») |
| Render (sitio estático) | Versión web: PC del dueño e invitados con iPhone | Los sitios estáticos de Render no se duermen |

Firebase Storage y Cloud Functions exigen el plan de pago desde 2024, por eso las fotos y la IA van en Supabase.
Supabase gratis pausa el proyecto tras 7 días sin uso; se reactiva con un clic en su panel.

- Cada usuario sólo ve lo suyo (Row Level Security). El registro sólo admite correos de la tabla `invitados`.
- App y web admiten a cualquier invitado. `CORREO_DUENO` sólo define quién ve la sección **Invitados** en el Perfil.
- Cuota de IA por usuario: 60 consultas al día (`IA_LIMITE_DIARIO`), para no agotar el plan gratuito de Gemini.

## Puesta en marcha

1. **Supabase** → New project (región East US). En **SQL Editor** ejecute
   `supabase/migrations/20261209000000_armario.sql` y luego invítese como dueño:
   ```sql
   insert into public.invitados (email, es_dueno) values ('su-correo@gmail.com', true);
   ```
2. **Authentication → Sign In / Providers → Email**: desactive **Confirm email** (uso entre amigos invitados;
   el correo integrado de Supabase sólo envía 2 mensajes por hora).
3. **Funciones de IA** (una sola vez, desde esta carpeta):
   ```bash
   npx supabase login
   npx supabase functions deploy clasificar-prenda analizar-perfil sugerir-conjuntos --project-ref SU_REF --no-verify-jwt
   ```
   (`--no-verify-jwt`: con las claves nuevas de Supabase la sesión se valida dentro de cada función con
   `auth.getUser()`; sin token válido responden 401) y en **Edge Functions → Secrets** agregue `GEMINI_API_KEY` (de https://aistudio.google.com/apikey).
   Opcionales: `GEMINI_MODEL` (por defecto `gemini-2.5-flash`) e `IA_LIMITE_DIARIO`.
4. Copie `config.example.json` a `config.json` y complételo (URL y clave **Publishable** (`sb_publishable_…`, nunca la *secret*) de
   **Project Settings → API**, y su correo).
5. **PC en Render:** New → Blueprint → este repositorio (lee `render.yaml`) y complete `SUPABASE_URL`,
   `SUPABASE_PUBLISHABLE_KEY` y `CORREO_DUENO`. El build descarga Flutter y compila la web (unos minutos).
   En Chrome/Edge: menú → *Instalar app* para tenerla como aplicación.
   Prueba local sin Render: `./compilar-web.ps1` → http://localhost/armario-web/
6. **Celular:** `./compilar-android.ps1` → sube la APK a Firebase App Distribution (App Tester avisa la
   actualización) y deja una copia `DRESSIA.apk` en OneDrive.

## Desarrollo

```bash
flutter analyze && flutter test
npx deno check supabase/functions/*/index.ts
```

Librerías de terceros relevantes: `@imgly/background-removal` (AGPL-3.0; uso personal) para quitar fondos en la web,
`google_mlkit_subject_segmentation` en Android.
