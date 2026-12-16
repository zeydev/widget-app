-- Credit race: two consumes for the last credit. Run with: supabase test db
begin;
create extension if not exists pgtap with schema extensions;
select plan(16);

insert into auth.users (id, email, aud, role)
values
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'a@example.com', 'authenticated', 'authenticated'),
  ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'b@example.com', 'authenticated', 'authenticated');

select public.grant_generation_credits('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 1);
select public.grant_generation_credits('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 1);

-- Limitation: pgTAP here runs one session inside one transaction, so true
-- parallel transactions cannot be expressed in this style. Under real
-- concurrency the second consume would wait on the generation_credits row lock
-- and then re-evaluate its guard against the winner's committed balance. The
-- guard itself is the hint: consume_generation_credit decrements with one
-- atomic UPDATE ... WHERE balance > 0 (backed by the balance >= 0 check), so
-- exactly one racer can take the last credit. These tests exercise that same
-- guard sequentially, which covers the exhaustion path but not lock waiting.
-- Usage stays far below the 10-per-minute limit, so rate limiting never fires.

-- Two attempts for A's last credit, one after the other.
create temp table attempt_one as
  select * from public.consume_generation_credit('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');
create temp table attempt_two as
  select * from public.consume_generation_credit('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');

select is((select ok from attempt_one), true, 'first consume of the last credit succeeds');
select is((select ok from attempt_two), false, 'second consume of the last credit is refused');
select is((select reason from attempt_two), 'out_of_credits', 'losing consume is out_of_credits');
select ok((select usage_id from attempt_one) is not null, 'winning consume returns a usage id');
select ok((select usage_id from attempt_two) is null, 'losing consume returns no usage id');
select is(balance, 0, 'balance stops at zero after the race')
  from public.generation_credits where user_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
select is(
  (select count(*)::int from public.generation_usage
    where user_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),
  1, 'only the winning consume inserts a usage row'
);

-- Same race for B: both attempts issued as one batch, results materialized so
-- the batch runs exactly once and can be asserted on more than once.
create temp table race_results as
with calls as (
  select public.consume_generation_credit('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb') as result
  from generate_series(1, 2)
)
select (result).ok as ok, (result).reason as reason, (result).usage_id as usage_id
from calls;

select is((select count(*)::int from race_results where ok), 1, 'exactly one of two racing consumes succeeds');
select is((select count(*)::int from race_results where not ok), 1, 'exactly one of two racing consumes is refused');
select is(
  (select count(*)::int from race_results where reason = 'out_of_credits'),
  1, 'the refused racing consume is out_of_credits'
);
select is(balance, 0, 'batch race leaves the balance at zero')
  from public.generation_credits where user_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';
select is(
  (select count(*)::int from public.generation_usage
    where user_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'),
  1, 'batch race inserts exactly one usage row'
);

-- The guard keeps holding after the race: a further attempt still cannot spend.
create temp table attempt_three as
  select * from public.consume_generation_credit('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb');

select is((select ok from attempt_three), false, 'consume after the race is still refused');
select is((select reason from attempt_three), 'out_of_credits', 'consume after the race is out_of_credits');
select is(balance, 0, 'balance never goes negative after the race')
  from public.generation_credits where user_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';
select is(
  (select count(*)::int from public.generation_usage
    where user_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'),
  1, 'consume after the race inserts no usage row'
);

select * from finish();
rollback;
