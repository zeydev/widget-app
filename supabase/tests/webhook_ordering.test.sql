-- Webhook ordering: out-of-order and duplicate snapshots. Run with: supabase test db
begin;
create extension if not exists pgtap with schema extensions;
select plan(20);

insert into auth.users (id, email, aud, role)
values
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'a@example.com', 'authenticated', 'authenticated'),
  ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'b@example.com', 'authenticated', 'authenticated');

-- Snapshots are applied as the service role would, with explicit snapshot_order
-- values (the sequence reserve_revenuecat_snapshot_order hands out in production).
-- Ordering is by snapshot_order alone: a stale snapshot even carries a later
-- event_timestamp_ms below and still loses.

-- The middle snapshot lands first, then the newest, then the stale ones arrive late.
select is(
  public.record_revenuecat_entitlement_snapshot(
    'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', true, '2030-01-01 00:00:00+00'::timestamptz, 1700000001000, 'evt-mid-20', 20),
  true, 'middle snapshot applies first'
);
select is(
  public.record_revenuecat_entitlement_snapshot(
    'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', false, '2030-03-01 00:00:00+00'::timestamptz, 1700000003000, 'evt-new-30', 30),
  true, 'newest snapshot applies over the middle one'
);
select is(
  public.record_revenuecat_entitlement_snapshot(
    'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', true, '2030-01-15 00:00:00+00'::timestamptz, 1700000009999, 'evt-old-10', 10),
  false, 'oldest snapshot arriving late is stale'
);
select is(
  public.record_revenuecat_entitlement_snapshot(
    'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', true, '2030-01-01 00:00:00+00'::timestamptz, 1700000001000, 'evt-mid-20', 20),
  false, 'middle snapshot arriving after the newest is stale'
);

-- Out-of-order delivery still converges on the highest snapshot_order.
select is(
  (select snapshot_order from public.user_entitlements
    where user_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),
  30::bigint, 'stored snapshot_order is the highest applied'
);
select is(
  (select last_event_id from public.user_entitlements
    where user_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),
  'evt-new-30', 'stored event is the newest snapshot'
);
select is(
  (select is_active from public.user_entitlements
    where user_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),
  false, 'stored state is the newest snapshot inactive state'
);
select is(
  (select expires_at from public.user_entitlements
    where user_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),
  '2030-03-01 00:00:00+00'::timestamptz, 'stored expiry is the newest snapshot expiry'
);

-- Duplicate delivery: update requires excluded.snapshot_order > stored, so an
-- equal order is a no-op in effect and reports false.
select is(
  public.record_revenuecat_entitlement_snapshot(
    'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', false, '2030-03-01 00:00:00+00'::timestamptz, 1700000003000, 'evt-new-30', 30),
  false, 'redelivering the same snapshot is a no-op'
);
select is(
  (select expires_at from public.user_entitlements
    where user_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),
  '2030-03-01 00:00:00+00'::timestamptz, 'duplicate delivery leaves the expiry unchanged'
);
select is(
  public.record_revenuecat_entitlement_snapshot(
    'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', true, '2030-04-01 00:00:00+00'::timestamptz, 1700000004000, 'evt-other-30', 30),
  false, 'same snapshot_order with a different payload does not overwrite'
);
select is(
  (select last_event_id from public.user_entitlements
    where user_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),
  'evt-new-30', 'equal-order payload leaves the stored event unchanged'
);

-- user_entitlements_active trusts expires_at over the stored flag. Seed B directly
-- (superuser, bypasses RLS) with is_active true but an expiry in the past; the RPC
-- coerces that combination away on write, so only a direct seed isolates the view.
insert into public.user_entitlements
  (user_id, entitlement_id, is_active, expires_at, event_timestamp_ms, snapshot_order, last_event_id)
values
  ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'premium', true, '2020-01-01 00:00:00+00'::timestamptz, 1, 5, 'evt-expired-direct');

select is(
  (select is_active from public.user_entitlements
    where user_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'),
  true, 'stored flag is true for the expired row'
);
select is(
  (select is_active from public.user_entitlements_active
    where user_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'),
  false, 'view trusts expires_at over the stored true flag'
);

-- The same through the RPC: an expired snapshot applies (newer order) but is inactive.
select is(
  public.record_revenuecat_entitlement_snapshot(
    'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', true, '2021-01-01 00:00:00+00'::timestamptz, 1700000005000, 'evt-expired-40', 40),
  true, 'expired snapshot with a newer order applies'
);
select is(
  (select is_active from public.user_entitlements_active
    where user_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'),
  false, 'view is inactive after an expired snapshot'
);
select is(
  public.record_revenuecat_entitlement_snapshot(
    'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', true, '2030-06-01 00:00:00+00'::timestamptz, 1700000006000, 'evt-future-50', 50),
  true, 'unexpired active snapshot applies'
);
select is(
  (select is_active from public.user_entitlements_active
    where user_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'),
  true, 'view is active before expires_at'
);
select is(
  public.record_revenuecat_entitlement_snapshot(
    'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', false, '2030-06-01 00:00:00+00'::timestamptz, 1700000007000, 'evt-inactive-60', 60),
  true, 'inactive snapshot with a newer order applies'
);
select is(
  (select is_active from public.user_entitlements_active
    where user_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'),
  false, 'view stays inactive when stored inactive even if unexpired'
);

select * from finish();
rollback;
