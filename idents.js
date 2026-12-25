// Every channel gets its own station card, drawn from its name and genre.
// The pattern belongs to the genre, the colours and lettering to the channel.
const INK='#0c1840';
const PAL=[ // ground, shape, second shape, lettering
 ['#e23b3b','#c42a35','#ff7a5c','#fff'],['#2454e6','#1a3fc0','#6fa0ff','#fff'],['#ffc23d','#f7a51c','#fff0bd',INK],['#0e8f62','#0a744f','#6fd6a4','#fff'],
 ['#d42f7a','#b01f62','#ff8fb9','#fff'],['#0d8a99','#0a6f80','#7fdfe0','#fff'],['#f26a2e','#d8511a','#ffb98a','#fff'],['#8fd0ff','#69b8f5','#e3f4ff',INK],
 ['#27336b','#1c2653','#ff8f7a','#fff'],['#f2ecdf','#ddd3bf','#e23b3b',INK],['#c9e265','#a9c93f','#f3fbd0',INK],['#ffb3c4','#ff8fa8','#fff0f3',INK],
 ['#7a3fc2','#622fa3','#c9a4ff','#fff'],['#7c2d24','#64211a','#ffa98a','#fff']];
const PICK={News:[0,1,8,9,5,7],Business:[3,8,9,5],Music:[4,12,6,2,11],Faith:[2,7,5,13,9],Entertainment:[6,4,12,2,1],Learning:[5,10,1,2,7],Parliament:[13,8,3,9],'Film and series':[13,0,8,12,2],Kids:[2,11,10,7,6],Sport:[3,1,0,10],Culture:[6,13,5,11,9],Lifestyle:[11,10,3,2],Shopping:[4,2,0,11],General:[1,5,9,6,3,7,11,2]};
const seed=s=>{let h=2166136261;for(let i=0;i<s.length;i++)h=Math.imul(h^s.charCodeAt(i),16777619);return h>>>0};
const rng=s=>()=>{s=Math.imul(s^s>>>15,2246822519);s=Math.imul(s^s>>>13,3266489917);s^=s>>>16;return(s>>>0)/4294967296};
const many=(n,f)=>Array.from({length:n},(_,i)=>f(i)).join('');
const MOTIF={
 News:(r,a,b)=>{const q=r()*4|0,x=136+r()*14,y=14+r()*12;
  if(q==0)return`<circle cx="${x}" cy="${y}" r="62" fill="${a}"/><circle cx="${x}" cy="${y}" r="17" fill="${b}"/>`;
  if(q==1)return[74,52,30].map((R,i)=>`<circle cx="160" cy="0" r="${R}" fill="none" stroke="${i==2?b:a}" stroke-width="11"/>`).join('');
  if(q==2)return`<path d="M160 0H86L160 74z" fill="${a}"/><path d="M160 0H124L160 36z" fill="${b}"/>`;
  return many(5,i=>`<rect x="${[104,84,118,96,128][i]}" y="${i*13-3}" width="80" height="7.5" fill="${i==1?b:a}"/>`)},
 Business:(r,a,b)=>many(7,i=>{const h=12+i*9+r()*16;return`<rect x="${62+i*15}" y="${90-h}" width="13" height="${h}" fill="${i==5?b:a}"/>`}),
 Music:(r,a,b)=>{const p=r()*6,n=10;return many(n,i=>{const h=12+30*Math.abs(Math.sin(p+i*.62))+r()*10;return`<rect x="${70+i*9}" y="-4" width="5.8" height="${h*1.35+8}" rx="2.9" fill="${i==8||i==6?b:a}"/>`})},
 Faith:(r,a,b)=>{const x=112+r()*24;return many(9,i=>{const t=-1.5+i*.375;return i%2?'':`<path d="M${x} 90L${x+150*Math.sin(t-.17)} ${90-150*Math.cos(t-.17)}L${x+150*Math.sin(t+.17)} ${90-150*Math.cos(t+.17)}Z" fill="${a}"/>`})+`<circle cx="${x}" cy="90" r="${13+r()*5}" fill="${b}"/>`},
 Entertainment:(r,a,b)=>{const x=130+r()*12,y=22+r()*12,n=9+(r()*4|0);return`<path d="M${many(n*2,i=>{const t=i*Math.PI/n,q=i%2?27:58;return`${i?'L':''}${(x+q*Math.cos(t)).toFixed(1)} ${(y+q*Math.sin(t)).toFixed(1)}`})}Z" fill="${a}"/><circle cx="${x}" cy="${y}" r="13" fill="${b}"/>`},
 Learning:(r,a,b)=>many(12,i=>{const x=88+(i%4)*24-12,y=(i/4|0)*30,q=r()*4|0,s=24,f=i<4&&i>1&&r()<.6?b:a;const[p,o]=[[0,0],[s,0],[s,30],[0,30]][q];return r()<.2?'':`<path d="M${x+p} ${y+o}L${x+(p?0:s)} ${y+o}A${s} 30 0 0 ${q%2} ${x+p} ${y+(o?0:30)}Z" fill="${f}"/>`}),
 Parliament:(r,a,b)=>{const x=118;return many(5,k=>many(7+k*3,i=>{const n=6+k*3,t=Math.PI*(i/n),q=22+k*12;return`<circle cx="${(x-q*Math.cos(t)).toFixed(1)}" cy="${(84-q*Math.sin(t)).toFixed(1)}" r="3.9" fill="${(i+k*2)%7==3?b:a}"/>`}))},
 'Film and series':(r,a,b)=>{const y=24+r()*30;return`<path d="M52 ${y}L170 ${y-52}V${y+62}Z" fill="${a}"/><circle cx="145" cy="15" r="10" fill="${b}"/>`},
 Kids:(r,a,b)=>many(6,i=>i<4?`<circle cx="${92+r()*66}" cy="${8+r()*66}" r="${12+r()*17}" fill="${a}"/>`:`<circle cx="${126+r()*30}" cy="${6+r()*26}" r="${7+r()*8}" fill="${b}"/>`),
 Sport:(r,a,b)=>{const k=r()*8;return many(6,i=>`<path d="M${64+i*22+k} -4h${6+(i*5)%11}l-44 98h-${6+(i*5)%11}z" fill="${i==4?b:a}"/>`)},
 Culture:(r,a,b)=>many(24,i=>{const w=26,x=70+(i%4)*w+((i/4|0)%2)*w/2,y=(i/4|0)*15+15;return`<path d="M${x-w/2} ${y}a13 13 0 0 1 ${w} 0z" fill="${(i*7+(r()*2|0))%9==2?b:a}"/>`}),
 Lifestyle:(r,a,b)=>{const x=130+r()*10,y=30,n=7+(r()*3|0);return many(n,i=>`<ellipse cx="${x}" cy="${y-28}" rx="11" ry="25" transform="rotate(${360*i/n+r()*6} ${x} ${y})" fill="${a}"/>`)+`<circle cx="${x}" cy="${y}" r="10" fill="${b}"/>`},
 Shopping:(r,a,b)=>many(8,i=>`<path d="M${40+i*16} 0h16v26a8 8 0 0 1-16 0z" fill="${i%2?a:b}"/>`),
 General:(r,a,b)=>{let hit=0,x=70+r()*10;return many(7,i=>{const w=7+r()*15,o=`<rect x="${x.toFixed(1)}" y="0" width="${w.toFixed(1)}" height="90" fill="${x>132&&!hit?(hit=1,b):a}"/>`;x+=w+3+r()*7;return x>200?'':o})}
};
// Break the name into up to three lines that set as large as possible
function lines(name){const w=name.replace(/[-–]/g,'-\u200b').split(/\s+/);if(w.length==1)return w;let best=null;
 const cut=(i,l)=>{if(i==w.length){const m=Math.max(...l.map(s=>s.length)),sc=Math.min(78/m,37/l.length);if(!best||sc>best.s)best={s:sc,l:[...l]};return}
  cut(i+1,[...l.slice(0,-1),l.at(-1)+' '+w[i]]);if(l.length<3)cut(i+1,[...l,w[i]])};if(w.length>7)return[w.slice(0,3).join(' '),w.slice(3,5).join(' '),w.slice(5).join(' ')];cut(1,[w[0]]);return best.l}
