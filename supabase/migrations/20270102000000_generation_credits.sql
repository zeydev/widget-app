-- Generation credits and usage for generate-widget and edit-widget.
--
-- The edge functions call these as the service role. Clients never write
-- credits or usage, and a client can read only its own credit row.
--
-- New users start at 0 credits. Free tier amounts and prices are decided
-- later. Nothing is seeded here. grant_generation_credits is a placeholder for
-- tests and for the future paywall; it is also service role only.

create table if not exists public.generation_usage (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  kind text not null check (kind in ('generate', 'edit', 'repair')),
  ok boolean not null default false
);

alter table public.generation_usage enable row level security;
revoke all on table public.generation_usage from public, anon, authenticated, service_role;
-- Only the service role reads and writes usage. RLS stays enabled with no
-- policies, so no client path exists even if a grant is added by mistake.
grant select, insert, update on table public.generation_usage to service_role;

revoke all on sequence public.generation_usage_id_seq from public, anon, authenticated, service_role;
grant usage, select on sequence public.generation_usage_id_seq to service_role;

create index if not exists generation_usage_user_created_idx
  on public.generation_usage (user_id, created_at desc);

create table if not exists public.generation_credits (
  user_id uuid primary key references auth.users (id) on delete cascade,
  balance int not null default 0 check (balance >= 0),
  updated_at timestamptz not null default now()
);

alter table public.generation_credits enable row level security;
revoke all on table public.generation_credits from public, anon, authenticated, service_role;
grant select on table public.generation_credits to authenticated;
grant select, insert, update on table public.generation_credits to service_role;

drop policy if exists "generation_credits_select_own" on public.generation_credits;
create policy "generation_credits_select_own" on public.generation_credits
  for select to authenticated
  using (
    (select auth.uid()) = user_id
    and coalesce(((select auth.jwt()) ->> 'is_anonymous')::boolean, false) = false
  );

-- Consumes one credit and enforces a rolling rate limit. The credit row lock
-- serializes parallel calls for the same user, so the usage count cannot
-- race past the limit. The usage row is inserted here, which means an attempt
-- counts against the limit even when generation later fails. The handler
-- updates ok when the attempt finishes, using the returned usage_id.
--
-- The kind parameter has a default so a caller can use the documented
-- consume_generation_credit(p_user) form when the kind is not needed.
create or replace function public.consume_generation_credit(
  p_user uuid,
  p_kind text default 'generate'
)
returns table (ok boolean, reason text, retry_after_seconds int, usage_id bigint)
language plpgsql
security definer
set search_path = ''
as $$
declare
  updated_rows int;
  minute_calls int;
  day_calls int;
  wait_seconds int;
  new_usage_id bigint;
begin
  if p_user is null then
    raise exception 'user is required' using errcode = '22023';
  end if;
  if p_kind is null or p_kind not in ('generate', 'edit', 'repair') then
    raise exception 'invalid generation kind' using errcode = '22023';
  end if;

  update public.generation_credits as c
     set balance = c.balance - 1,
         updated_at = pg_catalog.now()
   where c.user_id = p_user
     and c.balance > 0;
  get diagnostics updated_rows = row_count;

  if updated_rows = 0 then
    return query select false, 'out_of_credits'::text, null::int, null::bigint;
    return;
  end if;

  select pg_catalog.count(*)::int
    into minute_calls
    from public.generation_usage as u
   where u.user_id = p_user
     and u.created_at > pg_catalog.now() - interval '1 minute';

  if minute_calls >= 10 then
    select pg_catalog.greatest(
             1,
             pg_catalog.ceil(
               pg_catalog.date_part(
                 'epoch',
                 pg_catalog.min(u.created_at) + interval '1 minute' - pg_catalog.now()
               )
             )::int
           )
      into wait_seconds
      from public.generation_usage as u
     where u.user_id = p_user
       and u.created_at > pg_catalog.now() - interval '1 minute';

    update public.generation_credits as c
       set balance = c.balance + 1,
           updated_at = pg_catalog.now()
     where c.user_id = p_user;

    return query select false, 'rate_limited'::text, wait_seconds, null::bigint;
    return;
  end if;

  select pg_catalog.count(*)::int
    into day_calls
    from public.generation_usage as u
   where u.user_id = p_user
     and u.created_at > pg_catalog.now() - interval '1 day';

  if day_calls >= 200 then
    select pg_catalog.greatest(
             1,
             pg_catalog.ceil(
               pg_catalog.date_part(
                 'epoch',
                 pg_catalog.min(u.created_at) + interval '1 day' - pg_catalog.now()
               )
             )::int
           )
      into wait_seconds
      from public.generation_usage as u
     where u.user_id = p_user
       and u.created_at > pg_catalog.now() - interval '1 day';

    update public.generation_credits as c
       set balance = c.balance + 1,
           updated_at = pg_catalog.now()
     where c.user_id = p_user;

    return query select false, 'rate_limited'::text, wait_seconds, null::bigint;
    return;
  end if;

  insert into public.generation_usage (user_id, kind, ok)
  values (p_user, p_kind, false)
  returning id into new_usage_id;

  return query select true, null::text, null::int, new_usage_id;
end;
$$;

create or replace function public.refund_generation_credit(p_user uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_user is null then
    raise exception 'user is required' using errcode = '22023';
  end if;
  update public.generation_credits as c
     set balance = c.balance + 1,
         updated_at = pg_catalog.now()
   where c.user_id = p_user;
end;
$$;

-- Placeholder for tests and the future paywall. There is no client path.
create or replace function public.grant_generation_credits(p_user uuid, p_amount int)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_user is null then
    raise exception 'user is required' using errcode = '22023';
  end if;
  if p_amount is null or p_amount <= 0 or p_amount > 100000 then
    raise exception 'amount must be between 1 and 100000' using errcode = '22023';
  end if;

  insert into public.generation_credits as c (user_id, balance, updated_at)
  values (p_user, p_amount, pg_catalog.now())
  on conflict (user_id) do update
    set balance = pg_catalog.least(c.balance + excluded.balance, 100000),
        updated_at = pg_catalog.now();
end;
$$;

revoke all on function public.consume_generation_credit(uuid, text)
  from public, anon, authenticated, service_role;
revoke all on function public.refund_generation_credit(uuid)
  from public, anon, authenticated, service_role;
revoke all on function public.grant_generation_credits(uuid, int)
  from public, anon, authenticated, service_role;

grant execute on function public.consume_generation_credit(uuid, text) to service_role;
grant execute on function public.refund_generation_credit(uuid) to service_role;
grant execute on function public.grant_generation_credits(uuid, int) to service_role;
