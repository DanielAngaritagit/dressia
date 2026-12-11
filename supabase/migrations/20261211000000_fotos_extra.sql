-- DRESSIA · Fotos extra por prenda (espalda, detalle del estampado…): hasta 3, además de la principal.
alter table public.prendas add column if not exists fotos_extra text[] not null default '{}';
alter table public.prendas drop constraint if exists prendas_fotos_extra_max;
alter table public.prendas add constraint prendas_fotos_extra_max check (coalesce(array_length(fotos_extra, 1), 0) <= 3);
