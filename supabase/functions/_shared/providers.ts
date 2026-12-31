// Model provider selection for the generation edge functions.
//
// The production provider is not decided yet. This file ships one
// implementation, `fake`, which returns a small valid design in a few chunks.
// It exists for tests and local smoke runs. A provider only yields text
// chunks. The handler owns validation, credits, streaming, parsing, checking,
// and the repair loop.

import type { Provider, Size } from "../../../ai/generate.ts";
import { createMuseProvider, MUSE_BASE_URL, MUSE_MODEL } from "../../../ai/providers/muse.ts";

type Env = (name: string) => string | undefined;

export const FAKE_PROVIDER_NAME = "fake";

function panel(): { [key: string]: unknown } {
  return {
    type: "vstack",
    spacing: 6,
    alignment: "leading",
    background: "ground",
    padding: 16,
    frame: { maxWidth: "infinity", maxHeight: "infinity", alignment: "leading" },
    children: [
      {
        type: "text",
        value: "Fake widget",
        font: { size: 15, weight: "semibold" },
        color: "ink",
      },
    ],
  };
}

/** A small design that passes the checker for every requested size. */
export function fakeDesign(sizes: Size[]): { [key: string]: unknown } {
  const layouts: { [key: string]: unknown } = {};
  for (const size of sizes) layouts[size] = panel();
  return {
    version: 1,
    name: "Fake widget",
    palette: { ground: "#0A0A0B", ink: "#FFFFFF" },
    paletteDark: { ground: "#F5F0E8", ink: "#1A1712" },
    layouts,
  };
}

export function createFakeProvider(sizes: Size[]): Provider {
  const text = JSON.stringify(fakeDesign(sizes), null, 2);
  return {
    name: FAKE_PROVIDER_NAME,
    async *stream(request) {
      const chunkSize = Math.max(1, Math.ceil(text.length / 4));
      for (let offset = 0; offset < text.length; offset += chunkSize) {
        if (request.signal?.aborted) return;
        yield text.slice(offset, offset + chunkSize);
      }
    },
  };
}

/**
 * Returns the provider named by SILL_PROVIDER, or null when none is
 * configured. `sizes` lets the fake provider return exactly the requested
 * layouts.
 */
export function selectProvider(
  env: Env,
  sizes: Size[] = ["small", "medium", "large"],
  /** For the steps that judge and fix, which need less thought than the first drawing. */
  effort?: string,
): Provider | null {
  const name = env("SILL_PROVIDER");
  if (name === FAKE_PROVIDER_NAME) return createFakeProvider(sizes);

  // Muse on the Meta Model API Responses endpoint. The key is an edge
  // function secret, never sent by the client. The provider also answers
  // tool calls, which turns on the connector data step.
  if (name === "muse") {
    const apiKey = env("SILL_MUSE_KEY");
    if (!apiKey) return null;
    return createMuseProvider({
      apiKey,
      baseURL: env("SILL_MUSE_URL") ?? MUSE_BASE_URL,
      model: env("SILL_MUSE_MODEL") ?? MUSE_MODEL,
      effort: effort ?? env("SILL_MUSE_EFFORT") ?? "max",
      // Lookups and fact checks are short. The bridge runs them at low too.
      dataEffort: env("SILL_MUSE_DATA_EFFORT") ?? "low",
      // What each step costs. Token counts only.
      onUsage: (usage) => console.log(`[usage] ${JSON.stringify(usage)}`),
    });
  }

  // -------------------------------------------------------------------------
  // Add a hosted API provider here later.
  //
  //   if (name === "<provider>") {
  //     const apiKey = env("SILL_PROVIDER_API_KEY");
  //     if (!apiKey) return null;
  //     return createProvider({ apiKey });
  //   }
  //
  // The secret is read from the edge function environment only, as
  // SILL_PROVIDER_API_KEY or the provider-specific name chosen with the
  // provider. It is never read from the client. Put the implementation in
  // ai/providers/ and keep it free of Node-only APIs. See
  // ai/providers/README.md for the Provider contract.
  // -------------------------------------------------------------------------

  return null;
}
