-- The caller can request only its own random ID, never supply a deletion target.
create or replace function public.sill_analytics_identity()
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  owner_id uuid := auth.uid();
  analytics_id text;
begin
  if owner_id is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  insert into public.posthog_identity_mappings (user_id, distinct_id)
    values (owner_id, 'sill_' || gen_random_uuid()::text)
    on conflict (user_id) do nothing;
  select distinct_id into strict analytics_id
    from public.posthog_identity_mappings where user_id = owner_id;
  return analytics_id;
end;
$$;
revoke all on function public.sill_analytics_identity() from public, anon;
grant execute on function public.sill_analytics_identity() to authenticated;
