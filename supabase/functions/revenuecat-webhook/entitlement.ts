type Subscriber = {
  entitlements?: Record<string, {
    expires_date?: string | null;
    grace_period_expires_date?: string | null;
    product_identifier?: string;
  }>;
  subscriptions?: Record<string, { is_sandbox?: boolean }>;
  non_subscriptions?: Record<string, { is_sandbox?: boolean; refunded_at?: string | null }[]>;
};

// The SQL tier remains "premium". Only the RevenueCat lookup uses "sill_pro".
export function resolveEntitlement(body: { subscriber?: Subscriber }, now: number) {
  const subscriber = body?.subscriber;
  if (!subscriber?.entitlements) throw new Error('revenuecat');
  const inactive = { isActive: false, expiresAtMs: null };
  const grant = subscriber.entitlements.sill_pro;
  if (!grant) return inactive;
  const id = grant.product_identifier;
  if (!id || grant.expires_date === undefined) throw new Error('revenuecat');

  if (grant.expires_date === null) {
    // Lifetime purchases live outside subscriptions and can also be sandbox transactions.
    const purchases = subscriber.non_subscriptions?.[id];
    if (!purchases?.some((p) => p.is_sandbox === false && !p.refunded_at)) return inactive;
    return { isActive: true, expiresAtMs: Date.UTC(9999, 0, 1) };
  }
  if (subscriber.subscriptions?.[id]?.is_sandbox !== false) return inactive;
  const expiries = [grant.expires_date, grant.grace_period_expires_date]
    .map((value) => value ? Date.parse(value) : NaN)
    .filter(Number.isFinite);
  if (!expiries.length) throw new Error('revenuecat');
  const expiresAtMs = Math.max(...expiries);
  return { isActive: expiresAtMs > now, expiresAtMs };
}
