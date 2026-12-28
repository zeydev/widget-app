-- Where a phone's pictures of an unfinished widget wait for the generator.
-- The stream that asked deletes its row as soon as it has read it, and rows
-- left by a stopped server go when the same person next makes a widget.
create table if not exists public.generation_renders (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  images jsonb
);

create index if not exists generation_renders_user_created_idx
  on public.generation_renders (user_id, created_at);

alter table public.generation_renders enable row level security;
-- Service role only. RLS stays on with no policies, so no client path exists.
revoke all on table public.generation_renders from public, anon, authenticated, service_role;
grant select, insert, update, delete on table public.generation_renders to service_role;
