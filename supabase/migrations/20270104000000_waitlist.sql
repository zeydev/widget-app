-- Waitlist emails from the website. Only the `waitlist` edge function (service
-- role) reads or writes them. RLS stays on with no policies, so no client path
-- exists even if a grant is added by mistake.
create table if not exists public.waitlist (
  email text primary key check (email = lower(email) and char_length(email) between 3 and 254),
  created_at timestamptz not null default now()
);

create index if not exists waitlist_created_at_idx on public.waitlist (created_at);

alter table public.waitlist enable row level security;
revoke all on table public.waitlist from public, anon, authenticated, service_role;
grant select, insert, delete on table public.waitlist to service_role;

-- The deletion log must outlive the deleted user, so it needs its own expiry.
-- The purge function that prunes it is not scheduled; this job is what makes
-- the 30 days in the privacy policy true.
create extension if not exists pg_cron;
select cron.schedule(
  'prune-deletion-log', '17 3 * * *',
  $$delete from public.account_deletion_operations where created_at < now() - interval '30 days'$$
);
