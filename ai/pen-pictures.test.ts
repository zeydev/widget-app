import assert from "node:assert/strict";
import { test } from "node:test";
import { gatherData, type DataTool } from "./agent.ts";
import { PICTURE_TOOL } from "./picture.ts";

test("an app that draws every widget is told a photo is only for someone who asks", async () => {
  const tool: DataTool = { ...PICTURE_TOOL, connectionId: "web", tool: PICTURE_TOOL.name, web: true };
  const rules = async (pen: boolean): Promise<string> => {
    let seen = "";
    await gatherData({
      model: { respond: async (request) => { seen = request.instructions; return { text: "", calls: [{ callId: "1", name: "finish_data", arguments: '{"facts":[]}' }] }; } },
      tools: [tool], prompt: "Countdown to my flight to Tokyo on January 14", drawings: true, pen, call: async () => ({}),
    });
    return seen;
  };
  assert.match(await rules(true), /only when the user asks for a photo/);
  assert.doesNotMatch(await rules(true), /mainly about something people love to look at/);
  // Older apps keep their photos.
  assert.match(await rules(false), /mainly about something people love to look at/);
});
