begin;
create extension if not exists pgtap with schema extensions;
select plan(5);
select ok(not has_function_privilege('anon', 'public.sill_analytics_identity()', 'execute'), 'login required');
select ok(not has_table_privilege('authenticated', 'public.posthog_identity_mappings', 'UPDATE'), 'cannot choose a deletion target');
insert into auth.users (id, aud, role) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'authenticated', 'authenticated'),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'authenticated', 'authenticated');
set local role authenticated;
set local request.jwt.claim.sub = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
select set_config('test.first_id', public.sill_analytics_identity(), true);
select is(public.sill_analytics_identity(), current_setting('test.first_id'), 'stable on repeated opt-in');
select isnt(public.sill_analytics_identity(), 'sill_' || auth.uid()::text, 'not derived from the account ID');
set local request.jwt.claim.sub = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
select isnt(public.sill_analytics_identity(), current_setting('test.first_id'), 'separate accounts have different IDs');
select * from finish();
rollback;
