-- Pictures waiting for a review are service role only, and go with the user.
-- Run with: supabase test db
begin;
create extension if not exists pgtap with schema extensions;
select plan(6);

insert into auth.users (id, email, aud, role)
values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'a@example.com', 'authenticated', 'authenticated');

set local role service_role;
select lives_ok($$insert into public.generation_renders (user_id) values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa')$$, 'service role opens a wait');
select lives_ok($$update public.generation_renders set images = '[]'::jsonb$$, 'service role answers it');
reset role;

set local role anon;
select throws_ok($$select * from public.generation_renders$$, '42501', null, 'anon cannot read pictures');
reset role;
set local role authenticated;
select throws_ok($$select * from public.generation_renders$$, '42501', null, 'signed-in users cannot read pictures');
select throws_ok($$insert into public.generation_renders (user_id) values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa')$$, '42501', null, 'signed-in users cannot add pictures');
reset role;

delete from auth.users where id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
select is((select count(*)::int from public.generation_renders), 0, 'pictures go when the user does');

select * from finish();
rollback;