const cardCache=new Map;
const palOf=c=>{const g=c.g[0] in PICK?c.g[0]:'General';return PAL[PICK[g][Math.abs(c.pi??seed(c.id))%PICK[g].length]]};
function ident(c,esc){
 let o=cardCache.get(c.id);if(o)return o;
 const h=seed(c.id),r=rng(h||1),g=c.g[0] in MOTIF?c.g[0]:'General',p=palOf(c),l=lines(c.n),m=Math.max(...l.map(s=>s.length));
 const wd=m>11?70:m>7?[78,92][h>>>4&1]:[88,104,122][(h>>>4)%3],wt=[700,800,900][(h>>>7)%3],up=(h>>>10)%3==0&&m<13,it=(g=='Sport'||(h>>>12)%7==0);
 const long=l.find(x=>x.length==m),caps=(long.match(/[A-Z0-9]/g)||[]).length/m;
 const size=Math.min(m<4?27:22,84/(m*(1+.2*(up?1:caps))*(.27+.37*wd/100)*(.5+wt/1600)),37/l.length);
 o=`<span class="id" style="background:${p[0]};color:${p[3]}"><svg viewBox="0 0 160 90" preserveAspectRatio="xMaxYMid slice" aria-hidden="true">${MOTIF[g](r,p[1],p[2])}</svg><b style="font:${it?'italic ':''}${wt} ${size.toFixed(1)}cqw/.94 var(--type);font-stretch:${wd}%${up?';text-transform:uppercase':''}">${l.map(esc).join('<br>')}</b></span>`;
 cardCache.set(c.id,o);return o}
