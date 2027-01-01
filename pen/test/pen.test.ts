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

test("native cancellation interrupts ordinary and collection loops", () => {
  for (const loop of ["for(let i=0;i<4000;i++){}", "for(const n of Array(4000)){}", "for(const n of Array(4000)) void n;"]) {
    let polls = 0;
    const pen = open(`function widget(d){${loop} return tile(170,"#000","#000","")}`, 170, 170, [], () => ++polls > 1);
    assert.match(pen.draw({}).error, /cancelled/);
  }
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

test("a short final line balances without stranding a short opening word", () => {
  const pen = open('function widget(d){return card(170,{ground:["#fff","#eee"],ui:[label({at:[85,85],text:d.s,size:15,max:d.w,color:"#111111"})]})}', 170, 170);
  const lines = (s: string, w: number) => pen.draw({ s, w }, { words: 1 }).words.map((a: { s: string }) => a.s);
  assert.deepEqual(lines("Named after Ernest Rutherford", 119), ["Named after", "Ernest Rutherford"]);
  assert.deepEqual(lines("Call with Alexandra about the lease", 150), ["Call with Alexandra", "about the lease"]);
  assert.deepEqual(lines("Not logged yet", 67), ["Not logged", "yet"]);
});

test("a calendar row makes room for the full title before cutting it", () => {
  const pen = open('function widget(d){return card(364,{ground:["#fff","#eee"],ui:[list({box:[16,16,332,114],items:d.items,style:"rules",ink:"#111111",mute:"#222222",accent:"#333333"})]})}', 364, 170);
  const title = "Quarterly planning review with the design team", value = "Thu, Dec 31, 10:59 AM";
  const steps = pen.draw({ items: [title, "Dentist", "Lunch"].map(name => ({ name, value })) }, {words: 1});
  const text = steps.words.map((w: { s: string }) => w.s).join(" ");
  assert.equal(text, [title, value, "Dentist", value, "Lunch", value].join(" "));
  assert.deepEqual(pen.check(steps, true).facts, []);
});

test("free labels separate in the drawing and measurement, but stay put in tap areas", () => {
  const pen = open('function widget(d){return card(170,{ground:["#fff","#eee"],ui:[label({at:[85,50],text:"Title",size:32,color:"#111111"}),label({at:[85,70],text:"Detail",size:14,color:"#111111"}),d.tap?tapArea(10,60,150,45,{key:"a",toggle:true,say:"Test"}):""]})}', 170, 170);
  const free = pen.draw({ tap: false }, { words: 1 }), pinned = pen.draw({ tap: true }, { words: 1 });
  assert.deepEqual(pen.check(free).facts, []);
  assert.ok(free.words[1].y > pinned.words[1].y);
  assert.ok(pen.check(pinned).facts.some((s: string) => s.includes("overlaps")));
  for (const d of [free, pinned]) assert.equal(d.items.find((a: unknown[]) => a[0] === "t" && a[3] === "Detail")[2], d.words[1].y);
});

test("a two-line headline keeps its leading above a timestamp", () => {
  const pen = open('function widget(d){return card(170,{ground:["#ffffff","#eeeeee"],ui:[label({at:[85,50],text:"10 min",size:40,color:"#111111"}),label({at:[85,77],text:"ago",size:23,color:"#111111"}),label({at:[85,99],text:"Thu 9:51 AM",size:14,color:"#111111"})]})}', 170, 170);
  const words = pen.draw({}, { words: 1 }).words;
  const gap = words[2].y - words[2].z * .73 - (words[1].y + words[1].z * .22);
  assert.ok(gap > 3);
});

test("short and full hex colors give identical gauge ticks", () => {
  const pen = open('function widget(d){return card(170,{ground:["#ffffff","#ffffff"],ui:[gauge({at:[85,85],radius:45,value:.45,colors:d.colors,ink:"#222222"})]})}', 170, 170);
  const short = pen.draw({ colors: ["#18a","#fff"] });
  assert.equal(short.error, undefined);
  assert.deepEqual(short.items, pen.draw({ colors: ["#1188aa","#ffffff"] }).items);
});

const progressPen = () => open('function widget(d){return card(170,{ground:["#fff","#eee"],ui:[progress({box:[15,20,140,100],value:d.v,make:d.make,colors:["#002288","#5599ff"],mute:"#aaaaaa"})]})}', 170, 170);

test("a drum fills from empty to full, with the wave following the reading", () => {
  const pen = progressPen();
  const drum = (v: number) => pen.draw({ v, make: "drum" }).items;
  assert.ok(!drum(0).some((item: unknown[]) => item[0] === "g"));
  // Integrate the two wave silhouettes inside the circular clip. A linear
  // height scale would understate low readings and overstate high ones.
  let previous = 0;
  for (const v of [.03, .15, .25, .5, .75, .85, .97]) {
    const waves = drum(v).at(-1)[5] as [string, string][];
    const radius = 36.26, dx = 2 * radius / 32;
    const fractions = waves.map(([, path]) => {
      const points = Array.from(path.matchAll(/[ML]([\d.]+) ([\d.]+)/g)).slice(0, 33);
      const area = points.reduce((sum, [, x, y]) => {
        const half = Math.sqrt(Math.max(0, radius ** 2 - (Number(x) - 85) ** 2));
        return sum + dx * Math.max(0, Math.min(2 * half, 70 + half - Number(y)));
      }, 0);
      return area / (Math.PI * radius ** 2);
    });
    const fill = (fractions[0]! + fractions[1]!) / 2;
    assert.ok(fill > previous && Math.abs(fill - v) < .025, `${v} drew ${fill}`);
    previous = fill;
  }
  assert.equal(drum(1).at(-1)[0], "p");
});

test("a small striped fill is proportional even below one corner diameter", () => {
  const pen = progressPen();
  for (const v of [.01, .05, .1, .5, 1]) {
    const svg = pen.raw.svg(JSON.stringify({ v, make: "stripes" }));
    const width = /<rect x="15" [^>]*width="([\d.]+)"[^>]*fill="url\(/.exec(svg)![1];
    assert.ok(Math.abs(Number(width) - 140 * v) < .01);
  }
});

test("a gauge caption near either edge stays inside the card", () => {
  const pen = open('function widget(d){voice("rounded");return card(364,{ground:["#fff","#eee"],ui:[gauge({at:[d.x,85],radius:50,value:0,big:"Aunt Li",colors:["#ffffff","#ffffff"],ink:"#222222"})]})}', 364, 170);
  for (const x of [32, 182, 332]) {
    const [word] = pen.draw({ x }, { words: 1 }).words;
    assert.equal(word.s, "Aunt Li");
    assert.ok(word.l >= 9 && word.r <= 355);
    assert.ok(Math.abs((word.l + word.r)/2 - x) <= 5.01);
  }
});

test("a single answer is centered in its panel beside a timetable", () => {
  const code = 'function widget(d){return card(364,{ground:["#fff","#eee"],ui:[layout({w:364,ink:"#111111",mute:"#222222",panel:{side:"left",color:"#abcdef"},cols:[[{label:"Next ferry",value:"09:30",size:"hero",note:"Today"}],[{label:"Sailings"},{rows:d.times}]]})]})}';
  const data = {times:["06:45","09:30","13:15","17:00","20:20"].map(name => ({ name }))};
  const pen = open(code, 364, 170, [data]);
  const result = pen.draw(data, { words: 1 });
  const [heading, , note, list] = result.words;
  assert.equal(note.s, "Today");
  assert.ok(Math.abs((heading.y - heading.z * .72 + note.y)/2 - 85) < 2);
  assert.ok(list.y < heading.y);
  assert.deepEqual(pen.check(result, true).facts, []);
});

test("an empty state can explain itself with its title alone", () => {
  const code = 'function widget(d){return card(364,{ground:["#ffffff","#eeeeee"],ui:[layout({w:364,ink:"#111111",mute:"#222222",empty:d})]})}';
  const data = { icon: "calendar", title: "No events", note: "Next 30 days" };
  const pen = open(code, 364, 170, [data]);
  assert.equal(pen.error, undefined);
  const words = pen.draw(data, { words: 1 }).words.map((w: { s: string }) => w.s);
  assert.equal(words.join(" "), "No events Next 30 days");
  assert.match(pen.draw({ label: "Calendar" }).error, /title/);
});
