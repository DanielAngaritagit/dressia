-- =====================================================================
-- DRESS3D · Se retira el 3D / «Pruébamelo» y se amplía la IA del asesor
-- =====================================================================

-- ---------------------------------------------------------------- Retiro del 3D
alter table public.prendas   drop column if exists modelo_3d;
alter table public.conjuntos drop column if exists prueba_foto;
alter table public.conjuntos drop column if exists modelo_3d;
alter table public.perfiles  drop column if exists acepta_3d;
drop function if exists public.registrar_gpu(text, numeric);
drop function if exists public.gpu_usada();
drop table if exists public.uso_gpu;

update storage.buckets
   set file_size_limit = 5242880,
       allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp']
 where id = 'armario';

-- ---------------------------------------------------------------- Fichas más completas
alter table public.prendas add column if not exists material text;   -- algodón, denim, lino, cuero…
alter table public.prendas add column if not exists ajuste   text;   -- ajustado, regular, holgado
do $$ begin
    alter table public.prendas add constraint prendas_ajuste_valido
        check (ajuste is null or ajuste in ('ajustado', 'regular', 'holgado'));
exception when duplicate_object then null; end $$;

-- Ciudad para consultar el clima real del día (Open-Meteo, sin clave).
alter table public.perfiles add column if not exists ciudad text check (ciudad is null or char_length(ciudad) <= 80);

-- ---------------------------------------------------------------- Lo que te gusta y lo que no
-- Cada deslizamiento del carrusel del asesor: el asesor aprende a no repetir lo que descartaste.
create table if not exists public.valoraciones (
    id       bigint generated always as identity primary key,
    usuario  uuid not null default auth.uid() references auth.users on delete cascade,
    prendas  uuid[] not null check (cardinality(prendas) between 1 and 10),
    gusta    boolean not null,
    ocasion  text,
    creado   timestamptz not null default now()
);
create index if not exists valoraciones_usuario on public.valoraciones (usuario, creado desc);
alter table public.valoraciones enable row level security;
drop policy if exists valoraciones_propias on public.valoraciones;
create policy valoraciones_propias on public.valoraciones for all to authenticated
    using (usuario = auth.uid()) with check (usuario = auth.uid());
