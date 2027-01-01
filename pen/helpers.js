const S="-apple-system,'Inter V',sans-serif",R="'New York','Serif V',Georgia,serif";
let id=0;const f=v=>+v.toFixed(2),mix=(a,b,t)=>a+(b-a)*t,cl=(v,a=0,b=1)=>Math.min(b,Math.max(a,v));
const hex=h=>h.length===4?[1,2,3].map(i=>parseInt(h[i],16)*17):[1,3,5].map(i=>parseInt(h.slice(i,i+2),16));
const ramp=(cs,t)=>{const p=cl(t)*(cs.length-1),i=Math.min(cs.length-2,Math.floor(p)),a=hex(cs[i]),b=hex(cs[i+1]);return`rgb(${a.map((v,j)=>Math.round(mix(v,b[j],p-i)))})`};
const T=(x,y,s,size,fill,o={})=>`<text x="${x}" y="${y}" font-family="${o.serif?R:S}" font-size="${size}" font-weight="${o.w??400}" fill="${fill}" text-anchor="${o.a??"start"}" letter-spacing="${o.t??0}em">${s}</text>`;
const H=(x,y,n,u,size,ink,mut,us=size*.42)=>`<text x="${x}" y="${y}" font-family="${S}"><tspan font-size="${size}" font-weight="600" letter-spacing="-.03em" fill="${ink}">${n}</tspan><tspan dx="${size*.14}" font-size="${us}" font-weight="450" fill="${mut}">${u}</tspan></text>`;
const G=(stops,o={})=>{const k=`p${id++}`,r=o.r;return[`url(#${k})`,r?`<radialGradient id="${k}" gradientUnits="userSpaceOnUse" cx="${o.cx}" cy="${o.cy}" r="${r}">${st(stops)}</radialGradient>`:`<linearGradient id="${k}" gradientUnits="userSpaceOnUse" x1="${o.x1??0}" y1="${o.y1??0}" x2="${o.x2??0}" y2="${o.y2??HH}">${st(stops)}</linearGradient>`]};
const st=s=>s.map(([a,c,o=1])=>`<stop offset="${a}" stop-color="${c}" stop-opacity="${o}"/>`).join("");
const tile=(w,top,bot,s,edge="#fff")=>{const[g,d]=G([[0,top],[1,bot]]);return`<svg class="${w>200?"m":""}" width="${w}" height="${HH}" viewBox="0 0 ${w} ${HH}">${d}<rect width="${w}" height="${HH}" fill="${g}"/>${s}<rect x=".5" y=".5" width="${w-1}" height="${HH-1}" rx="23.5" fill="none" stroke="${edge}" stroke-opacity=".07"/></svg>`};
const glow=(x,y,r,c,o)=>{const[g,d]=G([[0,c,o],[.45,c,o*.4],[1,c,0]],{cx:x,cy:y,r});return`${d}<circle cx="${x}" cy="${y}" r="${r}" fill="${g}"/>`};

