import assert from "node:assert/strict";
import { handleWaitlist, HOURLY_CAP, type WaitlistStore } from "./waitlist.ts";

function memoryStore(recent = 0): WaitlistStore & { emails: Set<string> } {
  const emails = new Set<string>();
  return {
    emails,
    countSince: () => Promise.resolve(recent),
    add: (email) => (emails.add(email), Promise.resolve()),
  };
}

const post = (body: unknown) =>
  new Request("https://x.test/waitlist", { method: "POST", body: typeof body === "string" ? body : JSON.stringify(body) });

Deno.test("waitlist stores a normalized email and hides duplicates", async () => {
  const store = memoryStore();
  const first = await handleWaitlist(post({ email: "  Ana@Example.com " }), store);
  const second = await handleWaitlist(post({ email: "ana@example.com" }), store);
  assert.equal(first.status, 200);
  assert.deepEqual(await second.json(), await first.json());
  assert.deepEqual([...store.emails], ["ana@example.com"]);
});

Deno.test("waitlist rejects bad input without storing", async () => {
  const store = memoryStore();
  for (const email of ["", "ana", "ana@", "ana@localhost", "a b@example.com", "a@b..com", "<a@example.com>", 5, null, `${"a".repeat(65)}@example.com`]) {
    assert.equal((await handleWaitlist(post({ email }), store)).status, 400, String(email));
  }
  for (const body of ["not json", "null", "[]"]) assert.equal((await handleWaitlist(post(body), store)).status, 400);
  assert.equal((await handleWaitlist(post("x".repeat(3000)), store)).status, 413);
  assert.equal((await handleWaitlist(new Request("https://x.test/waitlist"), store)).status, 405);
  assert.equal(store.emails.size, 0);
});

Deno.test("waitlist drops honeypot posts and stops at the hourly cap", async () => {
  const bot = memoryStore();
  assert.equal((await handleWaitlist(post({ email: "a@example.com", website: "spam" }), bot)).status, 200);
  assert.equal(bot.emails.size, 0);
  const full = memoryStore(HOURLY_CAP);
  assert.equal((await handleWaitlist(post({ email: "a@example.com" }), full)).status, 429);
  assert.equal(full.emails.size, 0);
});

Deno.test("waitlist reports a database failure instead of success", async () => {
  const store = { ...memoryStore(), add: () => Promise.reject(new Error("down")) };
  assert.equal((await handleWaitlist(post({ email: "a@example.com" }), store)).status, 503);
});
