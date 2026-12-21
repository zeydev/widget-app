-- Connectors: remote MCP connections, pending sign-ins, and widget data
-- sources. See docs/agent-harness/design.md.
--
-- Only the service role (the connectors, generation, and refresh edge
-- functions) reads or writes these tables. RLS stays enabled with no
-- policies, so no client path exists even if a grant is added by mistake.
-- OAuth tokens and client secrets are sealed with AES-GCM in the edge
-- function before they reach the database (column `sealed`); the key lives
-- only in the function environment (CONNECTOR_TOKEN_KEY).
-- Every row cascades from auth.users, so account deletion removes it all.

create table if not exists public.connector_connections (
  id text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  connector_id text not null check (char_length(connector_id) between 1 and 64),
  name text not null check (char_length(name) between 1 and 200),
  server_url text not null check (server_url like 'https://%'),
  meta jsonb not null,
  client_id text not null,
  redirect_uri text not null,
  sealed text,
  status text not null check (status in ('pending', 'connected', 'needs_auth')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists connector_connections_user_idx on public.connector_connections (user_id);

create table if not exists public.connector_pending (
  state text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  connection_id text not null references public.connector_connections (id) on delete cascade,
  verifier text not null,
  created_at timestamptz not null default now()
);

create table if not exists public.widget_sources (
  token text primary key check (char_length(token) >= 32),
  user_id uuid not null references auth.users (id) on delete cascade,
  calls jsonb not null,
  refresh_minutes int not null check (refresh_minutes >= 15),
  snapshot jsonb not null,
  last_error text,
  updated_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

create index if not exists widget_sources_due_idx on public.widget_sources (updated_at);

do $$
declare t text;
begin
  foreach t in array array['connector_connections', 'connector_pending', 'widget_sources'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on table public.%I from public, anon, authenticated, service_role', t);
    execute format('grant select, insert, update, delete on table public.%I to service_role', t);
  end loop;
end $$;
