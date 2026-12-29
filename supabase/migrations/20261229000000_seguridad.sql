-- Revisión de seguridad 2026-12-29 (avisos de Supabase).

-- 1. Funciones SECURITY DEFINER expuestas por /rest/v1/rpc.
--    crear_perfil y validar_invitado son de triggers: nadie tiene que poder llamarlas directo.
revoke execute on function public.crear_perfil() from public, anon, authenticated;
revoke execute on function public.validar_invitado() from public, anon, authenticated;
--    es_dueno sólo la usa la política de «invitados», que es para usuarios con sesión.
revoke execute on function public.es_dueno() from public, anon;
grant execute on function public.es_dueno() to authenticated;
--    consumir_ia la llama la Edge Function con el token del usuario: se queda para authenticated (ya sin anon).

-- 2. Políticas RLS: (select auth.uid()) se evalúa una vez por consulta y no por cada fila. Misma lógica.
alter policy perfiles_propios on public.perfiles using (id = (select auth.uid())) with check (id = (select auth.uid()));
alter policy prendas_propias on public.prendas using (usuario = (select auth.uid())) with check (usuario = (select auth.uid()));
alter policy conjuntos_propios on public.conjuntos using (usuario = (select auth.uid())) with check (usuario = (select auth.uid()));
alter policy valoraciones_propias on public.valoraciones using (usuario = (select auth.uid())) with check (usuario = (select auth.uid()));
alter policy usos_propios on public.usos using (usuario = (select auth.uid())) with check (usuario = (select auth.uid()));
alter policy votaciones_propias on public.votaciones using (usuario = (select auth.uid())) with check (usuario = (select auth.uid()));
alter policy maletas_propias on public.maletas using (usuario = (select auth.uid())) with check (usuario = (select auth.uid()));
alter policy votos_del_dueno on public.votos
    using (exists (select 1 from public.votaciones v where v.id = votos.votacion and v.usuario = (select auth.uid())));
alter policy votos_borrar_dueno on public.votos
    using (exists (select 1 from public.votaciones v where v.id = votos.votacion and v.usuario = (select auth.uid())));

-- 3. Índice para la llave foránea usos.conjunto (al borrar un look se busca por ella).
create index if not exists usos_conjunto on public.usos (conjunto);
