-- El perfil nuevo ya no toma como nombre la parte del correo antes de la @: se usa el nombre de la
-- cuenta (Google) si existe; si no, queda vacío y la app pregunta «¿Cómo te llamas?».
create or replace function public.crear_perfil() returns trigger
language plpgsql security definer set search_path = public as $$
begin
    insert into public.perfiles (id, nombre)
    values (new.id, nullif(trim(coalesce(new.raw_user_meta_data->>'given_name', new.raw_user_meta_data->>'full_name', '')), ''))
    on conflict (id) do nothing;
    return new;
end $$;
