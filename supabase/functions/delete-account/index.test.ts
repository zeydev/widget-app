// Tests for delete-account.
//
// BLOCKER (handler-level tests): index.ts exports nothing. It calls
// Deno.serve(...) at module scope (line 33), constructs the Supabase admin
// client inline (line 40), reads Deno.env directly (line 27), uses the global
// fetch for PostHog/Apple (lines 163, 292), and keeps every helper
// (authenticatedCaller, purgePostHogPerson, purgeStorage, revokeApple,
// decodeJwtPayload, b64url, appleClientSecret) module-private. Importing
// index.ts from a test would start a server and need a live Supabase
// project, so there is no injectable seam to stub today.
//
// Minimal seam recommended (do not refactor here; owner decision):
// mirror createGenerationHandler in ../_shared/generation.ts:280 -- export
//   createDeleteAccountHandler(deps?: {
//     createAdmin?: () => SupabaseClient;   // or an injected admin/store
//     env?: (name: string) => string | undefined;
//     fetchFn?: typeof fetch;
//     now?: () => number;
//   }): (request: Request) => Promise<Response>
// and reduce the entry point to Deno.serve(createDeleteAccountHandler()).
// Optionally export the pure helpers decodeJwtPayload and the Apple-claims
// check so they can be unit-tested directly. With that seam, the blocked
// cases listed on the ignored test below become ordinary FakeStore-style
// tests (see ../_shared/generation.test.ts).
//
// What is honestly testable today without inventing a seam: the pure shared
// helpers this handler actually imports from ../_shared/http.ts --
// UUID_PATTERN (the operationId validation at index.ts:46-48, and the sub
// check at line 133) and json() (the reply() serializer at line 29-31, used
// for every outcome/status). These tests pin that contract; they do not
// prove handler ordering. Note the handler authenticates before checking
// operationId (lines 50-52), so missing auth yields 401 even for a bad
// operationId -- that ordering needs the seam above to test.

import assert from "node:assert/strict";
import { json, UUID_PATTERN } from "../_shared/http.ts";

Deno.test("UUID_PATTERN accepts well-formed operation ids", () => {
  const valid = [
    "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa",
    "01234567-89ab-cdef-0123-456789abcdef",
    // Case-insensitive: the handler lowercases after matching (index.ts:47).
    "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA",
    "01234567-89AB-CDEF-0123-456789ABCDEF",
    "aAbBcCdD-eEfF-0011-2233-445566778899",
  ];
  for (const value of valid) {
    assert.equal(UUID_PATTERN.test(value), true, value);
  }
});

Deno.test("UUID_PATTERN rejects missing and malformed operation ids", () => {
  const invalid = [
    "",
    "not-a-uuid",
    // Missing operationId arrives as undefined/"" and is rejected by the
    // handler's typeof check + this pattern; empty string covers that path.
    "aaaaaaaa-aaaa-aaaa-aaaa",
    "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa-extra",
    "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", // 32 hex chars, no hyphens
    "gggggggg-gggg-gggg-gggg-gggggggggggg", // non-hex
    "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa", // last group too short (11)
    "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaaa", // last group too long (13)
    "aaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", // first group too short (7)
    " aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", // leading whitespace
    "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa ", // trailing whitespace
    "{aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa}", // braced form
    "aaaaaaaa_aaaa_aaaa_aaaa_aaaaaaaaaaaa", // underscores, not hyphens
  ];
  for (const value of invalid) {
    assert.equal(UUID_PATTERN.test(value), false, JSON.stringify(value));
  }
});

type OutcomeBody = { outcome: string; message?: string };

Deno.test("json() serializes every outcome the handler can reply with", async () => {
  // Pairings transcribed from reply()/record() call sites in index.ts
  // (reply defaults to 200). json() itself only round-trips status+body
  // through a Response; this does not prove the handler emits them.
  const cases: { status: number; body: OutcomeBody }[] = [
    // index.ts:83,105 record('deleted'); also the stored-replay shape (line 63, default 200)
    { status: 200, body: { outcome: "deleted" } },
    // index.ts:51 reply('not_deleted', 'missing or invalid session', 401)
    {
      status: 401,
      body: { outcome: "not_deleted", message: "missing or invalid session" },
    },
    // index.ts:62 reply('not_deleted', 'operation belongs to another account', 409)
    {
      status: 409,
      body: {
        outcome: "not_deleted",
        message: "operation belongs to another account",
      },
    },
    // index.ts:60 reply('unknown', 'could not read operation state', 503)
    {
      status: 503,
      body: { outcome: "unknown", message: "could not read operation state" },
    },
    // index.ts:100,108 reply('unknown', 'deletion could not be confirmed', 500)
    {
      status: 500,
      body: { outcome: "unknown", message: "deletion could not be confirmed" },
    },
    // index.ts:109 record('not_deleted', 'unexpected error', 500)
    {
      status: 500,
      body: { outcome: "not_deleted", message: "unexpected error" },
    },
  ];
  for (const item of cases) {
    const response = json(item.status, item.body);
    assert.equal(response.status, item.status);
    assert.deepEqual(await response.json(), item.body);
  }
});

Deno.test("json() passes through the handler's error statuses and bodies", async () => {
  // Remaining reply() sites not covered by the outcome test above.
  const cases: { status: number; body: Record<string, unknown> }[] = [
    // index.ts:34 json(405, { error: 'method not allowed' })
    { status: 405, body: { error: "method not allowed" } },
    // index.ts:52 reply('not_deleted', 'operationId must be a UUID', 400)
    {
      status: 400,
      body: { outcome: "not_deleted", message: "operationId must be a UUID" },
    },
    // index.ts:39 reply('not_deleted', 'server not configured', 500)
    {
      status: 500,
      body: { outcome: "not_deleted", message: "server not configured" },
    },
    // index.ts:85 reply('unknown', 'could not read account', 503)
    {
      status: 503,
      body: { outcome: "unknown", message: "could not read account" },
    },
  ];
  for (const item of cases) {
    const response = json(item.status, item.body);
    assert.equal(response.status, item.status, JSON.stringify(item.body));
    assert.match(
      response.headers.get("Content-Type") ?? "",
      /application\/json/,
    );
    assert.deepEqual(await response.json(), item.body);
  }
});

Deno.test({
  name:
    "BLOCKED: handler validation and outcome mapping needs an injectable seam",
  ignore: true,
  fn: () => {
    // Once createDeleteAccountHandler(deps) exists (see header), cover:
    // - non-POST -> 405 { error }
    // - missing SUPABASE_URL / service-role key -> 500 not_deleted
    // - missing/invalid bearer token -> 401 not_deleted, before opId check
    // - authenticated caller + missing/invalid operationId -> 400 not_deleted
    // - stored operation for another account -> 409; same account -> replay
    // - operation lookup error -> 503 unknown
    // - getUserById 404 -> deleted; other error -> 503 unknown
    // - deleteUser error -> 500 unknown (not recorded); success -> deleted
    // - expired-token replay fallback rejects; fresh token + recorded
    //   operation for same sub accepts and replays the stored outcome
    // - PostHog/Apple/storage failures never change the outcome
  },
});
