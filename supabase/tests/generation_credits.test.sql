-- Generation credits and usage. Run with: supabase test db
begin;
create extension if not exists pgtap with schema extensions;
select plan(25);

insert into auth.users (id, email, aud, role)
values
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'a@example.com', 'authenticated', 'authenticated'),
  ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'b@example.com', 'authenticated', 'authenticated');

select public.grant_generation_credits('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 2);
select public.grant_generation_credits('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 20);

-- Old usage must not count toward the rolling windows.
insert into public.generation_usage (user_id, created_at, kind, ok)
values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', now() - interval '2 days', 'generate', true);

-- Act as user A.
select set_config('request.jwt.claims',
  '{"sub":"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa","role":"authenticated","is_anonymous":false}', true);
set local role authenticated;

select is((select count(*)::int from public.generation_credits), 1, 'A sees only their own credit row');
select is((select balance from public.generation_credits), 2, 'A reads their own balance');
select is(
  (select count(*)::int from public.generation_credits
    where user_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'),
  0,
  'A cannot read B credits'
);
select throws_ok(
  $$select count(*) from public.generation_usage$$,
  '42501', null, 'clients cannot read usage'
);
select throws_ok(
  $$update public.generation_credits set balance = 99$$,
  '42501', null, 'clients cannot update balances'
);

reset role;

-- Consume A down to zero.
select is(ok, true, 'first consume succeeds')
  from public.consume_generation_credit('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');
select is(balance, 1, 'first consume decrements the balance')
  from public.generation_credits where user_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
select is(ok, true, 'second consume succeeds')
  from public.consume_generation_credit('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');
select is(balance, 0, 'second consume stops at zero')
  from public.generation_credits where user_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
create temp table third_call as
  select * from public.consume_generation_credit('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');
select is((select ok from third_call), false, 'third consume is refused');
select is((select reason from third_call), 'out_of_credits', 'reason is out_of_credits');

select public.refund_generation_credit('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');
select is(balance, 1, 'refund adds one back')
  from public.generation_credits where user_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';

-- Ten calls in one minute are allowed, the eleventh is rate limited.
with calls as (
  select public.consume_generation_credit('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb') as result
  from generate_series(1, 10)
)
select is(
  (select count(*)::int from calls where (result).ok),
  10,
  'ten calls in a minute are allowed'
);

select is(balance, 10, 'ten allowed calls decrement the balance')
  from public.generation_credits where user_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';

create temp table eleventh_call as
  select * from public.consume_generation_credit('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb');
select is((select ok from eleventh_call), false, 'eleventh call in a minute is rate limited');
select is((select reason from eleventh_call), 'rate_limited', 'rate limit reason is returned');
select ok((select retry_after_seconds from eleventh_call) > 0, 'retry_after_seconds is positive');

-- Only the service role can run the functions.
select is(
  has_function_privilege('authenticated', 'public.consume_generation_credit(uuid,text)', 'EXECUTE'),
  false, 'authenticated cannot consume credits directly'
);
select is(
  has_function_privilege('anon', 'public.consume_generation_credit(uuid,text)', 'EXECUTE'),
  false, 'anon cannot consume credits directly'
);
select is(
  has_function_privilege('authenticated', 'public.refund_generation_credit(uuid)', 'EXECUTE'),
  false, 'authenticated cannot refund credits'
);
select is(
  has_function_privilege('anon', 'public.refund_generation_credit(uuid)', 'EXECUTE'),
  false, 'anon cannot refund credits'
);
select is(
  has_function_privilege('authenticated', 'public.grant_generation_credits(uuid,integer)', 'EXECUTE'),
  false, 'authenticated cannot grant credits'
);
select is(
  has_table_privilege('authenticated', 'public.generation_usage', 'SELECT'),
  false, 'clients cannot select usage'
);
select is(
  has_table_privilege('authenticated', 'public.generation_credits', 'UPDATE'),
  false, 'clients cannot update credits'
);
select is(
  has_table_privilege('anon', 'public.generation_credits', 'SELECT'),
  false, 'anon cannot select credits'
);

select * from finish();
rollback;
