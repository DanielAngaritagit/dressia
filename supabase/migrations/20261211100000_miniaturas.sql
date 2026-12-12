-- DRESSIA · Miniatura liviana de cada prenda (se genera en el dispositivo; Supabase cobra por transformar imágenes).
-- La cuadrícula, chips y collages usan la miniatura: menos datos descargados y dentro del plan gratis.
alter table public.prendas add column if not exists miniatura text;
