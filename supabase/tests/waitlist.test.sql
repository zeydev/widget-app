-- The waitlist is service role only, and holds one lowercase row per email.
-- Run with: supabase test db
begin;
create extension if not exists pgtap with schema extensions;
select plan(6);

set local role service_role;
select lives_ok($$insert into public.waitlist (email) values ('a@example.com')$$, 'service role adds an email');
select throws_ok($$insert into public.waitlist (email) values ('a@example.com')$$, '23505', null, 'an email is listed once');
select throws_ok($$insert into public.waitlist (email) values ('B@example.com')$$, '23514', null, 'emails are lowercase');
reset role;

set local role anon;
select throws_ok($$select * from public.waitlist$$, '42501', null, 'anon cannot read the list');
select throws_ok($$insert into public.waitlist (email) values ('c@example.com')$$, '42501', null, 'anon cannot add directly');
reset role;
set local role authenticated;
select throws_ok($$select * from public.waitlist$$, '42501', null, 'signed-in users cannot read the list');
reset role;

select * from finish();
rollback;
