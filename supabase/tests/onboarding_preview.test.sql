begin;
create extension if not exists pgtap with schema extensions;
select plan(15);
insert into auth.users (id, email, aud, role) values
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'a@example.com', 'authenticated', 'authenticated'),
  ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'b@example.com', 'authenticated', 'authenticated');

select ok(not has_function_privilege('authenticated', 'public.reserve_onboarding_preview(uuid,text)', 'execute'), 'devices cannot grant themselves a preview');
select ok(not has_function_privilege('anon', 'public.reserve_onboarding_preview(uuid,text)', 'execute'), 'anonymous role cannot grant previews');
select ok(has_function_privilege('service_role', 'public.reserve_onboarding_preview(uuid,text)', 'execute'), 'edge functions can reserve previews');

select is(ok, false, 'no edit before generation') from public.reserve_onboarding_preview('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','edit');
select is(ok, true, 'new user needs no credits') from public.reserve_onboarding_preview('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','generate');
select is(reason, 'rate_limited', 'parallel request cannot use another slot') from public.reserve_onboarding_preview('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','generate');
update public.generation_usage set onboarding_preview = false where onboarding_preview;
select is(ok, true, 'a question or failure releases the slot') from public.reserve_onboarding_preview('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','generate');
update public.generation_usage set ok = true where onboarding_preview;
select is(ok, false, 'cannot build a second free widget') from public.reserve_onboarding_preview('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','generate');

select is(ok, true, 'first change') from public.reserve_onboarding_preview('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','edit');
update public.generation_usage set ok = true where onboarding_preview;
select is(ok, true, 'second change') from public.reserve_onboarding_preview('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','edit');
update public.generation_usage set ok = true where onboarding_preview;
select is(ok, true, 'third change') from public.reserve_onboarding_preview('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','edit');
update public.generation_usage set ok = true where onboarding_preview;
select is(reason, 'subscription_required', 'fourth change needs a plan') from public.reserve_onboarding_preview('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','edit');
select is(balance, 0, 'preview never mints paid credits') from public.generation_credits where user_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
select is(ok, true, 'separate users have separate caps') from public.reserve_onboarding_preview('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','generate');
update public.generation_usage set onboarding_preview = false where user_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';
insert into public.user_entitlements (user_id, entitlement_id, is_active, expires_at, event_timestamp_ms, snapshot_order, last_event_id)
values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'premium', false, now(), 0, 1, 'expired');
select is(ok, false, 'expired access cannot be extended by a preview') from public.reserve_onboarding_preview('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','generate');
select * from finish();
rollback;
