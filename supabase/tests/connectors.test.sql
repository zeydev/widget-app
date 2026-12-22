-- Connector tables are service role only and cascade on account deletion.
-- Run with: supabase test db
begin;
create extension if not exists pgtap with schema extensions;
select plan(14);

insert into auth.users (id, email, aud, role)
values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'a@example.com', 'authenticated', 'authenticated');

insert into public.connector_connections (id, user_id, connector_id, name, server_url, meta, client_id, redirect_uri, sealed, status)
values ('conn1', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'notion', 'Notion', 'https://mcp.notion.com/mcp', '{}', 'client', 'sill://connectors/callback', 'v1.x.y', 'connected');
insert into public.connector_pending (state, user_id, connection_id, verifier)
values ('state1', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'conn1', 'verifier');
insert into public.widget_sources (token, user_id, calls, refresh_minutes, snapshot)
values (repeat('t', 32), 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '[{"connectionId":"conn1"}]', 30, '{"s1":1}');

select isnt(
  (select read_at from public.widget_sources where token = repeat('t', 32)), null,
  'a new source counts as in use, so it is refreshed'
);
select throws_ok(
  $$insert into public.widget_sources (token, user_id, calls, refresh_minutes, snapshot)
    values (repeat('u', 32), 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '[]', 5, '{}')$$,
  '23514', null, 'refresh is at least 15 minutes'
);
select throws_ok(
  $$insert into public.widget_sources (token, user_id, calls, refresh_minutes, snapshot)
    values ('short', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '[]', 30, '{}')$$,
  '23514', null, 'source tokens are long enough to be a secret'
);
select throws_ok(
  $$insert into public.connector_connections (id, user_id, connector_id, name, server_url, meta, client_id, redirect_uri, status)
    values ('c2', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'x', 'X', 'http://plain.example.com', '{}', 'c', 'r', 'connected')$$,
  '23514', null, 'server URLs are https'
);

-- Clients have no path to any connector table, even their own rows.
select set_config('request.jwt.claims',
  '{"sub":"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa","role":"authenticated","is_anonymous":false}', true);
set local role authenticated;
select throws_ok($$select * from public.connector_connections$$, '42501', null, 'authenticated cannot read connections');
select throws_ok($$select * from public.connector_pending$$, '42501', null, 'authenticated cannot read pending sign-ins');
select throws_ok($$select * from public.widget_sources$$, '42501', null, 'authenticated cannot read sources');
reset role;

set local role anon;
select throws_ok($$select * from public.connector_connections$$, '42501', null, 'anon cannot read connections');
select throws_ok($$select * from public.widget_sources$$, '42501', null, 'anon cannot read sources');
reset role;

select ok((select relrowsecurity from pg_class where oid = 'public.connector_connections'::regclass), 'RLS on connections');
select ok((select relrowsecurity from pg_class where oid = 'public.widget_sources'::regclass), 'RLS on sources');

-- Account deletion removes everything.
delete from auth.users where id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
select is((select count(*)::int from public.connector_connections), 0, 'connections cascade');
select is((select count(*)::int from public.connector_pending), 0, 'pending sign-ins cascade');
select is((select count(*)::int from public.widget_sources), 0, 'sources cascade');

select * from finish();
rollback;
