// Prints every turn of the data step for one request, without designing.
//   node scripts/trace-data.ts "<request>"
import { lookup } from "node:dns/promises";
import { gatherData, type DataTool } from "../ai/agent.ts";
import { createMuseProvider, MUSE_MODEL, withFallback, type ToolModel } from "../ai/providers/muse.ts";
import { PROXY_SEARCH_MODEL, proxyBaseURL } from "../ai/providers/proxy.ts";
import { createWebTools, WEB_CONNECTION } from "../ai/web/tools.ts";

const connection = { baseURL: proxyBaseURL(), apiKey: process.env["SILL_PROXY_KEY"] };
const searcher = createMuseProvider({ ...connection, model: process.env["SILL_SEARCH_MODEL"] ?? PROXY_SEARCH_MODEL, timeoutMs: 45_000 });
const model = withFallback(createMuseProvider({ ...connection, model: process.env["SILL_MUSE_MODEL"] ?? MUSE_MODEL }), searcher);
const web = createWebTools({
  resolve: async (host) => (await lookup(host, { all: true })).map((a) => a.address),
  search: (query, signal) => searcher.search(query, signal),
});
const tools: DataTool[] = web.tools.map((tool) => ({ ...tool, connectionId: WEB_CONNECTION, web: true }));
const started = Date.now();
let seen = 0;
const traced: ToolModel = {
  async respond(request) {
    for (const item of request.input.slice(seen)) if ("output" in item) console.log(`   <- ${item.output.slice(0, 700)}`);
    seen = request.input.length;
    const turn = await model.respond(request);
    console.log(`\n[${Math.round((Date.now() - started) / 1000)} s] ${turn.text.slice(0, 300)}`);
    for (const call of turn.calls) console.log(`   -> ${call.name} ${call.arguments}`);
    return turn;
  },
};
const { facts, missing } = await gatherData({
  model: traced, tools, prompt: process.argv.slice(2).join(" "), timeZone: Intl.DateTimeFormat().resolvedOptions().timeZone,
  call: (tool, args, signal) => web.call(tool.tool, args, signal),
});
console.log("\nfacts", facts, "\nmissing", missing);
