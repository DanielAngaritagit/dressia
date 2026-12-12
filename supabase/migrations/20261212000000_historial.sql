-- DRESSIA · Historial de lo que te pusiste: un registro por look (puede haber varios el mismo día).
create table if not exists public.usos (
    id        bigint generated always as identity primary key,
    usuario   uuid not null default auth.uid() references auth.users on delete cascade,
    fecha     date not null default current_date,
    prendas   uuid[] not null check (cardinality(prendas) between 1 and 12),
    conjunto  uuid references public.conjuntos on delete set null,
    nombre    text check (nombre is null or char_length(nombre) <= 80),
    con       text check (con is null or char_length(con) <= 80), -- dónde o con quién (para no repetir)
    creado    timestamptz not null default now()
);
create index if not exists usos_usuario_fecha on public.usos (usuario, fecha desc);
alter table public.usos enable row level security;
drop policy if exists usos_propios on public.usos;
create policy usos_propios on public.usos for all to authenticated
    using (usuario = auth.uid()) with check (usuario = auth.uid());

do $$ begin
    alter publication supabase_realtime add table public.usos;
exception when duplicate_object then null; end $$;
