import assert from "node:assert/strict";
import { test } from "node:test";
import { generateWithArt } from "./art.ts";
import type { ArtOptions } from "./art.ts";
import type { GenerateEvent, Message, Provider } from "./generate.ts";

const svg = (mark: string) => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 170 170"><rect width="170" height="170" fill="#${mark}"/></svg>`;
const DESIGN = { version: 1, name: "Tea", palette: { ground: "#10243A", ink: "#FFFFFF" }, layouts: { small: { type: "vstack", background: "ground", padding: 14, frame: { maxWidth: "infinity", maxHeight: "infinity", alignment: "center" }, children: [{ type: "text", value: "Tea time", font: { size: 20 }, color: "ink", lineLimit: 1 }] } } };
const PLAN = { words: { place: "center", align: "center", box: [40, 60, 90, 50] }, picture: "A teapot by a window", style: "still life", colours: ["#10243A", "#E2785A"], study: ["laurel-small", "nope"] };
const image = [{ size: "small" as const, dark: false, mediaType: "image/png" as const, data: "AAAA" }];

/** Answers by who is asked, and keeps what each was told. */
function fake(answers: { plan?: unknown; draw?: string[]; design?: unknown; readable?: string }) {
  const told: { who: string; text: string }[] = [];
  let drawn = 0;
  const provider: Provider = {
    name: "fake",
    async *stream(request: { system: string; messages: Message[] }) {
      const who = request.system.startsWith("You are the art director") ? "plan" : request.system.startsWith("You draw the picture") ? "draw" : request.system.startsWith("You check") ? "readable" : "design";
      told.push({ who, text: JSON.stringify(request.messages) });
      if (who === "plan") { if (answers.plan === undefined) throw new Error("down"); yield JSON.stringify(answers.plan); }
      else if (who === "draw") yield `\`\`\`svg\n${answers.draw?.[Math.min(drawn++, answers.draw.length - 1)]}\n\`\`\``;
      else if (who === "readable") yield answers.readable ?? "yes";
      else yield told.filter((t) => t.who === "design").length > 1 ? '{"keep":true}' : JSON.stringify(answers.design ?? DESIGN);
    },
  } as Provider;
  return { provider, told, count: (who: string) => told.filter((t) => t.who === who).length };
}
const run = (f: ReturnType<typeof fake>, more: Partial<ArtOptions> = {}) => {
  const events: GenerateEvent[] = [];
  return generateWithArt({ provider: f.provider, mode: "create", prompt: "tea time reminder with a drawing", sizes: ["small"], art: true, onEvent: (e) => events.push(e), ...more }).then((result) => ({ result, events, art: (result.design as { art?: Record<string, string> }).art }));
};

test("adding a size keeps existing artwork even when the planner cannot draw", async () => {
  const current = { ...DESIGN, art: { small: svg("112233") } };
  const f = fake({ design: { layouts: { medium: DESIGN.layouts.small } } });
  const { result, art } = await run(f, { current, mode: "edit", prompt: "add medium" });
  assert.equal(result.ok, true);
  assert.deepEqual(art, current.art);
  assert.deepEqual((result.design as typeof DESIGN).layouts.small, DESIGN.layouts.small);
});

test("a planned picture lands on the design, and the design model only hears about it", async () => {
  const f = fake({ plan: PLAN, draw: [svg("112233")] });
  const { result, events, art } = await run(f);
  assert.equal(result.ok, true);
  assert.deepEqual(art, { small: svg("112233") });
  const design = f.told.find((t) => t.who === "design")!.text;
  assert.match(design, /A teapot by a window/);
  assert.doesNotMatch(design, /<rect/);
  const done = events.filter((e) => e.type === "done");
  assert.equal(done.length, 1);
  assert.deepEqual((done[0] as { design: { art: unknown } }).design.art, art);
});

test("no picture: an older app, a plan that says so, a photo, or a planner that is down", async () => {
  for (const [f, more, plans] of [
    [fake({ plan: PLAN, draw: [svg("112233")] }), { art: false }, 0],
    [fake({ plan: { picture: null } }), {}, 1],
    [fake({ plan: PLAN, draw: [svg("112233")] }), { context: 'one image node with "ref": "attached"' }, 0],
    [fake({}), {}, 1],
  ] as const) {
    const { result, art } = await run(f, more);
    assert.equal(result.ok, true);
    assert.equal(art, undefined);
    assert.equal(f.count("plan"), plans);
    assert.equal(f.count("draw"), 0);
  }
});

test("a drawing that breaks the rules is asked for once more, then left out", async () => {
  const f = fake({ plan: PLAN, draw: ["<svg><script/></svg>", svg("445566")] });
  assert.deepEqual((await run(f)).art, { small: svg("445566") });
  assert.match(f.told.filter((t) => t.who === "draw")[1].text, /was refused/);
  const never = fake({ plan: PLAN, draw: ["<svg><script/></svg>"] });
  const { result, art } = await run(never);
  assert.equal(result.ok, true);
  assert.equal(art, undefined);
});

test("the picture is fixed after the first look, and kept only while the words stay readable", async () => {
  for (const [readable, mark] of [["yes", "222222"], ["No, the time is on the lamp", "111111"]] as const) {
    const f = fake({ plan: PLAN, draw: [svg("111111"), svg("222222")], readable });
    const seen: unknown[] = [];
    const { art } = await run(f, { visionRevise: true, renderForReview: (design) => { seen.push((design as { art: Record<string, string> }).art.small); return image; } });
    assert.deepEqual(art, { small: svg(mark) }, readable);
    assert.deepEqual(seen, [svg("111111"), svg("222222")]);
  }
});

