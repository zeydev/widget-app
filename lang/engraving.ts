// Small print illustrations for Sill's existing offline art renderer. These
// do not encode a quantity. Values, icons and all live marks stay in nodes.
import { checkArt } from "./art.ts";

type Paint = {ink:string; muted:string; ground:string; accent:string; end:string};
type Bounds = {x:number;y:number;w:number;h:number};
const fmt=(n:number)=>String(Math.round(n*100)/100);
const repeat=(n:number,f:(i:number)=>string)=>Array.from({length:n},(_,i)=>f(i)).join("");
const rad=(deg:number)=>deg*Math.PI/180;
const point=(x:number,y:number)=>fmt(x)+" "+fmt(y);

function plate(p:Paint) {
  const {ink,ground,accent,end}=p;
  const gradient=(id:string,start:string,mid:string,finish:string,vector=[0,0,1,1])=>
    '<linearGradient id="'+id+'" x1="'+vector[0]+'" y1="'+vector[1]+'" x2="'+vector[2]+'" y2="'+vector[3]+'">'+
    '<stop offset="0" stop-color="'+start+'"/><stop offset=".55" stop-color="'+mid+'"/><stop offset="1" stop-color="'+finish+'"/></linearGradient>';
  const paints='<defs>'+gradient("wash",end,accent,ground)+gradient("bloom",ink,end,accent,[0,0,0,1])+
    gradient("silk",accent,end,ink,[0,1,1,0])+gradient("depth",accent,ground,ground,[0,0,0,1])+
    '<radialGradient id="light" cx=".43" cy=".38" r=".64"><stop offset="0" stop-color="'+end+'"/>'+
    '<stop offset=".56" stop-color="'+accent+'"/><stop offset="1" stop-color="'+ground+'"/></radialGradient></defs>';
  const wash="url(#wash)",bloom="url(#bloom)",silk="url(#silk)",light="url(#light)",depth="url(#depth)";
  const fill=(d:string,c:string,alpha=1)=>'<path d="'+d+'" fill="'+c+'" opacity="'+fmt(alpha)+'"/>';
  const line=(d:string,c:string,width=1,alpha=1)=>'<path d="'+d+'" stroke="'+c+'" stroke-width="'+fmt(width)+'" opacity="'+fmt(alpha)+'" fill="none"/>';
  const oval=(x:number,y:number,rx:number,ry:number,c:string,stroke=0,a=1)=>
    '<ellipse cx="'+fmt(x)+'" cy="'+fmt(y)+'" rx="'+fmt(rx)+'" ry="'+fmt(ry)+'" opacity="'+fmt(a)+'" '+
    (stroke?'fill="none" stroke="'+c+'" stroke-width="'+fmt(stroke)+'"':'fill="'+c+'"')+'/>';
  const dot=(x:number,y:number,r:number,c:string,a=1)=>oval(x,y,r,r,c,0,a);
  const rotate=(angle:number,x:number,y:number,content:string)=>'<g transform="rotate('+fmt(angle)+' '+point(x,y)+')">'+content+'</g>';
  const star=(x:number,y:number,size:number,c:string)=>fill("M"+point(x,y-size)+"q0 "+fmt(size)+" "+point(size,size)+
    "q"+point(-size,0)+" "+point(-size,size)+"q0 "+fmt(-size)+" "+point(-size,-size)+"q"+point(size,0)+" "+point(size,-size)+"Z",c);
  const glint=(x:number,y:number)=>dot(x,y,7,light,.33)+dot(x,y,3.2,end)+dot(x,y,1.7,ink);
  const stars=()=>[[18,18,1.1],[24,52,.6],[77,16,.7],[92,59,1.2],[7,46,.7],[23,82,.95],[57,92,.8],[54,22,1.1],[82,80,.85],[38,9,.6]]
    .map(([x,y,r],i)=>dot(x,y,r,i%3?ink:end,.6)).join("");
  function leaf(x:number,y:number,length:number,angle:number,c:string,index:number){
    const u=length,w=u*.21;
    const origin="M"+point(x,y);
    return rotate(angle,x,y,fill(origin+"Q"+point(x-w*2,y-u*.34)+" "+point(x,y-u)+
      "Q"+point(x+w*2,y-u*.61)+" "+point(x,y)+"Z",c,.9)+
      fill(origin+"Q"+point(x+w*2,y-u*.61)+" "+point(x,y-u)+"Z",ground,.32)+
      line(origin+"l0 -"+fmt(u*.84),ink,.5,.64)+
      line(repeat(4,i=>{
        const h=y-u*(.12+i*.12);
        return "M"+point(x-w*.58,h-u*.13)+"L"+point(x,h)+"L"+point(x+w*.65,h-u*.16);
      }),index%2?ink:ground,.52,.57));
  }
  const branch=()=>line("M19 93C41 73 37 34 76 12",silk,1.55)+
    leaf(32,74,33,-52,wash,0)+leaf(33,73,39,79,bloom,1)+
    leaf(42,51,37,-35,bloom,2)+leaf(43,49,42,75,silk,3)+
    leaf(57,28,23,-9,wash,4)+leaf(61,25,33,61,bloom,5)+
    repeat(3,i=>dot(77+i*6,65-i*4,3-i*.45,accent,.92));
  const petals=(x:number,y:number,n:number,r:number)=>repeat(n,i=>rotate(360*i/n,x,y,
    oval(x,y-r*.46,r*.15,r*.44,i%2?bloom:wash,0,.82)+line("M"+point(x,y)+"v-"+fmt(.85*r),ground,.57,.71)))+dot(x,y,r*.19,light);
  const apple=()=>{
    const d="M50 32C22 12 3 42 17 70C26 92 35 94 48 89C62 86 64 99 78 80C101 49 84 15 57 29Q53 31 50 32Z";
    return oval(50,91,28,3,ink,0,.12)+line("M48 38Q52 19 39 9",ink,3,.85)+
      leaf(51,26,34,54,end,1)+fill(d,accent,.96)+line(d,ink,.72,.48)+
      fill("M45 34C31 22 9 41 22 65Q19 41 45 34Z",ground,.4)+
      line("M40 33Q49 40 60 32",ground,1.4,.76)+
      repeat(7,i=>line("M"+point(60+2.6*i,33+i*.85)+"Q"+point(85+1.9*i,54)+" "+point(54+2.25*i,85-.14*i*i),ground,.63,.33+i*.049))+
      line("M25 42L23 46M21 52v4",end,1.4,.68);
  };
  const lotus=()=>repeat(6,i=>oval(50,78,11+i*7.3,1.9+i*2.35,accent,.75,.8-.09*i))+
    [-64,-45,-26,64,45,26,0].map((a,i)=>rotate(a,50,68,
      fill("M50 68Q24 51 50 15Q76 51 50 68Z",ground)+
      fill("M50 68Q24 51 50 15Q76 51 50 68Z",accent,i===6?.1:.26)+
      line("M50 68Q24 51 50 15Q76 51 50 68ZM50 66V23",accent,1.17,.92)+
      line("M50 66Q36 51 49 27M50 66Q64 51 51 27",accent,.55,.78))).join("")+
    dot(50,68,2.1,ink);
  const orbit=()=>stars()+dot(50,53,26,light,.68)+
    fill("M25 47Q69 26 70 71Q82 56 71 37Q48 12 25 47Z",ground,.46)+
    line("M25 47Q31 23 56 27Q74 30 76 51",bloom,1.2)+
    rotate(-31,50,52,repeat(4,i=>oval(50,52,42+i*2.2,11+i*2.8,silk,i===0?1.5:.66,i===0?1:.54-i*.08)))+
    glint(80,20)+star(27,27,5.3,end);
  const sunrise=()=>repeat(28,i=>{
    const a=rad(187+i*166/27);
    return line("M"+point(50+Math.cos(a)*29,55+Math.sin(a)*29)+"L"+point(50+Math.cos(a)*(i%3?39:45),55+Math.sin(a)*(i%3?39:45)),accent,i%3?.7:1.3,.83);
  })+fill("M26 55C26 23 74 23 74 55Z",bloom)+
    repeat(10,i=>line("M"+point(5+i*2.4,58+i*3.1)+"q"+point(7.5-i*.4,-2)+" "+point(15-i*.8,0)+"t"+(point(15-i*.8,0)+" ").repeat(5).trimEnd(),i<5?end:accent,.72+i*.08,.92-i*.061));
  const hills=()=>dot(69,29,18,light)+line("M50 28Q69 -9 88 28",accent,.6,.6)+
    repeat(17,i=>{
      const start=63+i*1.45;
      return line("M"+point(4,start)+"C"+point(25,53+i*2.4)+" "+point(30,5+i*4.8)+" "+point(50,37+i*2.9)+
        "S"+point(76,47+i*2.2)+" "+point(96,58+i*1.84),i%4===0?end:accent,i%4===0?1.4:.72,.97-i*.034);
    });
  const wave=()=>repeat(21,i=>line("M4 "+fmt(50+i*1.45)+"C"+point(34,62+i*2.1)+" "+point(46,-16+i*3.5)+" 96 "+fmt(51+i*.86),i%4===0?ink:silk,i%4===0?1.22:.72,.97-.025*i));
  const rings=()=>repeat(18,i=>oval(50,50,8+i*2.31,8+i*2.31,i%4===0?end:accent,i%4===0?1.06:.56,1-i*.023))+
    dot(50,50,16,bloom)+dot(50,50,3,ground)+line("M55 32L63 8M42 67L30 89",ink,2,.43);
  const asterisk=()=>repeat(18,i=>rotate(i*20,50,50,fill("M48 44L44 7L47 2L52 9L52 44Z",i%3===0?end:silk,.9)))+star(50,50,13,ink);
  // Draw at both the stamp and plate sizes. Silhouettes do the work at
  // small scales, then the secondary linework appears on a larger panel.
  const satellite=()=>{
    const panel=(x:number)=>fill("M"+x+" 36h31v22h-31Z",silk,.94)+
      line("M"+x+" 47h31"+repeat(6,i=>"M"+point(x+4.45*(1+i),36)+"v22"),ground,.74,.88)+
      line("M"+x+" 36h31v22h-31Z",ink,.74,.88);
    return stars()+line("M2 84Q6 14 95 19",silk,.9,.57)+
      line("M5 88Q45 80 91 92",end,1.15,.6)+line("M8 91Q45 84 90 95",accent,.58,.42)+
      rotate(-27,50,48,line("M11 47H89",ink,2)+panel(6)+panel(63)+
        fill("M43 31h14v34l-7 4-7-4Z",bloom)+line("M44 36h12M44 58h12",ground,2)+
        line("M50 31V17M38 44v9m24-9v9",ink,1.65)+
        fill("M39 18Q50 40 61 18Q50 25 39 18Z",ink)+dot(50,16,1.9,end))+
      star(19,26,5,end)+glint(84,68);
  };
  const fir=()=>stars()+line("M50 20V92",ink,2.2,.85)+
    [2,1,0].map((i)=>{
      const y=15+i*16,d=19+i*8;
      return fill("M50 "+y+"q-"+fmt(d*.4)+" 19 -"+d+" 31Q50 "+(y+44)+" "+(50+d)+" "+(y+31)+"Q57 "+(y+19)+" 50 "+y+"Z",i===0?silk:bloom)+
        line("M"+point(51-d,y+31)+"Q50 "+(y+44)+" "+point(49+d,y+31),ground,1.3,.94)+
        repeat(5,j=>line("M50 "+(y+9+4*j)+"l"+point((j%2?1:-1)*(6+3*j),7),ground,.7,.66));
    }).join("")+star(50,13,10,end)+
    [[38,38],[58,49],[34,61],[63,71],[47,79]].map(([x,y])=>dot(x,y,2.45,end)+dot(x-.45,y-.6,.9,ink)).join("")+
    line("M20 93Q48 88 80 93",accent,1.2,.55);
  const grain=()=>repeat(3,j=>rotate(24*(j-1),50,93,
    line("M50 93V"+(24+11*Math.abs(j-1)),ink,1.4)+
    repeat(5,i=>{
      const y=25+i*10+10*Math.abs(j-1);
      return [-1,1].map(side=>rotate(side*32,50,y+4,
        fill("M50 "+(y+4)+"q-7 -7 0 -15q7 8 0 15Z",i%2?silk:bloom,.97)+
        line("M50 "+(y+3)+"v-18",accent,.63,.87))).join("");
    })))+line("M41 85Q50 81 59 85M42 88Q50 84 58 88",end,2.6);
  const moon=()=>stars()+dot(46,51,39,light,.19)+
    fill("M64 12C35 35 54 73 89 63C77 97 24 99 13 60C4 26 33 6 64 12Z",silk)+
    line("M64 12C35 35 54 73 89 63",ink,1.3,.8)+
    repeat(8,i=>line("M"+point(49-i*3,21+i*4)+"Q"+point(26-i*2,70+i*1.6)+" "+point(76-i*3,71+i*2),ground,.79,.32))+
    star(75,34,13,end)+star(61,50,4.5,ink);
  const book=()=>fill("M7 26Q28 18 50 31Q73 18 93 26L98 82Q74 75 50 88Q29 75 2 82Z",bloom)+
    [-1,1].map(s=>'<g transform="translate(50 0) scale('+s+' 1)">'+
      fill("M0 28Q17 12 39 18L43 75Q18 68 0 84Z",ground)+
      line("M0 28Q17 12 39 18L43 75Q18 68 0 84ZM0 84Q18 72 43 78",accent,1.45)+
      repeat(9,i=>line("M5 "+(31+i*5.1)+"q14 -10 30 -8",i%3===0?end:ink,.85,i%3===0?.85:.51))+
      "</g>").join("")+fill("M60 21L60 55L65 48L70 51L70 18Z",accent)+
      line("M60 21V55L65 48L70 51V18",end,.8);
  const sound=()=>repeat(7,i=>oval(50,49,8+i*6.5,8+i*6.5,i%2?accent:end,.68,.45-i*.04))+
    rotate(-9,50,49,fill("M14 47Q50 62 86 47V72Q51 94 14 72Z",bloom)+
      repeat(6,i=>line("M"+point(15+i*11.6,49+Math.sin(Math.PI*i/6)*7)+"l5 23 6 -23",ground,1.6,.78))+
      oval(50,47,36,11,silk)+oval(50,47,34,9,ground,0,.88)+
      line("M17 74Q52 91 83 74M15 52Q51 71 85 52",ink,1.3,.87))+
    line("M20 12L58 46M85 13L41 47",ink,2.6)+dot(58,46,2.3,end)+dot(41,47,2.3,end);
  const kite=()=>line("M12 92C92 86 3 60 59 57",ink,1.5,.78)+
    rotate(21,56,35,fill("M56 4L88 31L56 73L24 31Z",bloom)+
      fill("M56 4V31H24ZM56 31H88L56 73Z",silk)+line("M56 4V73M24 31H88",ground,1.2,.9))+
    fill("M23 84l12 9 -1 -11 -10 12ZM35 65l16 6 -4 -12 -9 16Z",accent)+
    line("M5 26H23M12 32H19M68 79H92M75 85H88",end,1,.72);
  return {paints, motifs:{satellite,fir,grain,moon,book,sound,kite,branch,apple,lotus,orbit,sunrise,hills,wave,rings,asterisk,
    flora:()=>line("M47 91Q39 53 54 33",accent,1.35)+leaf(45,84,37,-55,silk,1)+leaf(45,74,43,67,wash,0)+petals(54,34,17,35),
    snowfall:()=>stars()+star(54,47,37,silk)+star(25,72,13,end)+star(77,68,9,accent)+star(33,21,9,end)+dot(54,47,4,ink)}};
}
export type Motif=keyof ReturnType<typeof plate>["motifs"];
export const motifs:readonly Motif[]=["branch","apple","lotus","orbit","sunrise","hills","wave","rings","asterisk","flora","snowfall","satellite","fir","grain","moon","book","sound","kite"];

export function engraving(kind:Motif,palette:Paint,width:number,box:Bounds,height=170):string {
  const {paints,motifs:art}=plate(palette);
  if(!Object.hasOwn(art,kind))throw Error("Unknown illustration.");
  const size=Math.min(box.w,box.h);
  if(![width,height,box.x,box.y,box.w,box.h].every(Number.isFinite)||size<14||box.x<0||box.y<0||box.x+box.w>width||box.y+box.h>height)
    throw Error("Invalid illustration area.");
  const x=box.x+(box.w-size)/2,y=box.y+(box.h-size)/2;
  const svg='<svg viewBox="0 0 '+width+' '+height+'">'+paints+'<g transform="translate('+point(x,y)+') scale('+fmt(size/100)+')" stroke-linejoin="round" stroke-linecap="round">'+art[kind]()+'</g></svg>';
  const issues=checkArt(svg,width,height);
  if(issues.length)throw Error(issues.join(", "));
  return svg;
}
