// Mechanical fixes before spending a model turn. Only generated text is
// considered. Never rewrite a data value, a recorded action or a saved file.
import type { Finding } from "../lang/policy.ts";
import type { Ctx } from "../lang/expr.ts";
import { typesetPhrase } from "../lang/phrases.ts";

type Obj=Record<string,unknown>;
const object=(v:unknown):v is Obj=>!!v&&typeof v==="object"&&!Array.isArray(v);

function mapText(design:unknown, transform:(node:Obj,path:string)=>Obj) {
  if(!object(design)||!object(design.layouts))return design;
  const walk=(v:unknown,path:string):unknown=>{
    if(!object(v))return v;
    let next=v.type==="text"?transform(v,path):v;
    if(Array.isArray(v.children)){
      const children=v.children.map((child,i)=>walk(child,path+".children["+i+"]"));
      if(children.some((child,i)=>child!==(v.children as unknown[])[i]))next={...next,children};
    }
    for(const k of ["child","overlay"]){
      if(!v[k])continue;
      const item=walk(v[k],path+"."+k);
      if(item!==v[k])next={...next,[k]:item};
    }
    return next;
  };
  let layouts=design.layouts;
  for(const [size,root] of Object.entries(layouts)){
    const updated=walk(root,"layouts."+size);
    if(root!==updated)layouts={...layouts,[size]:updated};
  }
  return layouts===design.layouts?design:{...design,layouts};
}

export function prepareCopy(design:unknown) {
  if(!object(design))return design;
  const ctx={data:object(design.data)?design.data:{}} as Ctx;
  return mapText(design,node=>{
    if(typeof node.value!=="string")return node;
    const value=typesetPhrase(node.value,[ctx]);
    return value===node.value?node:{...node,value};
  });
}

/** Offer a small amount of native flexibility only for a line that was
 * actually cut off. A closer look at every sample must still pass. */
export function flexibleLines(design:unknown,findings:readonly Finding[]){
  const paths=new Set(findings.filter(f=>f.code==="text-ellipsis"&&f.action==="repair").map(f=>f.path));
  if(!paths.size)return design;
  return mapText(design,(node,path)=>{
    if(!paths.has(path)||node.lineLimit!==1||node.minimumScaleFactor!==undefined)return node;
    const size=object(node.font)?node.font.size:null;
    if(typeof size!=="number"||size<=12)return node;
    return {...node,minimumScaleFactor:Math.max(.88,12/size)};
  });
}
