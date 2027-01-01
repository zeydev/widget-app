import assert from "node:assert/strict";
import test from "node:test";
import { FileConnectorStore } from "./connector-store.ts";
import { createConnectorBridge } from "./connectors.ts";

test("onboarding on the bridge offers an alternative without opening the connection store", async () => {
  let reads = 0;
  const store = new FileConnectorStore();
  store.list = async () => { reads++; return []; };
  store.source = async () => { reads++; return undefined; };
  const bridge = createConnectorBridge({
    token: "test", store,
    toolModel: { respond: async () => ({
      text: "", calls: [{ callId: "1", name: "finish_data", arguments: JSON.stringify({
        facts: [{ need: "tasks", from: "missing", ref: "connect:todoist" }],
      }) }],
    }) },
  });
  const input = { prompt: "My Todoist tasks", canAsk: true, connectorCards: true };
  const result = await bridge.dataStep({ ...input, noConnectors: true });
  assert.equal(reads, 0);
  assert.equal(result.ask?.connectorId, undefined);
  assert.match(result.ask?.question ?? "", /instead/);
  await bridge.dataStep(input);
  assert.ok(reads > 0);
});
