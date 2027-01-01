-- A widget that was finished while its phone was away waits here. The phone
-- deletes its row once it has the widget, so only missed ones take up space,
-- and those go after 7 days.
create table if not exists public.kept_builds (
  user_id uuid not null references auth.users (id) on delete cascade,
  build_id uuid not null,
  created_at timestamptz not null default now(),
  -- The build is still going until this moment, unless the server stopped.
  waiting_until timestamptz not null default now(),
  stopped boolean not null default false,
  events jsonb not null default '[]'::jsonb,
  primary key (user_id, build_id)
);

create index if not exists kept_builds_created_idx on public.kept_builds (created_at);

alter table public.kept_builds enable row level security;
-- No policies: phones only use the two functions below.
revoke all on table public.kept_builds from public, anon, authenticated, service_role;
grant select on table public.kept_builds to service_role;

-- Returns false, and keeps nothing, once the person stopped the build.
create or replace function public.keep_build(p_user uuid, p_build uuid, p_events jsonb, p_seconds int)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  kept boolean;
begin
  delete from public.kept_builds where created_at < now() - interval '7 days';
  insert into public.kept_builds as k (user_id, build_id, events, waiting_until)
    values (p_user, p_build, p_events, now() + make_interval(secs => greatest(p_seconds, 0)))
    on conflict (user_id, build_id) do update
      set events = excluded.events, waiting_until = excluded.waiting_until
      where not k.stopped
    returning true into kept;
  return coalesce(kept, false);
end;
$$;
revoke all on function public.keep_build(uuid, uuid, jsonb, int) from public, anon, authenticated;
grant execute on function public.keep_build(uuid, uuid, jsonb, int) to service_role;

-- Null when there is no such build.
create or replace function public.read_build(p_build uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object('waiting', waiting_until > now(), 'events',
    case when waiting_until > now() then '[]'::jsonb else events end)
    from public.kept_builds
   where user_id = (select auth.uid()) and build_id = p_build and not stopped;
$$;
revoke all on function public.read_build(uuid) from public, anon, service_role;
grant execute on function public.read_build(uuid) to authenticated;

-- The phone has the widget, or the person pressed Stop. A stopped build leaves
-- a mark for the server, which can only be made for a build that exists.
create or replace function public.end_build(p_build uuid, p_stop boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_stop then
    update public.kept_builds set stopped = true, events = '[]'::jsonb
     where user_id = (select auth.uid()) and build_id = p_build;
  else
    delete from public.kept_builds where user_id = (select auth.uid()) and build_id = p_build;
  end if;
end;
$$;
revoke all on function public.end_build(uuid, boolean) from public, anon, service_role;
grant execute on function public.end_build(uuid, boolean) to authenticated;
