-- DRESSIA · Estado de cada prenda: disponible, en el cesto (lavándose) o prestada (a quién).
-- El asesor y el estilista sólo usan las disponibles.
alter table public.prendas add column if not exists estado text not null default 'disponible';
alter table public.prendas drop constraint if exists prendas_estado_valido;
alter table public.prendas add constraint prendas_estado_valido check (estado in ('disponible', 'cesto', 'prestada'));
alter table public.prendas add column if not exists prestada_a text;
alter table public.prendas drop constraint if exists prendas_prestada_a_largo;
alter table public.prendas add constraint prendas_prestada_a_largo check (prestada_a is null or char_length(prestada_a) <= 60);
