-- =====================================================================
-- DRESS3D · «Verme con este conjunto»: imagen realista del usuario con TODAS las prendas
-- (Qwen-Image-Edit en Hugging Face, gratis con cuota diaria compartida).
-- =====================================================================

alter table public.conjuntos add column if not exists prueba_foto text;       -- imagen generada (bucket)
alter table public.perfiles  add column if not exists acepta_imagen timestamptz; -- aceptó enviar su foto a Hugging Face
