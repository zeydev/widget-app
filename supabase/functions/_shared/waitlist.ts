// Waitlist sign-up from the website: POST {"email": "...", "website": ""}.
// `website` is a honeypot field people never see. A duplicate and a filled
// honeypot get the same reply as a new sign-up, so the endpoint never reveals
// who is on the list. No IP address or user agent is stored.
import { json } from "./http.ts";

export interface WaitlistStore {
  countSince(since: Date): Promise<number>;
  /** Must ignore an email that is already on the list. */
  add(email: string): Promise<void>;
}

// ponytail: one global hourly cap. A flood blocks real sign-ups for the hour;
// add a per-visitor limit or a CAPTCHA if that ever happens.
export const HOURLY_CAP = 300;
const MAX_BODY = 2_000;
const EMAIL = /^[^\s@<>"(),:;\\[\]]{1,64}@(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$/;

export async function handleWaitlist(request: Request, store: WaitlistStore, now = new Date()): Promise<Response> {
  if (request.method !== "POST") return json(405, { error: "method_not_allowed" });
  const text = await request.text();
  if (text.length > MAX_BODY) return json(413, { error: "too_large" });
  let body: unknown;
  try {
    body = JSON.parse(text);
  } catch {
    return json(400, { error: "invalid_body" });
  }
  const { email: raw, website } = (body ?? {}) as { email?: unknown; website?: unknown };
  const email = typeof raw === "string" ? raw.trim().toLowerCase() : "";
  if (email.length > 254 || !EMAIL.test(email)) return json(400, { error: "invalid_email" });
  if (website) return json(200, { ok: true });
  try {
    if (await store.countSince(new Date(now.getTime() - 3_600_000)) >= HOURLY_CAP) {
      return json(429, { error: "busy" });
    }
    await store.add(email);
  } catch {
    return json(503, { error: "unavailable" });
  }
  return json(200, { ok: true });
}
