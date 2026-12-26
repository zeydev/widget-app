import { resolveEntitlement } from './entitlement.ts';

const now = Date.parse('2026-12-26T00:00:00Z');
const expired = '2026-12-25T00:00:00Z';
const future = '2027-01-01T00:00:00Z';

for (const id of ['yearly', 'monthly']) {
  Deno.test(`${id} respects expiry, grace, environment and entitlement ID`, () => {
    function access(expires: string, sandbox = false, grace?: string, key = 'sill_pro') {
      return resolveEntitlement({ subscriber: {
        entitlements: { [key]: {
          product_identifier: id, expires_date: expires, grace_period_expires_date: grace,
        } },
        subscriptions: { [id]: { is_sandbox: sandbox } },
      } }, now).isActive;
    }
    if (!access(future) || access(expired) || !access(expired, false, future) ||
        access(future, true) || access(future, false, undefined, 'premium')) {
      throw new Error('Incorrect Sill Pro subscription access');
    }
  });
}

Deno.test('only a production, unrefunded lifetime purchase grants permanent access', () => {
  function access(sandbox: boolean, refunded?: string) {
    return resolveEntitlement({ subscriber: {
      entitlements: { sill_pro: { product_identifier: 'lifetime', expires_date: null } },
      non_subscriptions: { lifetime: [{ is_sandbox: sandbox, refunded_at: refunded }] },
    } }, now);
  }
  const paid = access(false);
  if (!paid.isActive || paid.expiresAtMs !== Date.UTC(9999, 0, 1) ||
      access(true).isActive || access(false, expired).isActive) throw new Error('Incorrect lifetime access');
});
