-- DRESSIA · Maleta inteligente: un plan por viaje (lo arma la IA con tu ropa y el clima del destino).
create table if not exists public.maletas (
    id        uuid primary key default gen_random_uuid(),
    usuario   uuid not null default auth.uid() references auth.users on delete cascade,
    destino   text not null check (char_length(destino) between 1 and 80),
    desde     date not null,
    hasta     date not null,
    planes    text[] not null default '{}',
    equipaje  text not null default 'cabina' check (equipaje in ('mochila', 'cabina', 'grande')),
    plan      jsonb not null,                   -- respuesta de la IA (prendas, looks por día, extras, clima…)
    marcadas  text[] not null default '{}',     -- lo que ya empacaste (ids de prenda o «extra:Texto»)
    creado    timestamptz not null default now(),
    check (hasta >= desde and hasta - desde <= 20),
    check (cardinality(marcadas) <= 200)
);
create index if not exists maletas_usuario on public.maletas (usuario, desde desc);
alter table public.maletas enable row level security;
drop policy if exists maletas_propias on public.maletas;
create policy maletas_propias on public.maletas for all to authenticated
    using (usuario = auth.uid()) with check (usuario = auth.uid());
