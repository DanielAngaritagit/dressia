-- =====================================================================
-- Armario digital · esquema de Supabase (Postgres)
-- Cada usuario sólo ve y modifica sus propios datos (Row Level Security).
-- El registro está cerrado: sólo pueden crear cuenta los correos de la tabla "invitados".
-- =====================================================================

-- ---------------------------------------------------------------- Invitaciones
create table if not exists public.invitados (
    email     text primary key check (email = lower(email)),
    es_dueno  boolean not null default false,
    creado    timestamptz not null default now()
);
alter table public.invitados enable row level security;

-- Función sin recursión para saber si quien llama es el dueño (se usa en políticas)
create or replace function public.es_dueno() returns boolean
language sql stable security definer set search_path = public as $$
    select exists (select 1 from public.invitados
                   where email = lower(coalesce(auth.jwt() ->> 'email', '')) and es_dueno);
$$;

drop policy if exists invitados_dueno on public.invitados;
create policy invitados_dueno on public.invitados for all to authenticated
    using (public.es_dueno()) with check (public.es_dueno());

-- Bloquea el registro de correos no invitados (se ejecuta antes de crear el usuario)
create or replace function public.validar_invitado() returns trigger
language plpgsql security definer set search_path = public as $$
begin
    if not exists (select 1 from public.invitados where email = lower(new.email)) then
        raise exception 'Este correo no tiene invitación al armario.';
    end if;
    return new;
end $$;
drop trigger if exists armario_validar_invitado on auth.users;
create trigger armario_validar_invitado before insert on auth.users
    for each row execute function public.validar_invitado();

-- ---------------------------------------------------------------- Perfil corporal
create table if not exists public.perfiles (
    id               uuid primary key references auth.users on delete cascade,
    nombre           text,
    altura_cm        smallint check (altura_cm between 80 and 250),
    peso_kg          numeric(5,1) check (peso_kg between 20 and 300),
    edad             smallint check (edad between 10 and 110),
    genero           text check (genero in ('femenino', 'masculino', 'otro')),
    estilos          text[] not null default '{}',
    foto_cuerpo      text,                     -- ruta en el bucket "armario"
    analisis         jsonb,                    -- tipo de cuerpo, subtono, paleta y consejos (IA)
    actualizado      timestamptz not null default now()
);
alter table public.perfiles enable row level security;
drop policy if exists perfiles_propios on public.perfiles;
create policy perfiles_propios on public.perfiles for all to authenticated
    using (id = auth.uid()) with check (id = auth.uid());

create or replace function public.crear_perfil() returns trigger
language plpgsql security definer set search_path = public as $$
begin
    insert into public.perfiles (id, nombre) values (new.id, split_part(new.email, '@', 1))
    on conflict (id) do nothing;
    return new;
end $$;
drop trigger if exists armario_crear_perfil on auth.users;
create trigger armario_crear_perfil after insert on auth.users
    for each row execute function public.crear_perfil();

-- ---------------------------------------------------------------- Prendas
create table if not exists public.prendas (
    id           uuid primary key default gen_random_uuid(),
    usuario      uuid not null default auth.uid() references auth.users on delete cascade,
    categoria    text not null check (categoria in
                   ('superior', 'inferior', 'vestido', 'abrigo', 'calzado', 'bolso', 'accesorio', 'joyeria')),
    subcategoria text,
    nombre       text,
    colores      text[] not null default '{}',     -- nombres en español
    colores_hex  text[] not null default '{}',
    patron       text,
    estilos      text[] not null default '{}',
    formalidad   smallint check (formalidad between 1 and 5),
    temporadas   text[] not null default '{}',
    foto         text not null,                    -- original comprimida
    foto_recorte text,                             -- PNG sin fondo
    favorita     boolean not null default false,
    veces_usada  integer not null default 0,
    creado       timestamptz not null default now()
);
create index if not exists prendas_usuario on public.prendas (usuario, categoria);
alter table public.prendas enable row level security;
drop policy if exists prendas_propias on public.prendas;
create policy prendas_propias on public.prendas for all to authenticated
    using (usuario = auth.uid()) with check (usuario = auth.uid());

-- ---------------------------------------------------------------- Conjuntos
create table if not exists public.conjuntos (
    id          uuid primary key default gen_random_uuid(),
    usuario     uuid not null default auth.uid() references auth.users on delete cascade,
    nombre      text not null,
    ocasion     text,
    prendas     uuid[] not null check (cardinality(prendas) between 1 and 10),
    explicacion text,
    origen      text not null default 'manual' check (origen in ('ia', 'manual')),
    creado      timestamptz not null default now()
);
create index if not exists conjuntos_usuario on public.conjuntos (usuario, creado desc);
alter table public.conjuntos enable row level security;
drop policy if exists conjuntos_propios on public.conjuntos;
create policy conjuntos_propios on public.conjuntos for all to authenticated
    using (usuario = auth.uid()) with check (usuario = auth.uid());

-- ---------------------------------------------------------------- Cuota diaria de IA por usuario
-- Protege la cuota gratuita de Gemini: cada llamada a la IA descuenta una unidad del día.
create table if not exists public.uso_ia (
    usuario  uuid not null references auth.users on delete cascade,
    dia      date not null default (now() at time zone 'America/Bogota')::date,
    llamadas integer not null default 0,
    primary key (usuario, dia)
);
alter table public.uso_ia enable row level security;   -- sin políticas: sólo vía la función

create or replace function public.consumir_ia(limite integer default 60) returns boolean
language plpgsql security definer set search_path = public as $$
declare usadas integer;
begin
    insert into public.uso_ia (usuario, llamadas) values (auth.uid(), 1)
    on conflict (usuario, dia) do update set llamadas = public.uso_ia.llamadas + 1
    returning llamadas into usadas;
    return usadas <= limite;
end $$;
revoke all on function public.consumir_ia(integer) from public, anon;
grant execute on function public.consumir_ia(integer) to authenticated;

-- ---------------------------------------------------------------- Fotos (bucket privado)
-- Rutas: <id del usuario>/prendas/<archivo> y <id del usuario>/cuerpo/<archivo>
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('armario', 'armario', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

drop policy if exists armario_fotos_propias on storage.objects;
create policy armario_fotos_propias on storage.objects for all to authenticated
    using (bucket_id = 'armario' and (storage.foldername(name))[1] = auth.uid()::text)
    with check (bucket_id = 'armario' and (storage.foldername(name))[1] = auth.uid()::text);

-- ---------------------------------------------------------------- Sincronización en vivo (PC ↔ celular)
do $$ begin
    alter publication supabase_realtime add table public.prendas, public.conjuntos, public.perfiles;
exception when duplicate_object then null; end $$;
