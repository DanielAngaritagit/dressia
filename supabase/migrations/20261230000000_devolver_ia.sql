-- Si Gemini falla (saturado, límite por minuto, respuesta dañada) la consulta no debe contar en la cuota diaria.
-- Sólo la llama la Edge Function con la clave de servicio: el usuario no puede ejecutarla para resetear su cuota.
create or replace function public.devolver_ia(u uuid) returns void
language sql security definer set search_path = public as $$
    update public.uso_ia set llamadas = greatest(llamadas - 1, 0)
    where usuario = u and dia = (now() at time zone 'America/Bogota')::date;
$$;
revoke all on function public.devolver_ia(uuid) from public, anon, authenticated;
grant execute on function public.devolver_ia(uuid) to service_role;
