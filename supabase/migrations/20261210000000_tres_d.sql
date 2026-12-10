-- =====================================================================
-- DRESS3D · Fase 2/3: "Pruébamelo" (try-on), figura 3D y prendas en 3D
-- Las generaciones corren en Hugging Face (ZeroGPU) con un único token: la cuota
-- gratuita (~5 min de GPU al día) es COMPARTIDA por todos los usuarios de la app.
-- =====================================================================

alter table public.prendas   add column if not exists modelo_3d   text;   -- GLB en el bucket
alter table public.conjuntos add column if not exists prueba_foto text;   -- foto realista (try-on)
alter table public.conjuntos add column if not exists modelo_3d   text;   -- figura 3D del conjunto puesto
alter table public.perfiles  add column if not exists acepta_3d   timestamptz; -- aceptó enviar su foto a Hugging Face

-- ---------------------------------------------------------------- Uso de GPU (estimado)
create table if not exists public.uso_gpu (
    id       bigint generated always as identity primary key,
    usuario  uuid not null default auth.uid() references auth.users on delete cascade,
    tipo     text not null check (tipo in ('prenda', 'prueba', 'figura')),
    segundos numeric(6,1) not null check (segundos >= 0),
    creado   timestamptz not null default now()
);
create index if not exists uso_gpu_creado on public.uso_gpu (creado desc);
alter table public.uso_gpu enable row level security;   -- sin políticas: sólo vía funciones

create or replace function public.registrar_gpu(p_tipo text, p_segundos numeric) returns void
language sql security definer set search_path = public as $$
    insert into public.uso_gpu (usuario, tipo, segundos) values (auth.uid(), p_tipo, greatest(p_segundos, 0));
$$;

-- Segundos de GPU gastados por TODA la app en las últimas 24 h (la cuota de Hugging Face es por token).
create or replace function public.gpu_usada() returns numeric
language sql stable security definer set search_path = public as $$
    select coalesce(sum(segundos), 0) from public.uso_gpu where creado > now() - interval '24 hours';
$$;

revoke all on function public.registrar_gpu(text, numeric) from public, anon;
revoke all on function public.gpu_usada() from public, anon;
grant execute on function public.registrar_gpu(text, numeric) to authenticated;
grant execute on function public.gpu_usada() to authenticated;

-- ---------------------------------------------------------------- Bucket: admitir modelos 3D (GLB)
update storage.buckets
   set file_size_limit = 20971520,   -- 20 MB
       allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp', 'model/gltf-binary']
 where id = 'armario';
