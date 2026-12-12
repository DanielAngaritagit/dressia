-- DRESSIA · «¿Cuál me pongo?»: el usuario pone 2–4 conjuntos a votación y comparte un enlace.
-- Los amigos votan SIN cuenta desde una página web; sólo la función «votar» (clave de servicio) escribe votos.
create table if not exists public.votaciones (
    id        uuid primary key default gen_random_uuid(),
    usuario   uuid not null default auth.uid() references auth.users on delete cascade,
    pregunta  text not null check (char_length(pregunta) between 1 and 120),
    -- [{ "nombre": text, "prendas": [uuid], "conjunto": uuid|null }]
    opciones  jsonb not null check (jsonb_typeof(opciones) = 'array' and jsonb_array_length(opciones) between 2 and 4),
    cierra    timestamptz not null default now() + interval '1 day',
    elegida   smallint check (elegida is null or elegida between 0 and 3), -- la que al final se puso
    creado    timestamptz not null default now()
);
create index if not exists votaciones_usuario on public.votaciones (usuario, creado desc);
alter table public.votaciones enable row level security;
drop policy if exists votaciones_propias on public.votaciones;
create policy votaciones_propias on public.votaciones for all to authenticated
    using (usuario = auth.uid()) with check (usuario = auth.uid());

create table if not exists public.votos (
    id          bigint generated always as identity primary key,
    votacion    uuid not null references public.votaciones on delete cascade,
    opcion      smallint not null check (opcion between 0 and 3),
    votante     text not null check (char_length(votante) between 8 and 64), -- id aleatorio del navegador
    nombre      text check (nombre is null or char_length(nombre) <= 40),
    comentario  text check (comentario is null or char_length(comentario) <= 140),
    creado      timestamptz not null default now(),
    unique (votacion, votante)
);
alter table public.votos enable row level security;
-- El dueño de la votación ve (y puede borrar) sus votos; nadie más los lee ni los escribe directamente.
drop policy if exists votos_del_dueno on public.votos;
create policy votos_del_dueno on public.votos for select to authenticated
    using (exists (select 1 from public.votaciones v where v.id = votacion and v.usuario = auth.uid()));
drop policy if exists votos_borrar_dueno on public.votos;
create policy votos_borrar_dueno on public.votos for delete to authenticated
    using (exists (select 1 from public.votaciones v where v.id = votacion and v.usuario = auth.uid()));

do $$ begin
    alter publication supabase_realtime add table public.votaciones;
exception when duplicate_object then null; end $$;
do $$ begin
    alter publication supabase_realtime add table public.votos;
exception when duplicate_object then null; end $$;
