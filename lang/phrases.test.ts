import { test } from "node:test";
import assert from "node:assert/strict";
import { evaluate, extractInterpolations, interpolate, type Ctx } from "./expr.ts";
import { typesetPhrase } from "./phrases.ts";
import { MAX_EXPR_LENGTH,MAX_STRING } from "./limits.ts";

const sample=(n:number)=>({data:{n,name:"Port Alma"}} as Ctx);
const contexts=[sample(0),sample(7),sample(-3)];
test("conditional copy preserves arithmetic, literal spaces and the exact number on refresh",()=>{
  const raw='{{ data.n > 0 ? data.n + 1 + "  ahead" : data.n < 0 ? "Behind by " + abs(data.n) : "Even" }}';
  assert.equal(interpolate(raw,sample(2)),"");
  const fixed=typesetPhrase(raw,contexts);
  assert.equal(interpolate(fixed,sample(0)),"Even");
  for(let n=1;n<=48;n++){
    assert.equal(interpolate(fixed,sample(n+.25)),(n+1.25)+"  ahead");
    assert.equal(interpolate(fixed,sample(-n)),"Behind by "+n);
  }
  assert.equal(typesetPhrase(fixed,contexts),fixed);
});

test("nested copy can include names, signs, completion states and several interpolations",()=>{
  const text='{{data.name + (data.n == 0 ? " open" : " in " + abs(data.n) + (data.n > 0 ? " minutes" : " days"))}} ({{data.n}})';
  const fixed=typesetPhrase(text,contexts);
  assert.deepEqual(contexts.map(c=>interpolate(fixed,c)),["Port Alma open (0)","Port Alma in 7 minutes (7)","Port Alma in 3 days (-3)"]);
  assert.equal(interpolate(typesetPhrase('{{data.n+" said \\"ok\\""}}',contexts),sample(4)),'4 said "ok"');
});
test("do not change pure addition, valid joins, invalid inputs, absent values or string data",()=>{
  for(const text of ["{{ data.n + 2 }}","{{data.name + \"!\"}}",'{{data.n + data.missing + "m"}}',
    '{{data.missing + "m"}}','{{"x" + data.n','{{data.n + }}','{{ data.n / 0 + " m" }}',"A + B", "{{data.n + 0}}"])
    assert.equal(typesetPhrase(text,contexts),text);
  assert.equal(evaluate('data.n + " min"',sample(2)),null);
});
test("compact harmless formatting only, staying inside native limits",()=>{
  const long='{{ data.n  >   0  ?  "'+"several    words"+'"  :  '+" ".repeat(179)+'"no"  }}';
  const result=typesetPhrase(long,contexts);
  assert(extractInterpolations(result).every(i=>i.expr.length<=MAX_EXPR_LENGTH));
  assert.equal(interpolate(result,sample(1)),"several    words");
  assert.equal(interpolate(result,sample(0)),"no");
  const oversized="x".repeat(MAX_STRING)+'{{ data.n+" minutes" }}';
  assert.equal(typesetPhrase(oversized,contexts),oversized);
});

test("fallback wording stays text while boolean guards remain boolean",()=>{
  const input='{{ data.n == 0 ? "Rest" : (data.name || (data.n > 0 ? "Ready" : "Hold")) }}';
  const output=typesetPhrase(input,contexts);
  assert.equal(interpolate(output,sample(1)),"Port Alma");
  assert.equal(interpolate(output,{data:{n:3,name:""}}),"Ready");
  assert.equal(interpolate(output,{data:{n:-1,name:null}}),"Hold");
  assert.equal(interpolate(output,sample(0)),"Rest");
  for(const bool of ['{{ data.n || data.name }}','{{data.name || data.n ? "Yes" : "No"}}',
    '{{data.n || "Yes"}}'])assert.equal(typesetPhrase(bool,contexts),bool);
});
