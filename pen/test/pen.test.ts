// The kit the way the phone loads it: steps out, faults named, and no way for a
// widget's code to hang or reach outside.
import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";
import { build, target } from "../../scripts/build-pen.mjs";
import { open } from "./load.ts";

const tile = (inside: string): string => `function widget(d){return tile(170,"#223344","#112233",${inside})}`;
const folder = join(import.meta.dirname!, "designs");

test("the built kit is up to date", () => {
  assert.equal(readFileSync(target, "utf8").replaceAll("\r\n", "\n"), build());
});

test("every sample design draws with ordinary and extreme data", () => {
  for (const name of readdirSync(folder)) {
    const { w, h, samples, hard, code } = JSON.parse(readFileSync(join(folder, name), "utf8"));
    const pen = open(code, w, h, samples);
    assert.equal(pen.error, undefined, name);
    for (const data of [...samples, ...(hard ?? [])]) {
      const steps = pen.draw(data, { words: 1 });
      assert.equal(steps.error, undefined, name);
      assert.ok(steps.items.length > 0 && steps.w === w && steps.h === h, name);
      assert.ok(!/null|NaN/.test(JSON.stringify(steps.items)), name);
      assert.ok(Array.isArray(pen.check(steps, true).facts), name);
    }
  }
});

test("the same data gives the same picture", () => {
  const pen = open(tile('T(16,90,String(Math.random()),20,"#fff")+T(16,40,String(Date.now()),12,"#fff")'), 170, 170);
  assert.deepEqual(pen.draw({}, { now: 1.8e12 }), pen.draw({}, { now: 1.8e12 }));
  assert.ok(pen.draw({}, { now: 1.8e12 }).say.includes("1800000000000"));
});

test("buttons and clocks are handed to iOS", () => {
  const code = tile('tx(16,31,"Water",13,"#fff")+timer(154,150,20,"#ffffff",{to:d.t,a:"end"})+tapArea(110,40,44,44,{key:"water",add:1,say:"Add a glass"})');
  const pen = open(code, 170, 170, [{ t: 1.8e12 }]), steps = pen.draw({ t: 1.8e12 }, { now: 1.8e12 - 3725_000 });
  assert.deepEqual(steps.taps, [[110, 40, 44, 44, { key: "water", say: "Add a glass", add: 1 }]]);
  assert.equal(steps.live.length, 1);
  assert.equal(steps.live[0][2], "1:02:05");
  assert.equal(steps.live[0][7], 1.8e12);
  assert.deepEqual(steps.say, ["Water"]);
});

test("a button too small to press is a fault", () => {
  const pen = open(tile('tapArea(110,40,20,20,{key:"water",add:1,say:"Add"})'), 170, 170);
  assert.ok(pen.check(pen.draw({}, { words: 1 })).facts.some((fact: string) => /button|tap/i.test(fact)));
});

test("a loop that never ends is stopped", () => {
  for (const loop of ["while(true){}", "for(;;){}", "do{}while(true)", "let i=0;while(i<1)i*=1;"]) {
    const started = performance.now(), pen = open(`function widget(d){${loop} return tile(170,"#000","#000","")}`, 170, 170, [{}]);
    assert.match(String(pen.error ?? pen.draw({}).error), /too long/, loop);
    assert.ok(performance.now() - started < 3000, loop);
  }
  assert.match(open(tile('"a".repeat(1e9)'), 170, 170).draw({}).error, /too long/);
});

test("code that is not a drawing is refused", () => {
  for (const code of ["eval('1')", "Function('1')", "fetch('x')", "(()=>{}).constructor('1')", "import('x')", "({})['constructor']", "globalThis", "SILL_LIMIT=1e99", "setTimeout(()=>{},1)"]) {
    assert.ok(open(`function widget(d){${code};return tile(170,"#000","#000","")}`, 170, 170).error, code);
  }
  assert.match(open("const a=1", 170, 170).error!, /function widget/);
  assert.match(open("function widget(d){ return `", 170, 170).error!, /not closed/);
  assert.ok(open("x".repeat(60_001), 170, 170).error);
});

test("a name spelled in pieces leads nowhere either", () => {
  for (const f of ["()=>{}", "function*(){}", "async()=>{}", "Math.max"].filter((f) => !f.startsWith("async"))) {
    const pen = open(`function widget(d){const k="con"+"structor";return tile(170,"#000","#000",T(16,90,String((${f})[k]&&(${f})[k]("return 7")()),20,"#fff"))}`, 170, 170);
    const steps = pen.draw({}, { words: 1 });
    assert.ok(steps.error || !JSON.stringify(steps.words).includes('"7"'), f);
  }
});

test("the Swift tests read the steps this kit makes", async () => {
  const { fixture, saved } = await import("./fixture.ts"), { check } = await import("../../lang/checker.ts"), { buildContext } = await import("../../lang/context.ts"), { evaluate } = await import("../../lang/expr.ts"), { plainValue } = await import("../../ai/pen.ts");
  const now = fixture(), design = now.design;
  assert.deepEqual(saved(), JSON.parse(JSON.stringify(now)), "run: node pen/test/fixture.ts");
  const at = new Date(now.now);
  assert.deepEqual(check(design, { now: at }).errors, []);
  const context = buildContext(design, { now: at });
  assert.equal(plainValue(evaluate(design.pen.inputs.next, context)), 1_800_003_600_000);
});

test("a list alone in a large card reaches the foot of it", () => {
  const code = `function widget(d){return card(364,{ground:["#F1FAF5","#DCEFE6"],ui:[layout({w:364,ink:"#153B36",mute:"#52716A",accent:"#007C69",top:{icon:"house.fill",label:"Chores"},cols:[[{rows:d.rows}]]})]})}`;
  const rows = ["Vacuum", "Bathroom", "Bins", "Cook"].map((name) => ({ name, sub: "Monday", value: "Ana" }));
  const menu = ["Pasta", "Tacos", "Soup", "Curry", "Pizza"].map((value, i) => ({ name: `Day ${i + 1}`, value }));
  for (const [source, list] of [[code, rows], [code.replace("{rows:d.rows}", "{rows:d.rows,leader:true}"), menu]] as const) {
    const steps = open(source, 364, 382, [{ rows: list }]).draw({ rows: list }, { words: 1 });
    assert.equal(steps.error, undefined);
    const lowest = Math.max(...steps.words.map((w: { y: number }) => w.y));
    assert.ok(lowest > 330 && lowest < 370, `the last line stands at ${lowest}`);
  }
});

test("a short date gets smaller before it breaks over two lines", () => {
  const code = 'function widget(d){voice("rounded");return card(170,{ground:["#fff","#eee"],ui:[label({at:[16,90],text:d.t,size:13,align:"left",color:"#112233",max:d.max})]})}';
  const pen = open(code, 170, 170), one = pen.draw({ t: "Wed, Dec 30", max: 400 }, { words: 1 }).words[0];
  const words = pen.draw({ t: "Wed, Dec 30", max: (one.r - one.l) * .88 }, { words: 1 }).words;
  assert.equal(words.length, 1);
  assert.equal(words[0].s, "Wed, Dec 30");
});
