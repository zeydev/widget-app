// Normalize draft copy before validation. The expression language still
// rejects adding a number and a string. A model describing e.g. n + " days"
// usually means the native text template {{n}}{{" days"}}. Expand just that
// presentation operation. Leave arithmetic and every data source untouched.
import { evaluate, extractInterpolations, parseExpr, type Ctx, type ExprNode } from "./expr.ts";
import { MAX_EXPR_LENGTH, MAX_STRING } from "./limits.ts";

function print(n:ExprNode):string {
  switch(n.kind) {
    case "ident":return n.name;
    case "literal": {
      if(typeof n.value==="number"&&!Number.isFinite(n.value))throw Error("Invalid number");
      return JSON.stringify(n.value);
    }
    case "member":return print(n.object)+"."+n.field;
    case "index":return print(n.object)+"["+print(n.index)+"]";
    case "call":return n.name+"("+n.args.map(print).join(",")+")";
    case "unary":return "("+n.op+print(n.arg)+")";
    case "binary":return "("+print(n.left)+n.op+print(n.right)+")";
    case "ternary":return "("+print(n.cond)+"?"+print(n.then)+":"+print(n.otherwise)+")";
  }
}
function literalText(n:ExprNode):boolean {
  switch(n.kind){
    case "literal":return typeof n.value==="string";
    case "binary":return n.op==="+"&&(literalText(n.left)||literalText(n.right));
    case "ternary":return literalText(n.then)&&literalText(n.otherwise);
    case "call":return ["format","dateFormat","plural","upper","lower","pad"].includes(n.name);
    default:return false;
  }
}
// Preserve precedence: a+b+" kg" has one arithmetic quantity, (a+b).
// Ternary fragments each keep their original guard. Unselected branches
// (including potentially out of range lookups) stay lazy on both platforms.
function fragments(n:ExprNode):string[] {
  if(n.kind==="binary"&&n.op==="+"&&literalText(n))return [...fragments(n.left),...fragments(n.right)];
  if(n.kind==="ternary"){
    const yes=fragments(n.then),no=fragments(n.otherwise);
    if(yes.length>1||no.length>1){
      const guard=print(n.cond);
      return Array.from({length:Math.max(yes.length,no.length)},(_,i)=>
        guard+"?"+(yes[i]??'""')+":"+(no[i]??'""'));
    }
  }
  return [print(n)];
}

function compact(src:string) {
  // Never edit quoted whitespace. Preserve boundaries between tokens that
  // could otherwise turn malformed input into a different identifier/number.
  return src.replace(/"(?:\\.|[^"\\])*"|[ \r\t\n]+/g,(s,i)=>{
    if(s.startsWith('"'))return s;
    const a=src[i-1],b=src[i+s.length];
    return a&&b&&(/[\w.]/.test(a)&&/[\w.]/.test(b)||/[<>=!&|]/.test(a)&&/[=&|]/.test(b))?" ":"";
  });
}
// A common draft idiom from JavaScript is optionalText || "fallback".
// Sill's || is strictly boolean. Only in a returned piece of copy, where
// the left operand is a text field and the right is text, make it explicit.
// Never touch a condition, a boolean label or an arithmetic operand.
function textFallback(n:ExprNode,contexts:Ctx[]):ExprNode {
  if(n.kind==="ternary"){
    const yes=textFallback(n.then,contexts),no=textFallback(n.otherwise,contexts);
    return yes===n.then&&no===n.otherwise?n:{...n,then:yes,otherwise:no};
  }
  if(n.kind!=="binary"||n.op!=="||"||n.left.kind!=="member"||!literalText(n.right))return n;
  const left=print(n.left);
  const examples=contexts.map(c=>evaluate(left,c));
  if(!examples.some(v=>typeof v==="string")||!examples.every(v=>v===null||typeof v==="string"))return n;
  return {kind:"ternary",cond:n.left,then:n.left,otherwise:n.right,pos:n.pos};
}

function replaceExpression(raw:string,contexts:Ctx[]):string {
  const inner=raw.trim();
  let src=inner.length>MAX_EXPR_LENGTH?compact(inner):inner;
  const original="{{"+raw+"}}";
  let tree:ExprNode;
  try {tree=parseExpr(src);}catch{return original;}
  if(src.includes("||")&&contexts.some(c=>typeof evaluate(src,c)==="boolean")){
    const explicit=textFallback(tree,contexts);
    if(explicit!==tree){
      try{
        const printed=print(explicit);
        if(printed.length<=MAX_EXPR_LENGTH){
          tree=parseExpr(printed);
          src=printed;
        }
      }catch{return original;}
    }
  }
  const valid=src===inner?original:"{{"+src+"}}";
  if(!src.includes("+")||!contexts.length||!contexts.some(c=>evaluate(src,c)===null))return valid;
  try{
    const parts=fragments(tree);
    if(parts.length<2||parts.length>10||parts.some(p=>p.length>MAX_EXPR_LENGTH))return valid;
    let fixed=false;
    for(const ctx of contexts){
      const before=evaluate(src,ctx);
      const values=parts.map(p=>evaluate(p,ctx));
      if(!values.every(v=>typeof v==="number"||typeof v==="string"))return valid;
      if(before!==null){
        if(values.join("")!==String(before))return valid;
      }else{
        // Never manufacture a suffix from a missing value or broken syntax.
        if(!values.some(v=>typeof v==="number")||!values.some(v=>typeof v==="string"&&v.length))return valid;
        fixed=true;
      }
    }
    return fixed?parts.map(p=>"{{"+p+"}}").join(""):valid;
  }catch{return valid;}
}

/** Does not evaluate arbitrary language or introduce a new saved format. */
export function typesetPhrase(text:string,contexts:Ctx[]):string {
  if(text.length>MAX_STRING||!text.includes("{{"))return text;
  let result="",last=0;
  for(const i of extractInterpolations(text)){
    if(i.unclosed)return text;
    result+=text.slice(last,i.start)+replaceExpression(i.expr,contexts);
    last=i.start+i.expr.length+4;
  }
  result+=text.slice(last);
  return result.length<=MAX_STRING?result:text;
}