test("an edit keeps the picture, changes it or takes it off", async () => {
  const current = { ...DESIGN, art: { small: svg("777777") } };
  const edit = { mode: "edit" as const, prompt: "bigger text", current };
  const keep = fake({ plan: { change: "keep" } });
  assert.deepEqual((await run(keep, edit)).art, { small: svg("777777") });
  assert.ok(keep.told.every((t) => !t.text.includes("<rect")));
  assert.equal((await run(fake({ plan: { change: "remove" } }), edit)).art, undefined);
  const change = fake({ plan: { ...PLAN, change: "draw" }, draw: [svg("888888")] });
  assert.deepEqual((await run(change, { ...edit, prompt: "make it night" })).art, { small: svg("888888") });
  assert.match(change.told.find((t) => t.who === "draw")!.text, /#777777/);
  // A planner that fails must not cost the picture.
  assert.deepEqual((await run(fake({}), edit)).art, { small: svg("777777") });
  // Without a picture, a plain edit does not even ask.
  const plain = fake({ plan: PLAN });
  await run(plain, { ...edit, current: DESIGN });
  assert.equal(plain.count("plan"), 0);
});

test("a new widget is judged by the planner, a plain one being changed only when a drawing is asked for", async () => {
  for (const [mode, prompt, plans] of [
    ["create", "a countdown with a mountain", 1], ["create", "a streak tracker, no drawings", 0],
    ["edit", "make it blue", 0], ["edit", "cute look", 0], ["edit", "draw a mountain behind it", 1], ["edit", "withdraw 500 pesos", 0],
  ] as const) {
    const f = fake({ plan: { picture: null } });
    const { art } = await run(f, { mode, prompt, ...(mode === "edit" ? { current: DESIGN } : {}) });
    assert.equal(f.count("plan"), plans, prompt);
    assert.equal(art, undefined);
  }
});

const finished = { print: "lotus", colours: ["#10243A","#FFB678","#A771FF"] };
test("a finished print goes to the review and final without a drawing call or a readability vote", async () => {
  const f = fake({ plan: finished });
  const seen: unknown[] = [];
  const { result, events, art } = await run(f, {
    visionRevise:true, renderForReview: d=>{ seen.push((d as {art?:unknown}).art);return image; }
  });
  assert(result.ok);
  assert.match(art!.small,/viewBox="0 0 170 170"/);
  assert(art!.small.includes("#FFB678"));
  assert.deepEqual(seen[0],art);
  assert.deepEqual(events.filter(e=>e.type==="done").map(e=>(e.design as {art:unknown}).art),[art]);
  assert.equal(f.count("plan"),1);
  assert.equal(f.count("draw")+f.count("readable"),0);
  assert(f.told.some(t=>t.who==="design"&&t.text.includes("lotus")&&t.text.includes("bottom right")));
  assert(f.told.every(t=>!t.text.includes("<ellipse")));
});
test("a print allocates space by family and is omitted from a busy corner",async()=>{
  const tile=(alignment:string)=>({...DESIGN.layouts.small,frame:{...DESIGN.layouts.small.frame,alignment}});
  const design={...DESIGN,layouts:{small:tile("bottomTrailing"),medium:tile("topLeading"),large:tile("topLeading")}};
  const f=fake({plan:finished,design});
  const {result,art}=await run(f,{sizes:["small","medium","large"]});
  assert(result.ok);
  assert.equal(art?.small,undefined);
  assert.match(art!.medium,/viewBox="0 0 364 170"/);
  assert.match(art!.large,/viewBox="0 0 364 382"/);
  assert.equal(f.count("draw"),0);
});
test("print plans respect attached photos, explicit refusals, legacy clients and saved pictures",async()=>{
  for(const more of [{art:false},{context:'one image node with "ref": "attached"'},{prompt:"Type only please"},{prompt:"No graphics"}]){
    const f=fake({plan:finished});
    assert.equal((await run(f,more)).art,undefined);
    assert.equal(f.count("plan"),0);
  }
  for(const plan of [{...finished,print:"constructor"},{...finished,colours:["#030303","white","url(#bad)"]}]){
    const f=fake({plan});
    assert.equal((await run(f)).art,undefined);
    assert.equal(f.count("draw"),0);
  }
  const old={small:svg("888888")};
  const edit={mode:"edit" as const,prompt:"draw a lotus",current:{...DESIGN,art:old}};
  const keep=fake({plan:{...finished,change:"keep"}});
  assert.deepEqual((await run(keep,edit)).art,old);
  const change=fake({plan:{...finished,change:"draw"}});
  assert((await run(change,edit)).art!.small.includes("linearGradient"));
  assert.equal(change.count("draw"),0);
});

test("a stalled redraw is cancelled and leaves the original picture", async () => {
  const f = fake({ plan: { ...PLAN, change: "draw" } });
  const original = f.provider.stream.bind(f.provider);
  let cancelled = false;
  f.provider.stream = async function* (request) {
    if (!request.system.startsWith("You draw")) return yield* original(request);
    await new Promise<void>(resolve => request.signal!.addEventListener("abort", () => { cancelled = true; resolve(); }));
  };
  const current = { ...DESIGN, art: { small: svg("777777") } };
  const { art } = await run(f, { current, mode: "edit", artBudgetMs: 50 });
  assert.equal(cancelled, true);
  assert.deepEqual(art, current.art);
});
