// One of the art planner's choices is a finished vector illustration.
// It has no live meaning. Place it only in a real gap in every sampled
// layout, without moving, shrinking or deleting any of the user's content.
import { buildContext } from "../lang/context.ts";
import { parseHex, contrastRatio } from "../lang/checker.ts";
import { engraving, motifs, type Motif } from "../lang/engraving.ts";
import type { Value } from "../lang/expr.ts";
import { layoutWidgetHtml } from "../lang/layout.ts";
import { renderWidget, renderHasErrorBox, renderHasMissingLayout } from "../lang/render.ts";
import { moments } from "../lang/states.ts";
import type { GenerateOptions, Size } from "./generate.ts";

type Box = { x:number; y:number; w:number; h:number };
type Print = { kind:Motif; ground:string; accent:string; end:string; ink:string };
type Options = Pick<GenerateOptions,"now"|"timeZone"|"liveValues">;
type Obj = Record<string,unknown>;
const object=(v:unknown):v is Obj=>!!v&&typeof v==="object"&&!Array.isArray(v);
const solid=(v:unknown):v is string=>typeof v==="string"&&/^#[\da-f]{6}$/i.test(v);
const ratio=(a:string,b:string)=>contrastRatio(parseHex(a)!,parseHex(b)!);

export function illustration(plan:Obj):Print|undefined {
  const kind=plan.print;
  if(typeof kind!=="string"||!motifs.includes(kind as Motif))return;
  if(!Array.isArray(plan.colours)||!plan.colours.every(solid))return;
  const [ground,accent,end]=plan.colours;
  if(!ground||!accent||!end)return;
  const ink=ratio("#FFFFFF",ground)>ratio("#101116",ground)?"#FFFFFF":"#101116";
  // Avoid a nearly invisible drawing on an otherwise valid background.
  return {kind:kind as Motif,ground,ink,accent:ratio(accent,ground)<2?ink:accent,end:ratio(end,ground)<1.5?ink:end};
}

const areas:Record<Size,{width:number;height:number;max:number;min:number;words:string}>={
  small:{width:170,height:170,max:76,min:38,words:"small: lead at top left, leave the bottom right 72x72 free"},
  medium:{width:364,height:170,max:140,min:58,words:"medium: left column up to 180pt, leave the right 146pt free"},
  large:{width:364,height:382,max:178,min:84,words:"large: words above, leave the bottom 170pt free"},
  extraLarge:{width:364,height:594,max:260,min:110,words:"extraLarge: words above, leave the bottom 260pt free"}
};
export function illustrationBrief(print:Print,sizes:Size[]){
  return [
    "A single "+print.kind+" illustration will be added behind your layout. Leave clear space for it.",
    sizes.map(s=>areas[s].words).join(". ")+". Keep essential words, values and controls first.",
    "Set the root background to "+print.ground+". Use "+print.ink+" for text and "+print.accent+" only where legible. No paletteDark or other decoration.",
  ].join("\n");
}

// The renderer uses generic divs for controls and graphics. Retain the
// whole frame, including button hit areas and the background of a panel.
function fixedFrames(root:Obj,path:string){
  const keys=new Set<string>();
  function walk(node:unknown,key:string){
    if(!object(node))return;
    if((node.type!=="text"&&!["hstack","vstack","zstack","spacer","foreach"].includes(String(node.type)))||
        (key!==path&&node.background!==undefined))keys.add(key);
    if(Array.isArray(node.children))node.children.forEach((c,i)=>walk(c,key+".children["+i+"]"));
    if(node.child)walk(node.child,key+".child");
    if(node.overlay)walk(node.overlay,key+".overlay");
  }
  walk(root,path);
  return keys;
}
function room(occupied:Box[],size:Size):Box|undefined{
  const {width,height,max,min}=areas[size];
  const clear=(p:Box)=>occupied.every(b=>p.x>=b.x+b.w+8 || p.y>=b.y+b.h+8 ||
    p.x+p.w+8<=b.x || p.y+p.h+8<=b.y);
  // Keep the selected corner across refreshes. Try a smaller plate, then
  // other free positions in the same half. Never paint over a button.
  for(let d=max;d>=min;d-=2){
    const right=width-14-d, bottom=height-14-d;
    const xs=size==="large"?[(width-d)/2,right,14]:[right];
    const ys=size==="medium"?[(height-d)/2,bottom,14]:[bottom];
    for(const x of xs)for(const y of ys){
      const plate={x,y,w:d,h:d};
      if(clear(plate))return plate;
    }
  }
}

export function printIllustration(print:Print,design:unknown,sizes:Size[],options:Options={}){
  const out:Partial<Record<Size,string>>={};
  if(!object(design)||!object(design.layouts))return out;
  const now=options.now??new Date();
  const timeZone=options.timeZone;
  const web=options.liveValues?.(design) as Record<string,Value>|undefined;
  const examples=[design,...moments(design,now,timeZone).map(m=>m.design)].map(d=>({
    doc:d,ctx:buildContext(d,{now,timeZone,web})
  }));
  for(const size of sizes){
    const root=design.layouts[size];
    if(!object(root)||typeof root.background!=="string")continue;
    const ground=root.background;
    const base=object(design.palette)?design.palette[ground]??ground:ground;
    const dark=object(design.paletteDark)?design.paletteDark[ground]??base:base;
    if(!solid(base)||!solid(dark)||base.toUpperCase()!==dark.toUpperCase()||
       base.toUpperCase()!==print.ground.toUpperCase())continue;
    const fixed=fixedFrames(root,"layouts."+size);
    const occupied:Box[]=[];
    let valid=true;
    for(const {doc,ctx} of examples){
      const html=renderWidget(doc,size,{ctx,paths:true});
      if(renderHasErrorBox(html)||renderHasMissingLayout(html)){valid=false;break;}
      const {boxes}=layoutWidgetHtml(html,size);
      for(const box of boxes){
        if(box.cs.effectiveOpacity<=0)continue;
        if(box.node.path&&fixed.has(box.node.path))occupied.push(box);
        else if(box.isText)occupied.push(...box.lines);
        else if(!box.children.length&&box.w>0&&box.h>0)occupied.push(box);
      }
    }
    if(!valid||!occupied.length)continue;
    const spot=room(occupied,size);
    const {width,height}=areas[size];
    if(spot)out[size]=engraving(print.kind,{...print,muted:print.ink},width,spot,height);
  }
  return out;
}
