// Only server-generated Sill IDs may be sent to PostHog's deletion endpoint.
export function analyticsDeletionID(value: unknown): string | null {
  return typeof value === 'string' &&
      /^sill_[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/.test(value)
    ? value
    : null;
}
