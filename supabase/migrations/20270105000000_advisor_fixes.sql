-- Fixes from the Supabase database advisor.
-- rls_auto_enable is an event trigger helper that exists only on hosted
-- projects. Nobody should be able to call it through the API.
do $$
begin
  if to_regprocedure('public.rls_auto_enable()') is not null then
    revoke execute on function public.rls_auto_enable() from public, anon, authenticated;
  end if;
end $$;

-- Foreign keys used by "Delete server data" cascades.
create index if not exists widget_sources_user_idx on public.widget_sources (user_id);
create index if not exists connector_pending_user_idx on public.connector_pending (user_id);
create index if not exists connector_pending_connection_idx on public.connector_pending (connection_id);
create index if not exists feedback_user_idx on public.feedback (user_id);
