-- A first-widget preview is separate from paid credits and never grants access.
alter table public.generation_usage
  add column if not exists onboarding_preview boolean not null default false;

create or replace function public.reserve_onboarding_preview(p_user uuid, p_kind text)
returns table (ok boolean, reason text, retry_after_seconds int, usage_id bigint)
language plpgsql
security definer
set search_path = ''
as $$
declare
  created boolean;
  edits int;
  reserved bigint;
begin
  if p_user is null or p_kind is null or p_kind not in ('generate', 'edit') then
    raise exception 'invalid preview request' using errcode = '22023';
  end if;

  -- Serialize with other previews and paid requests without granting a credit.
  insert into public.generation_credits(user_id, balance) values (p_user, 0)
    on conflict (user_id) do nothing;
  perform 1 from public.generation_credits where user_id = p_user for update;

  -- A former subscriber cannot start onboarding again to bypass expiry.
  if exists (select 1 from public.user_entitlements where user_id = p_user) then
    return query select false, 'subscription_required'::text, null::int, null::bigint;
    return;
  end if;

  -- A failed attempt or a clarification releases its slot but still counts
  -- towards rate limits. Abandoned requests time out after the client deadline.
  select coalesce(bool_or(u.kind = 'generate' and u.ok), false),
         count(*) filter (where u.kind = 'edit' and u.ok)
    into created, edits
    from public.generation_usage u
   where u.user_id = p_user and u.onboarding_preview;

  if (p_kind = 'generate' and created) or (p_kind = 'edit' and (not created or edits >= 3)) then
    return query select false, 'subscription_required'::text, null::int, null::bigint;
    return;
  end if;

  if exists (select 1 from public.generation_usage u
               where u.user_id = p_user and u.onboarding_preview and not u.ok
                 and u.created_at > now() - interval '15 minutes')
     or (select count(*) from public.generation_usage u where u.user_id = p_user
           and u.created_at > now() - interval '1 minute') >= 10
     or (select count(*) from public.generation_usage u where u.user_id = p_user
           and u.created_at > now() - interval '1 day') >= 200 then
    return query select false, 'rate_limited'::text, 60, null::bigint;
    return;
  end if;

  insert into public.generation_usage(user_id, kind, onboarding_preview)
    values (p_user, p_kind, true) returning id into reserved;
  return query select true, null::text, null::int, reserved;
end;
$$;
revoke all on function public.reserve_onboarding_preview(uuid, text) from public, anon, authenticated;
grant execute on function public.reserve_onboarding_preview(uuid, text) to service_role;
