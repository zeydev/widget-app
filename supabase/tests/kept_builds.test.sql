-- Finished builds wait for their own phone only.
-- Run with: supabase test db
begin;
create extension if not exists pgtap with schema extensions;
select plan(13);

insert into auth.users (id, email, aud, role) values
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'a@example.com', 'authenticated', 'authenticated'),
  ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'b@example.com', 'authenticated', 'authenticated');

set local role service_role;
select ok(public.keep_build('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '11111111-1111-1111-1111-111111111111', '[{"type":"done"}]', 100), 'a running build is kept');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa","role":"authenticated"}', true);
select is(public.read_build('11111111-1111-1111-1111-111111111111'), '{"waiting":true,"events":[]}'::jsonb, 'the phone is told to wait');
select is(public.read_build('22222222-2222-2222-2222-222222222222'), null, 'an unknown build is null');
select throws_ok($$select * from public.kept_builds$$, '42501', null, 'phones cannot read the table');
select throws_ok($$select public.keep_build('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', gen_random_uuid(), '[]', 0)$$, '42501', null, 'phones cannot write a build');
reset role;

set local role service_role;
select ok(public.keep_build('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '11111111-1111-1111-1111-111111111111', '[{"type":"done"}]', 0), 'it finishes');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb","role":"authenticated"}', true);
select is(public.read_build('11111111-1111-1111-1111-111111111111'), null, 'someone else cannot read it');
select lives_ok($$select public.end_build('11111111-1111-1111-1111-111111111111', false)$$, 'someone else cannot end it');
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa","role":"authenticated"}', true);
select is(public.read_build('11111111-1111-1111-1111-111111111111') -> 'events', '[{"type":"done"}]'::jsonb, 'its own phone gets it');
select lives_ok($$select public.end_build('11111111-1111-1111-1111-111111111111', true)$$, 'the person stops it');
select is(public.read_build('11111111-1111-1111-1111-111111111111'), null, 'a stopped build is gone');
reset role;

set local role service_role;
select ok(not public.keep_build('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '11111111-1111-1111-1111-111111111111', '[]', 0), 'a stopped build is not kept again');
reset role;

delete from auth.users where id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
select is((select count(*)::int from public.kept_builds), 0, 'builds go when the user does');

select * from finish();
rollback;
