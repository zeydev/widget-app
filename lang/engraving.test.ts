import test from "node:test";
import assert from "node:assert/strict";
import { engraving, motifs } from "./engraving.ts";
import { artHtml, checkArt, MAX_ART_CHARS } from "./art.ts";

const ink={ink:"#FFFFFF",ground:"#121721",accent:"#5EED93",end:"#73D3E5",muted:"#CCCCCC"};
test("illustrations stay inside the shared SVG budget at icon and panel size",()=>{
  for(const kind of motifs)for(const [width,x,size] of [[170,14,22],[170,80,76],[364,205,142]]){
    const bounds={x,y:14,w:size,h:size};
    const svg=engraving(kind,ink,width,bounds);
    assert(svg.length<MAX_ART_CHARS);
    assert.deepEqual(checkArt(svg,width,170),[]);
    const expanded=artHtml(svg,width,170,"print123");
    assert(expanded.includes('viewBox="0 0 '+width+' 170"'));
    assert(!expanded.includes('url(#wash)'));
    for(const [,id] of expanded.matchAll(/url\(#([^)]+)\)/g)){
      assert(id.startsWith("print123-"));
      assert(expanded.includes('id="'+id+'"'));
    }
    assert.equal(engraving(kind,ink,width,bounds),svg);
  }
});
test("unknown names, injected colors and off-canvas illustration frames are refused",()=>{
  const area={x:20,y:14,w:45,h:45};
  for(const name of ["constructor","unknown","__proto__"])
    assert.throws(()=>engraving(name as typeof motifs[number],ink,170,area));
  assert.throws(()=>engraving("apple",{...ink,accent:'red" onload="run'},170,area));
  for(const patch of [{w:0},{h:-1},{x:146},{y:151},{x:NaN},{h:Infinity}])
    assert.throws(()=>engraving("hills",ink,170,{...area,...patch}));
});
