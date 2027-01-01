{
const isYT=s=>s?.[0].startsWith('yt:'),$=i=>document.getElementById(i),esc=s=>String(s??'').replace(/[&<>"']/g,c=>'&#'+c.charCodeAt()+';'),ic=n=>`<svg><use href="#i-${n}"/></svg>`,B=document.body;
const HLS='https://cdn.jsdelivr.net/npm/hls.js@1.5.17/dist/hls.min.js';
// The globe's stops: channel, the city it broadcasts from, latitude, longitude
const TOUR=[['ArirangTV.kr~eng-kor','Seoul',37.6,127],['NHKWorldJapan.jp','Tokyo',35.7,139.7],['ABCNews.au','Sydney',-33.9,151.2],['MCOTHD.th','Bangkok',13.8,100.5],['TVRI.id~ind','Jakarta',-6.2,106.8],['AsianetSuvarnaNews.in','Bengaluru',13,77.6],['NDTV24x7.in','New Delhi',28.6,77.2],['DunyaNews.pk','Lahore',31.5,74.3],['SkyNewsArabia.ae','Abu Dhabi',24.5,54.4],['AlJazeera.qa~eng','Doha',25.3,51.5],['KamemeTV.ke','Nairobi',-1.3,36.8],['TRTWorld.tr','Istanbul',41,29],['YleTV1.fi','Helsinki',60.2,24.9],['DW.de~eng','Berlin',52.5,13.4],['RaiNews24.it','Rome',41.9,12.5],['France24.fr~eng','Paris',48.9,2.3],['24Horas.es','Madrid',40.4,-3.7],['TVCultura.br','São Paulo',-23.5,-46.6],['BloombergTV.us','New York',40.7,-74],['CityNewsToronto.ca','Toronto',43.7,-79.4],['Capital21.mx','Mexico City',19.4,-99.1]];
const START=['France24.fr~eng','AlJazeera.qa~eng','NHKWorldJapan.jp','DW.de~eng','AsianetSuvarnaNews.in','NDTV24x7.in','RedBullTV.at','ArirangTV.kr~eng-kor','RadioItaliaTV.it','ABCNews.au','TRTWorld.tr','YleTV1.fi'];
const GENRES=['News','Entertainment','Film and series','Music','Sport','Kids','Learning','Culture','Lifestyle','Business','Parliament','Faith','Shopping','General'];
// Finer topics within the genres, each under one genre (tools/topics.py names them)
const TOPICS={Food:'Lifestyle',Travel:'Lifestyle','Home and garden':'Lifestyle','Health and fitness':'Lifestyle',Fashion:'Lifestyle',Relax:'Lifestyle',Comedy:'Entertainment',Gaming:'Entertainment',Films:'Film and series',Series:'Film and series',Classics:'Film and series',Documentary:'Learning','Science and tech':'Learning',Nature:'Learning',History:'Learning',Weather:'News',Football:'Sport',Cricket:'Sport',Motoring:'Sport',Outdoors:'Sport',Cartoons:'Kids',Family:'Kids'};
const TIMES=[['morning','Breakfast',5,11,'#ffc3a0','#e88d7a','#fff2dc','#3a1020','#3a1020','56px'],['midday','Daytime',11,17,'#8fd0ff','#2f7fd0','#fffbe2','#0c1840','#fff','32px'],['evening','Evening',17,22,'#f0708a','#6a2a6e','#ffd0a8','#fff','#fff','60px'],['late','Late night',22,29,'#16245c','#0a1236','#e9edff','#fff','#c9d4ff','32px']];
let head={langs:{},countries:{}},world={zones:{},native:{},land:[]},all=[],by=new Map,list=[],cur=null,hls=null,blocked=false,wait=0,turn=0,sleep=0,sleepT=0,shown=60,f={},view='home',globe=null,stop=0,paused=false,tourT=0,shelfList='start',homeland='';
// The old key is the app's first name, kept so earlier presets still load
const load=(k,d)=>{try{return JSON.parse(localStorage.getItem(k))||d}catch{return d}},store=(k,v)=>{try{localStorage.setItem(k,JSON.stringify(v))}catch{}};
const my={saved:[],recent:[],own:[],pics:true,...load('channelhop:v1',load('duskline:v1',{}))},keep=()=>store('channelhop:v1',my);
const still=matchMedia('(prefers-reduced-motion:reduce)').matches;

// ---- names, clocks, order ----
const clock={};
function tick(){const n=new Date;for(const z of new Set(all.map(c=>c.z)))try{clock[z]=new Intl.DateTimeFormat('en-GB',{timeZone:z,hour:'2-digit',minute:'2-digit',hourCycle:'h23'}).format(n)}catch{clock[z]=''}}
const hr=c=>+(clock[c.z]||'12').slice(0,2),land=c=>c.own?'Your playlist':head.countries[c.c]?.[0]||c.c||'',tongue=l=>head.langs[l]||l,langs=c=>c.l.map(tongue);
// What this device has learned: a full scan, YouTube channels that won't play here, and recent failures
let scan=load('channelhop:scan',null);if(scan&&Date.now()-scan.at>Scan.DAYS*864e5)scan=null;
let gone=new Set(scan?.no);const off1=new Set(load('channelhop:blocked',[])),miss=load('channelhop:miss',{});
const good=(c,s)=>isYT(s)?!off1.has(c.id):s[3]===1||s[3]===undefined&&!s[2]||c.c==homeland&&(s[3]===3||s[3]===undefined);
const kid=c=>c.g.includes('Kids'),kidsOn=()=>!!my.kids?.on;
const alive=c=>{if(kidsOn()&&!kid(c))return false;if(!c.s.length||c.own)return true;if(Date.now()-(miss[c.id]||0)<864e5)return false;
 if(scan?.ok[c.id])return true;if(gone.has(c.id))return c.s.some(s=>isYT(s)&&good(c,s));return c.s.some(s=>good(c,s))};
// On air, but only for viewers in its own country
const locked=c=>!alive(c)&&c.c!=homeland&&c.s.some(s=>s[2]||s[3]===3),local=c=>c.s.length>0&&c.s.every(s=>s[2]);
const sub=c=>local(c)&&c.c!=homeland&&!scan?.ok[c.id]?`${land(c)} only`:[land(c),langs(c)[0]].filter(Boolean).join(', ');
const count=(fn,a=all)=>{const m={};a.filter(alive).forEach(c=>fn(c).forEach(x=>m[x]=(m[x]||0)+1));return m};
const slug=s=>s.toLowerCase().replace(/[^a-z0-9]+/g,'-'),many1=(n,w='channel')=>`${n} ${w}${n==1?'':'s'}`;
const spread=a=>{const m={};[...a].filter(alive).sort((x,y)=>local(x)-local(y)).forEach(c=>(m[c.c]??=[]).push(c));const o=[],v=Object.values(m).sort((x,y)=>local(x[0])-local(y[0]));for(let i=0;o.length<a.length&&i<400;i++)v.forEach(x=>x[i]&&o.push(x[i]));return o};
const starters=()=>START.map(i=>by.get(i)).filter(c=>c&&alive(c)),dials=()=>my.saved.map(i=>by.get(i)).filter(Boolean);


// ---- cards ----
const pics=new Map(Object.entries(load('channelhop:pics',load('duskline:pics',{}))));
const pic=(c,x='')=>{const p=pics.get(c.id);return`<span class="pic" data-p="${esc(c.id)}" ${x}>${ident(c,esc)}${p?`<img src="${esc(p[0])}" alt=""><em>${esc(c.n)}</em>`:''}</span>`};
const card=c=>`<button class="card" data-id="${esc(c.id)}" aria-label="${esc(c.n)}, ${esc(sub(c))}">${pic(c)}<small>${esc(sub(c))}</small></button>`;
// ---- now and next, where a schedule is published ----
let G={},gAt=0;
const onNow=c=>{const g=G[c.id];if(!g)return null;const t=Date.now()/6e4-gAt,i=g.findIndex(p=>p[0]<=t&&t<p[0]+p[1]);if(i<0)return null;const n=g[i+1];return[g[i],n&&n[0]-(g[i][0]+g[i][1])<6?n:null]};
const hm=m=>new Date((gAt+m)*6e4).toLocaleTimeString([],{hour:'numeric',minute:'2-digit'});
function listing(c){const p=$('pg'),x=c&&onNow(c);p.hidden=!x;if(!x)return;p.innerHTML=`<b>Now</b> ${esc(x[0][2])}, until ${hm(x[0][0]+x[0][1])}`+(x[1]?`<br><b>Next</b> ${esc(x[1][2])}`:'')}
const line=c=>{const x=onNow(c);return`<button class="line${c==cur?' on':''}" data-id="${esc(c.id)}"><span class="no">${num(c)}</span>${pic(c)}<span class="t"><b>${esc(c.n)}</b><span>${x?`<i>${esc(x[0][2])}</i> · `:''}${esc(sub(c))}</span></span><time>${esc(c.own?'':clock[c.z]||'')}</time></button>`};
const num=c=>{const i=my.saved.indexOf(c.id);return i>=0?i+1:c.no||''};
const rail=(t,cs,{kind='',href='',row=card,key=''}={})=>cs.length?`<section class="rail"><div><h2>${esc(t)}</h2>${href?`<a href="#${href}">See all</a>`:''}</div><div class="slide ${kind}" data-list="${key}">${cs.map(row).join('')}</div></section>`:'';

// ---- live pictures: one real frame from each visible channel ----
const thrifty=()=>{const n=navigator.connection;return n&&(n.saveData||n.type=='cellular')};
const wantPics=()=>my.pics&&!blocked&&!cur&&!thrifty()&&fetched<24;
let fetched=0,busy=0;const tried=new Set,queue=[];
const eyes=new IntersectionObserver(es=>{for(const e of es)if(e.isIntersecting){const i=e.target.dataset.p,p=pics.get(i);eyes.unobserve(e.target);if(!tried.has(i)&&!(p&&Date.now()-p[1]<9e5)){queue.push(i);pump()}}},{rootMargin:'60px'});
const watch=el=>{if(my.pics&&!blocked)el.querySelectorAll('.card [data-p],.hc [data-p]').forEach(e=>eyes.observe(e))};
function pump(){while(busy<2&&queue.length&&wantPics()){const c=by.get(queue.shift());if(!c||tried.has(c.id)||local(c))continue;tried.add(c.id);busy++;fetched++;frame(c).then(u=>u&&hang(c,u)).catch(()=>{}).finally(()=>{busy--;pump()})}}
function grab(v){if(!v.videoWidth)return'';const k=document.createElement('canvas');k.width=384;k.height=216;const x=k.getContext('2d',{willReadFrequently:true}),s=Math.max(384/v.videoWidth,216/v.videoHeight),w=v.videoWidth*s,h=v.videoHeight*s;try{x.drawImage(v,(384-w)/2,(216-h)/2,w,h);const d=x.getImageData(0,0,384,216).data;let t=0;for(let i=0;i<d.length;i+=1604)t+=d[i]+d[i+1]+d[i+2];if(t/(d.length/1604)<36)return'';return k.toDataURL('image/jpeg',.72)}catch{return''}}
async function frame(c){await lib();if(blocked||!window.Hls?.isSupported())return'';
 return new Promise(ok=>{const v=document.createElement('video');v.muted=true;v.playsInline=true;const h=new Hls({startLevel:0,maxBufferLength:2,maxMaxBufferLength:3,manifestLoadingMaxRetry:0,levelLoadingMaxRetry:0,fragLoadingMaxRetry:0,capLevelToPlayerSize:false});
  const end=u=>{clearTimeout(t);h.destroy();ok(u||'')},t=setTimeout(end,9000);h.on(Hls.Events.ERROR,(_,d)=>d.fatal&&end());h.on(Hls.Events.MANIFEST_PARSED,()=>{h.autoLevelCapping=0});v.onloadeddata=()=>setTimeout(()=>end(grab(v)),120);const s=c.s.filter(s=>!s[2]&&s[3]!==0&&!isYT(s)).sort((a,b)=>(b[3]===1)-(a[3]===1)||(a[1]||9e3)-(b[1]||9e3))[0];if(!s)return end();h.loadSource(s[0]);h.attachMedia(v)})}
function hang(c,u){pics.set(c.id,[u,Date.now()]);const a=[...pics].sort((x,y)=>y[1][1]-x[1][1]).slice(0,40);store('channelhop:pics',Object.fromEntries(a));
 document.querySelectorAll('[data-p]').forEach(e=>{if(e.dataset.p!=c.id)return;let i=e.querySelector('img');if(!i){i=new Image;i.alt='';const m=document.createElement('em');m.textContent=c.n;e.append(i,m)}i.src=u})}

// ---- home ----
const hours=h=>{const m=Math.round(h*60);return m<60?`${m} min`:`${Math.floor(m/60)} h${m%60?` ${m%60} min`:''}`};
function skyline(t){const d=Globe.dusk(t[2],t[3]);if(!d)return'';if(d.to<.4||d.since<.5)return'The sun is setting now';return d.night?`Dark since ${hours(d.since)} ago`.replace('Dark since','The sun set'):`Sunset in ${hours(d.to)}`}
let tour=[];
function hero(i,ms){
 stop=(i+tour.length)%tour.length;const t=tour[stop],c=by.get(t[0]);
 $('city').textContent=t[1];$('when').textContent=skyline(t);
 $('hc').innerHTML=`<button class="card" data-id="${esc(c.id)}" aria-label="Watch ${esc(c.n)}">${pic(c)}</button><div><h2>${esc(c.n)}</h2><p>${esc(c.g[0])}, ${esc(langs(c)[0])}</p><button class="btn hot" data-id="${esc(c.id)}">${ic('play')}Watch</button></div>`;
 $('hh').innerHTML=ic(paused?'play':'pause');$('hh').setAttribute('aria-label',paused?'Resume tour':'Pause tour');
 globe?.fly(...aim(t),still?0:ms??1500);watch($('hc'));ride()}
function ride(){clearTimeout(tourT);if(!paused&&!still)tourT=setTimeout(()=>{if(view=='home'&&!document.hidden&&scrollY<300)hero(stop+1);else ride()},9000)}
const wide=()=>innerWidth>=900,aim=t=>wide()?[t[2]-6,t[3]-12]:[t[2]-16,t[3]+4];
function fit(){const w=$('earth').clientWidth,h=$('earth').clientHeight;if(!w||!globe)return;wide()?globe.size(w*.69,h*.53,Math.min(h*.60,w*.36)):globe.size(w*.5,Math.min(h*.40,60+w*.58),w*.575)}
function wire(){const t=tour[stop];if(!t)return;const p=globe.at(t[2],t[3]),on=!!p;for(const i of['wire','pin','ring'])$(i).style.display=on?'':'none';if(!on)return;const a=$('hero').getBoundingClientRect(),b=$('city').getBoundingClientRect(),x=wide()?Math.min(b.right+14,p[0]-30):b.left-a.left+4,y=wide()?b.top-a.top+b.height*.55:b.top-a.top-10;
 $('wire').setAttribute('d',wide()?`M${p[0]} ${p[1]}L${x+(p[0]-x)*.35} ${y}L${x} ${y}`:`M${p[0]} ${p[1]}L${x+Math.abs(p[0]-x)*.42} ${y}L${x} ${y}`);for(const i of['pin','ring']){$(i).setAttribute('cx',p[0]);$(i).setAttribute('cy',p[1])}}
function home(){
 const g=x=>spread(all.filter(c=>c.g.includes(x))),n=count(c=>c.g),L=Object.entries(count(c=>c.l)).filter(([l])=>world.native[l]).sort((a,b)=>b[1]-a[1]);
 const mine=dials(),near=homeland?all.filter(c=>c.c==homeland&&alive(c)).sort((a,b)=>local(a)-local(b)||(b.g[0]=='News')-(a.g[0]=='News')):[];
 const t=TIMES.map(([k,name,a,b,...s])=>{const cs=all.filter(c=>alive(c)&&inTime(c,k)),m=count(c=>[c.c],cs),N=Object.keys(m).length;return`<a href="#time-${k}" style="--s:${s[0]};--e:${s[1]};--o:${s[2]};--k:${s[3]};--ek:${s[4]};--y:${s[5]}"><i></i><b>${name}</b><span>${N?N+(N==1?' country':' countries'):'Nowhere right now'}</span></a>`}).join('');
 $('rails').innerHTML=(mine.length?rail('My dial',mine,{href:'mine',key:'dial'}):'')+rail('Start here',starters(),{kind:'xl',key:'start'})
 +rail(`From ${head.countries[homeland]?.[0]}`,near.slice(0,16),{href:'country-'+homeland.toLowerCase(),key:'home'})
 +`<section class="rail"><div><h2>Where it’s now…</h2></div><div class="day">${t}</div></section>`
 +rail('News',g('News').slice(0,18),{kind:'rows',href:'genre-news',row:line,key:'News'})+rail('Music',g('Music').slice(0,14),{href:'genre-music',key:'Music'})
 +rail('Film and series',g('Film and series').slice(0,14),{href:'genre-film-and-series',key:'Film and series'})
 +`<section class="rail"><div><h2>In your language</h2><a href="#browse">All languages</a></div><div class="tongues">${L.slice(0,12).map(tone).join('')}</div></section>`
 +rail('Food and travel',spread(all.filter(c=>c.t?.some(x=>x=='Food'||x=='Travel'))).slice(0,14),{href:'topic-food',key:'Food'})+rail('Documentaries',spread(all.filter(c=>c.t?.includes('Documentary'))).slice(0,14),{href:'topic-documentary',key:'Documentary'})
 +rail('Kids',g('Kids').slice(0,14),{href:'genre-kids',key:'Kids'})+rail('Learning',g('Learning').slice(0,14),{href:'genre-learning',key:'Learning'})+rail('Sport',g('Sport').slice(0,14),{href:'genre-sport',key:'Sport'});
 watch($('rails'))}
const tone=([l,n])=>`<a href="#lang-${l}"><b lang="${esc(world.native[l]?.[1]||'')}">${esc(world.native[l]?.[0]||tongue(l))}</b><small>${n}</small></a>`;
const inTime=(c,k)=>{const t=TIMES.find(x=>x[0]==k),h=hr(c);return(h>=t[2]&&h<t[3])||(h+24>=t[2]&&h+24<t[3])};

// ---- guide ----
const LISTS=()=>[...(my.saved.length?[['dial','My dial']]:[]),['start','Start here'],...(homeland?[['home',head.countries[homeland][0]]]:[]),...(list.length&&!list.key?[['list','Your last list']]:[]),...GENRES.map(g=>[g,g]),...Object.keys(TOPICS).filter(t=>all.filter(c=>alive(c)&&c.t?.includes(t)).length>=6).map(t=>[t,t])];
const listOf=k=>k=='dial'?dials():k=='start'?starters():k=='home'?all.filter(c=>c.c==homeland&&alive(c)):k=='list'?list:k in TOPICS?all.filter(c=>alive(c)&&c.t?.includes(k)).sort((a,b)=>local(a)-local(b)||a.no-b.no):all.filter(c=>alive(c)&&c.g.includes(k)).sort((a,b)=>local(a)-local(b)||a.no-b.no);
let depth=70;
function guide(){const ls=LISTS();if(!ls.some(l=>l[0]==shelfList))shelfList=ls[0][0];const s=$('strip'),x=s.scrollLeft;s.innerHTML=ls.map(l=>`<button role="tab" data-g="${esc(l[0])}" aria-selected="${l[0]==shelfList}">${esc(l[1])}</button>`).join('');s.scrollLeft=x;
 const a=listOf(shelfList);$('guide').innerHTML=a.slice(0,depth).map(line).join('')+(a.length>depth?'<button class="btn" id="deep" style="margin:16px auto;display:block">Show more</button>':'');if($('deep'))$('deep').onclick=()=>{depth+=100;guide()}}

// ---- browse and sets ----
const norm=s=>s.normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase(),key=c=>c.k??=norm([c.n,land(c),...langs(c),...c.l.map(l=>world.native[l]?.[0]||''),...c.g,...(c.t||[])].join(' '));
const art=(g,i=0,k=g)=>{const p=PAL[PICK[g][i%PICK[g].length]],r=rng(seed(k)+7);return[p,`<svg class="art" viewBox="0 0 160 90" preserveAspectRatio="xMaxYMid slice" aria-hidden="true">${MOTIF[g](r,p[1],p[2])}</svg>`]};
const GI={News:0,Business:0,Music:0,Faith:2,Entertainment:0,Learning:0,Parliament:0,'Film and series':3,Kids:0,Sport:0,Culture:1,Lifestyle:1,Shopping:1,General:7};
function browse(){
 const raw=$('q').value.trim(),q=norm(raw);
 if(raw.length>=3){clearTimeout(browse.t);browse.t=setTimeout(()=>findShows(raw,myLands(),12).then(r=>{if($('q').value.trim()!==raw||!r.length||view!='browse')return;found1=r;$('shelf').insertAdjacentHTML('beforeend',`<h2>On TV</h2><div class="shows">${r.map(showRow).join('')}</div>`)}),300)}
 if(q){const w=q.split(/\s+/),r=all.filter(c=>alive(c)&&w.every(x=>key(c).includes(x))).sort((a,b)=>norm(b.n).startsWith(q)-norm(a.n).startsWith(q)||local(a)-local(b));list=r;$('shelf').innerHTML=r.length?`<h2>${many1(r.length)}</h2><div class="guide" data-list="list">${r.slice(0,80).map(line).join('')}</div>`:`<p class="none">Nothing matches “${esc($('q').value)}”. Try a country, a language, or part of a channel name.</p>`;return}
 const n=count(c=>c.g),cc=count(c=>c.own?[]:[c.c]),reg={};Object.keys(cc).forEach(c=>(reg[head.countries[c][1]]??=[]).push(c));const L=Object.entries(count(c=>c.l)).sort((a,b)=>b[1]-a[1]);
 $('shelf').innerHTML=`<h2>Genres</h2><div class="gen">${GENRES.filter(g=>n[g]).map(g=>{const[p,s]=art(g,GI[g]);return`<a href="#genre-${slug(g)}" style="background:${p[0]};color:${p[3]}">${s}<b>${g}</b><span>${n[g]}</span></a>`}).join('')}</div>
 ${(()=>{const t=count(c=>c.t||[]),k=Object.keys(TOPICS).filter(x=>t[x]);return k.length?`<h2>Topics</h2><div class="gen tops">${k.map((x,i)=>{const[p,s]=art(TOPICS[x],i+1,x);return`<a href="#topic-${slug(x)}" style="background:${p[0]};color:${p[3]}">${s}<b>${esc(x)}</b><span>${t[x]}</span></a>`}).join('')}</div>`:''})()}
 <h2>Languages</h2><div class="tongues all">${L.map(tone).join('')}</div><h2>Countries</h2><div class="lands">${Object.keys(reg).sort((a,b)=>reg[b].length-reg[a].length).map(r=>`<h3>${r}</h3>`+reg[r].sort((a,b)=>head.countries[a][0].localeCompare(head.countries[b][0])).map(c=>`<a href="#country-${c.toLowerCase()}"><span class="fan">${all.filter(x=>x.c==c&&alive(x)).slice(0,3).map(x=>pic(x)).join('')}</span><span>${esc(head.countries[c][0])}</span><small>${cc[c]}</small></a>`).join('')).join('')}</div>`}
const TESTS={topic:v=>c=>!!slug2.t[v]&&!!c.t?.includes(slug2.t[v]),genre:v=>c=>slug2.g[v]&&c.g.includes(slug2.g[v]),country:v=>c=>c.c.toLowerCase()==v,lang:v=>c=>c.l.includes(v),time:v=>c=>inTime(c,v)},slug2={g:Object.fromEntries(GENRES.map(g=>[slug(g),g])),t:Object.fromEntries(Object.keys(TOPICS).map(t=>[slug(t),t]))};
const label=(k,v)=>k=='topic'?slug2.t[v]:k=='genre'?slug2.g[v]:k=='country'?head.countries[v.toUpperCase()]?.[0]:k=='lang'?tongue(v):TIMES.find(t=>t[0]==v)?.[1];
function setPage(){
 const ks=Object.keys(f),r=all.filter(c=>alive(c)&&ks.every(k=>TESTS[k](f[k])(c)));list=spread(r);const main=ks[0],v=f[main];
 const g=main=='genre'?slug2.g[v]:main=='topic'?TOPICS[slug2.t[v]]:Object.entries(count(c=>c.g,r)).filter(x=>x[0]!='General').sort((a,b)=>b[1]-a[1])[0]?.[0]||'General';let[p,s]=main=='topic'&&slug2.t[v]?art(g,Object.keys(TOPICS).indexOf(slug2.t[v])+1,slug2.t[v]):art(g in MOTIF?g:'General',main=='genre'?GI[g]:0);
 let t=label(main,v),lang='',st=`background:${p[0]};color:${p[3]}`;if(main=='lang'&&world.native[v]){t=world.native[v][0];lang=world.native[v][1]}
 if(main=='time'){const x=TIMES.find(x=>x[0]==v);st=`background:linear-gradient(${x[4]},${x[4]} 72%,${x[5]} 72%);color:${x[7]}`;s=''}
 const where=Object.keys(count(c=>[c.c],r)).length,say=main=='lang'&&norm(t)!=norm(tongue(v))?tongue(v)+', ':'';
 $('banner').style.cssText=st;$('banner').innerHTML=`${s}<button class="ic back" id="back" aria-label="Back">${ic('prev')}</button><h1 lang="${esc(lang)}">${esc(t)}</h1><p ${main=='time'?`style="color:${TIMES.find(x=>x[0]==v)[8]}"`:''}>${esc(say)}${many1(r.length)}${!r.length?'':main=='country'?`, ${clock[r[0]?.z]||''} there now`:` in ${where} ${where==1?'country':'countries'}`}</p>`;
 $('back').onclick=()=>history.length>1?history.back():location.hash='browse';
 $('chips').innerHTML=['genre','country','lang'].filter(k=>k!=main).map(k=>`<button data-k="${k}" aria-pressed="${!!f[k]}">${f[k]?esc(label(k,f[k])):{genre:'Any genre',country:'Any country',lang:'Any language'}[k]}</button>`).join('');
 $('grid').innerHTML=r.length?list.slice(0,shown).map(card).join(''):`<p class="none">${ks.length>1?'No channels match both. Remove a filter to see more.':'None of these play from where you are right now.'}</p>`;$('grid').dataset.list='list';$('more').hidden=r.length<=shown;
 const c0=r[0]?.c,near=c0&&r.length<9&&main!='country'?all.filter(c=>c.c==c0&&alive(c)&&!r.includes(c)).sort((a,b)=>local(a)-local(b)):[];const shut=main=='country'?all.filter(c=>c.c.toLowerCase()==v&&locked(c)):[];$('shut-in').hidden=!shut.length;$('shut-in').innerHTML=shut.length?`${many1(shut.length,'more channel')} from ${esc(t)} only ${shut.length==1?'opens':'open'} to viewers there: ${shut.map(c=>/^https?:/.test(c.w||'')?`<a href="${esc(c.w)}" target="_blank" rel="noopener">${esc(c.n)}</a>`:esc(c.n)).join(', ')}.`:'';
 $('also').innerHTML=rail('More from '+land(r[0]||{}),near.slice(0,16),{href:'country-'+(c0||'').toLowerCase(),key:'recent'});watch($('set'))}
function sheet(title,items,pick){$('sht').textContent=title;$('shb').innerHTML=items.map((x,i)=>`<button data-i="${i}" aria-pressed="${!!x[2]}">${esc(x[0])}<span>${esc(x[1]??'')}</span></button>`).join('');$('shb').onclick=e=>{const b=e.target.closest('[data-i]');if(b){$('sheet').close();pick(items[b.dataset.i][3])}};$('sheet').showModal()}
$('chips').onclick=e=>{const k=e.target.closest('[data-k]')?.dataset.k;if(!k)return;const o=Object.keys(f).filter(x=>x!=k),r=all.filter(c=>alive(c)&&o.every(x=>TESTS[x](f[x])(c))),fn={genre:c=>c.g.map(slug),country:c=>c.c?[c.c.toLowerCase()]:[],lang:c=>c.l}[k],any={genre:'Any genre',country:'Any country',lang:'Any language'}[k];
 sheet(any.replace('Any ','Choose a '),[[any,r.length,!f[k],''],...Object.entries(count(fn,r)).map(([v,n])=>[label(k,v)||v,n,f[k]==v,v]).sort((a,b)=>a[0].localeCompare(b[0]))],v=>{v?f[k]=v:delete f[k];shown=60;setPage()})};

// ---- my dial ----
let editing=false;
function mine(){const d=dials();$('edit').hidden=!d.length;$('edit').textContent=editing?'Done':'Edit';$('edit').setAttribute('aria-pressed',editing);
 $('dial').innerHTML=(d.length?`<div class="pre${editing?' ed':''}" data-list="dial">${d.map((c,i)=>`<div><span class="n">${i+1}</span>${card(c)}<div class="mv"><button data-mv="-1" data-i="${esc(c.id)}" aria-label="Move ${esc(c.n)} earlier">${ic('prev')}</button><button data-mv="0" data-i="${esc(c.id)}" aria-label="Remove ${esc(c.n)}">${ic('x')}</button><button data-mv="1" data-i="${esc(c.id)}" aria-label="Move ${esc(c.n)} later">${ic('next')}</button></div></div>`).join('')}</div>`:`<div class="zero"><h2>No presets yet</h2><p>Save a channel while you watch it and it takes the next number here. On a keyboard, typing that number tunes to it.</p><button class="btn hot" id="s12">Fill with 12 to start</button></div>`)+rail('Watched lately',my.recent.map(i=>by.get(i)).filter(Boolean),{key:'recent'});
 if($('s12'))$('s12').onclick=()=>{my.saved=starters().map(c=>c.id);keep();mine()};$('pics').checked=my.pics;kidsMark();remSay();
 const nt=all.filter(c=>c.s.some(isYT)).length;$('sat').textContent=scan?`Last scanned ${new Date(scan.at).toLocaleDateString(undefined,{day:'numeric',month:'long'})}. ${Object.keys(scan.ok).length} answered from here.`:'Not scanned on this device yet.';$('about').textContent=`iptv-org, an open community list, had ${(head.seen||0).toLocaleString()} links. channelhop keeps the channels whose stream comes from the broadcaster’s own servers, ${(head.kept||0).toLocaleString()} in all. ${nt?nt+' of them can play through the broadcaster’s official YouTube live stream. ':''} ${head.checked?'Last tested '+head.checked+'.':'They haven’t been tested yet, so some will be off air.'}`}

// ---- player ----
document.addEventListener('securitypolicyviolation',e=>{if(/connect|media/.test(e.effectiveDirective||e.violatedDirective))blocked=true});
const lib=()=>window.Hls?Promise.resolve():lib.p??=new Promise((ok,no)=>{const s=document.createElement('script');s.src=HLS;s.onload=ok;s.onerror=()=>{lib.p=null;no()};document.head.append(s)});
const V=$('v');
function slate(msg,to){const s=$('slate'),w=to||cur.w;s.className='slate'+(msg?' say':' tune');s.innerHTML=ident(cur,esc)+(msg?`<p>${esc(msg)}${/^https?:/.test(w||'')?`<br><a href="${esc(w)}" target="_blank" rel="noopener">Watch on ${esc(new URL(w).hostname.replace(/^www\./,''))}</a>`:''}</p>`:'')}
let yt=null;
// ---- casting: Chrome sends the stream to a Chromecast or Google TV, played there by Google's own player. Safari offers AirPlay ----
let tv=null;const tvName=()=>tv?.getCastDevice?.().friendlyName||'the TV';
const castable=on=>{for(const i of['cast','tv'])$(i).hidden=!on};
function castSetup(){
 if(location.protocol=='file:'||!window.chrome)return;
 window.__onGCastApiAvailable=ok=>{if(!ok)return;const C=cast.framework,x=C.CastContext.getInstance();
  x.setOptions({receiverApplicationId:chrome.cast.media.DEFAULT_MEDIA_RECEIVER_APP_ID,autoJoinPolicy:chrome.cast.AutoJoinPolicy.ORIGIN_SCOPED});
  const was=()=>{const st=x.getCastState(),s=x.getCurrentSession();castable(st!='NO_DEVICES_AVAILABLE');$('player').classList.toggle('ontv',st=='CONNECTED');
   if(st=='CONNECTED'&&s&&tv!=s){tv=s;if(cur)tune(0)}else if(st!='CONNECTED'&&tv){tv=null;if(cur)tune(0)}};
  x.addEventListener(C.CastContextEventType.CAST_STATE_CHANGED,was);
  // A stream the TV gives up on is passed over for the channel's next one
  const rp=new C.RemotePlayer(),rc=new C.RemotePlayerController(rp);rc.addEventListener(C.RemotePlayerEventType.PLAYER_STATE_CHANGED,()=>{if(tv&&rp.playerState=='IDLE'&&tv.getMediaSession?.()?.idleReason=='ERROR'&&toTV.me==turn)tune(tune.i+1)});
  was()};
 const s=document.createElement('script');s.src='https://www.gstatic.com/cv/js/sender/v1/cast_sender.js?loadCastFramework=1';document.head.append(s)}
if(window.WebKitPlaybackTargetAvailabilityEvent)V.addEventListener('webkitplaybacktargetavailabilitychanged',e=>castable(e.availability=='available'));
// The TV's player has to be told when pieces are fragmented MP4 rather than MPEG-TS
async function fmp4(u){try{let{text,url}=await Scan.get(u);if(text.includes('#EXT-X-STREAM-INF')){const l=text.split(/\r?\n/).map(x=>x.trim()).find(x=>x&&x[0]!='#');({text,url}=await Scan.get(new URL(l,url).href))}return/#EXT-X-MAP|\.(m4s|mp4|cmf[va])(\?|$)/m.test(text)}catch{return false}}
function onTV(msg){const s=$('slate');s.className='slate say';s.innerHTML=ident(cur,esc)+`<p>${esc(msg)}<br><button id="here">Watch here instead</button></p>`;$('here').onclick=()=>cast.framework.CastContext.getInstance().endCurrentSession(true)}
async function toTV(c,s,me){toTV.me=me;onTV(`Sending to ${tvName()}`);const m=chrome.cast.media,fm=await fmp4(s[0]);if(me!=turn||!tv)return;
 const info=new m.MediaInfo(s[0],'application/x-mpegURL');info.contentUrl=s[0];info.streamType=m.StreamType.LIVE;info.metadata=new m.GenericMediaMetadata();info.metadata.title=c.n;info.metadata.subtitle=land(c);
 if(fm){info.hlsSegmentFormat='fmp4';info.hlsVideoSegmentFormat='fmp4'}const r=new m.LoadRequest(info);r.autoplay=true;
 wait=setTimeout(()=>me==turn&&tune(tune.i+1),30000);
 const no=()=>{if(me==turn){clearTimeout(wait);tune(tune.i+1)}};tv.loadMedia(r).then(e=>{if(e)return no();if(me!=turn)return;clearTimeout(wait);hops=0;onTV(`Playing on ${tvName()}`)},no)}
function castMenu(){
 if(window.cast?.framework){const x=cast.framework.CastContext.getInstance();if(!tv)return x.requestSession().catch(()=>{});return sheet(`Playing on ${tvName()}`,[['Watch here instead','',false,1],['Choose another TV','',false,2]],k=>k==1?x.endCurrentSession(true):x.requestSession().catch(()=>{}))}
 // AirPlay takes the station's own stream, so the picture leaves the in-page player first
 if(V.webkitShowPlaybackTargetPicker){const s=cur?.s[tune.i];if(s&&!isYT(s)&&hls){hls.destroy();hls=null;V.src=s[0];V.play().catch(()=>{})}V.webkitShowPlaybackTargetPicker()}}
const ytId=s=>s[0].slice(3).split('|'),ytLive=s=>`https://www.youtube.com/channel/${ytId(s)[0]}/live`;
function halt(){clearTimeout(wait);yt?.stop();yt=null;$('player').classList.remove('tube');hls?.destroy();hls=null;V.onplaying=V.onerror=null;V.removeAttribute('src');V.load()}
// Leaves the picture playing at the bottom of the page it was opened from
let from='home';const shrink=()=>location.hash=from;
let hop=0,hops=0,why='';
function play(c,go=true,dir=0){hop=dir;why='';
 if(!c||kidsOn()&&!kid(c))return;if(cur&&cur!=c){const u=grab(V);if(u)hang(cur,u)}cur=c;$('player').hidden=false;B.classList.add('playing');
 my.recent=[c.id,...my.recent.filter(i=>i!=c.id)].slice(0,14);keep();
 $('pn').textContent=c.n;listing(c);$('pm').textContent=c.own?'From your playlist':`${land(c)}, ${clock[c.z]} there now. ${langs(c).slice(0,3).join(', ')}.${local(c)&&c.c!=homeland&&!scan?.ok[c.id]?' Usually plays only inside the country.':''}`;
 $('osd').textContent=`${num(c)}  ${c.n}`;$('osd').classList.add('on');clearTimeout(play.o);play.o=setTimeout(()=>$('osd').classList.remove('on'),2600);
 const w=/^https?:/.test(c.w||'');$('site').hidden=!w;if(w)$('site').href=c.w;$('ver').hidden=c.s.length<2;
 const fit=s=>(scan?.ok[c.id]==s[0])*4+(s[3]===1)*2+(isYT(s)?1:0);c.s=[...c.s].sort((a,b)=>fit(b)-fit(a));glow(palOf(c));mark();lit();
 if('mediaSession'in navigator&&window.MediaMetadata){navigator.mediaSession.metadata=new MediaMetadata({title:c.n,artist:land(c)});try{navigator.mediaSession.setActionHandler('nexttrack',()=>zap(1));navigator.mediaSession.setActionHandler('previoustrack',()=>zap(-1))}catch{}}
 $('near').innerHTML=c.own?'':rail('More from '+land(c),all.filter(x=>x.c==c.c&&x!=c&&alive(x)).sort((a,b)=>local(a)-local(b)).slice(0,14),{href:'country-'+c.c.toLowerCase(),key:'recent'});
 if(go&&view!='live')location.hash='live';tune(0);poke();earMark()}
const lit=()=>document.querySelectorAll('.line').forEach(l=>l.classList.toggle('on',l.dataset.id==cur?.id));
function lost(c,me,tube){
 if(blocked)return slate('Outside video is switched off in this preview. Open channelhop.html in Chrome to watch.');
 if(tv){const only=tube&&c.s.every(isYT);onTV(only?'This channel plays only in YouTube’s own player, which can’t be sent to a TV from here. Open it in the YouTube app and cast it from there.':`${tvName()} couldn’t play this channel.`);if(only){const p=$('slate').querySelector('p');p.insertAdjacentHTML('beforeend',` <a href="${esc(ytLive(tube))}" target="_blank" rel="noopener">Open in YouTube</a>`)}if(hop&&hops<6){hops++;setTimeout(()=>me==turn&&zap(hop,true),2600)}return}
 const here=head.countries[homeland]?.[0]||'your country',msg=tube?'This broadcaster keeps its live stream on YouTube.':why=='refused'||local(c)&&c.c!=homeland?`This station doesn’t open to viewers in ${here}.`:'This station isn’t answering right now.';
 const auto=hop&&hops<6;slate(msg+(auto?' Hopping to the next one.':''),tube&&ytLive(tube));
 // Leave it out of the lists for a day, unless it's really our own connection that is down
 if(location.protocol!='file:'&&!c.own)fetch('youtube.json',{method:'HEAD',cache:'no-store'}).then(r=>{if(!r.ok)return;miss[c.id]=Date.now();for(const k in miss)if(Date.now()-miss[k]>864e5)delete miss[k];store('channelhop:miss',miss)}).catch(()=>{});
 if(auto){hops++;setTimeout(()=>me==turn&&view=='live'&&zap(hop,true),1600)}}
async function tune(i){
 halt();const me=++turn,c=cur,s=c.s[i];tune.i=i;
 const tube=c.s.find(isYT);if(!s){lost(c,me,tube);return}
 if(tv){if(isYT(s))return tune(i+1);return toTV(c,s,me)}
 slate();const fail=()=>{if(me==turn){clearTimeout(wait);tune(i+1)}},ok=()=>{if(me==turn){clearTimeout(wait);$('slate').classList.add('off');hops=0;if(miss[c.id]){delete miss[c.id];store('channelhop:miss',miss)}}};
 if(isYT(s)){
  if(location.protocol=='file:'){slate('This one plays in YouTube’s player, which only works in the hosted app.',ytLive(s));return}
  try{await Tube.api()}catch{blocked=blocked||!window.YT;return fail()}if(me!=turn)return;
  clearTimeout(wait);$('player').classList.add('tube');const[id,who,first]=ytId(s);
  yt=Tube.open($('yt'),{id,who,first},{live:ok,fail:()=>{yt=null;fail()}});return}
 wait=setTimeout(fail,18000);V.onplaying=ok;const go=()=>V.play().catch(()=>{if(me!=turn||!V.paused)return;V.muted=true;V.play().catch(()=>{});icons()});
 try{await lib()}catch{}if(me!=turn)return;
 if(/\.(mp4|webm)(\?|$)/.test(s[0])||!(window.Hls&&Hls.isSupported())){V.onerror=fail;V.src=s[0];go();return}
 hls=new Hls({manifestLoadingMaxRetry:0,levelLoadingMaxRetry:1,startLevel:-1,abrEwmaDefaultEstimate:1.2e6});let fixed=0;
 hls.on(Hls.Events.ERROR,(_,d)=>{if([401,403,451].includes(d.response?.code))why='refused';if(!d.fatal||me!=turn)return;if(d.type=='mediaError'&&!fixed++)hls.recoverMediaError();else fail()});hls.on(Hls.Events.MANIFEST_PARSED,()=>{earOnly();go()});hls.loadSource(s[0]);hls.attachMedia(V)}
function zap(d,auto){if(!auto)hops=0;const on=c=>c==cur||alive(c);let a=(list.length>1&&list.includes(cur)?list:listOf(shelfList)).filter(on);if(!a.includes(cur)||a.length<2)a=all.filter(on);play(a[(a.indexOf(cur)+d+a.length)%a.length],true,d);document.querySelector('#live .line.on')?.scrollIntoView({block:'nearest'})}
function off(){turn++;halt();if(tv)cast.framework.CastContext.getInstance().endCurrentSession(true);cur=null;$('player').hidden=true;B.classList.remove('playing');lit();if(view=='live')guide()}
const mark=()=>{const on=my.saved.includes(cur.id);$('save').setAttribute('aria-pressed',on);$('save').lastChild.textContent=on?'Preset '+(my.saved.indexOf(cur.id)+1):'Save'};
const icons=()=>{$('pp').innerHTML=ic(V.paused?'play':'pause');$('pp').setAttribute('aria-label',V.paused?'Play':'Pause');$('mu').innerHTML=ic(V.muted?'mute':'vol');$('mu').setAttribute('aria-label',V.muted?'Unmute':'Mute')};
V.onplay=V.onpause=V.onvolumechange=icons;
const poke=()=>{const s=$('stage');s.classList.add('show');clearTimeout(poke.t);poke.t=setTimeout(()=>s.classList.remove('show'),3200)};
// Light from the picture spills around it, like a set in a dark room
const amb=$('amb').getContext('2d');function glow(p){const g=amb.createLinearGradient(0,0,16,9);g.addColorStop(0,p[0]);g.addColorStop(1,p[2]);amb.globalAlpha=1;amb.fillStyle=g;amb.fillRect(0,0,16,9)}
setInterval(()=>{if(cur&&view=='live'&&!V.paused&&V.videoWidth&&!document.hidden){amb.globalAlpha=.35;try{amb.drawImage(V,0,0,16,9)}catch{}}},400);

// ---- channel scan ----
let scanning=null;
const canScan=()=>!blocked&&location.protocol!='file:';
function prompt1(){const p=$('tune');p.hidden=!(canScan()&&!scan&&!scanning&&Date.now()-(my.later||0)>3*864e5)}
async function startScan(){
 if(scanning)return;off();scanning=new AbortController;const d=$('scan'),found=[];$('sn').textContent='0';$('sb').style.width='0';$('sw').innerHTML='';$('ss').textContent='Listening for stations';$('sx').textContent='Stop';d.showModal();let lock;try{lock=await navigator.wakeLock?.request('screen')}catch{}
 const r=await Scan.run(all.filter(c=>!c.own),{signal:scanning.signal,step:(n,t,c,k)=>{$('sb').style.width=100*n/t+'%';$('sn').textContent=k;$('ss').textContent=`${t-n} left to check`;if(c&&n%2==0){found.unshift(c);found.length=Math.min(found.length,6);$('sw').innerHTML=found.map(x=>`<span class="pic">${ident(x,esc)}</span>`).join('')}}});
 lock?.release?.().catch(()=>{});scanning=null;if(!r){d.close();return}
 const k=Object.keys(r.ok).length;if(k<20){$('ss').textContent='Almost nothing answered, so the connection is probably the problem. Nothing was changed.';$('sx').textContent='Close';return}
 scan=r;gone=new Set(r.no);store('channelhop:scan',r);for(const i in miss)delete miss[i];store('channelhop:miss',miss);
 const yt=all.filter(c=>!r.ok[c.id]&&alive(c)&&c.s.some(isYT)).length;$('sn').textContent=k+yt;$('ss').textContent=`channels play where you are. ${r.no.length-all.filter(c=>gone.has(c.id)&&alive(c)).length} that don’t are now hidden.`;$('sx').textContent='Start watching'}
$('sx').onclick=()=>{if(scanning)scanning.abort();else{$('scan').close();location.hash=='#home'||!location.hash?route():location.hash='home'}};
$('scan').oncancel=e=>{if(scanning){e.preventDefault();scanning.abort()}};
for(const i of['tgo','tgo2'])$(i).onclick=startScan;$('tno').onclick=()=>{my.later=Date.now();keep();prompt1()};

// ---- events ----
document.addEventListener('click',e=>{
 const t=e.target.closest('[data-id]');if(t){const c=by.get(t.dataset.id),k=t.closest('[data-list]')?.dataset.list;if(t.closest('#guide'))list=Object.assign([...listOf(shelfList)],{key:shelfList});else if(k&&k!='list'&&k!='recent'){list=Object.assign([...listOf(k)],{key:k});shelfList=k}else if(k=='list'){list=[...list];shelfList='list'}else{shelfList='start';list=Object.assign(starters(),{key:'start'})}depth=Math.max(70,list.indexOf(c)+20);return play(c)}
 const g=e.target.closest('[data-g]');if(g){shelfList=g.dataset.g;depth=70;guide();g.scrollIntoView?.({inline:'center',block:'nearest'});if(!wide())scrollTo({top:$('live').offsetTop-$('stage').offsetHeight+1});else document.querySelector('main').scrollTop=0;return}
 const m=e.target.closest('[data-mv]');if(m){const a=my.saved,i=a.indexOf(m.dataset.i),d=+m.dataset.mv;if(!d)a.splice(i,1);else if(a[i+d]!==undefined)[a[i],a[i+d]]=[a[i+d],a[i]];keep();if(!a.length)editing=false;mine()}});
$('hp').onclick=()=>hero(stop-1);$('hn').onclick=()=>hero(stop+1);$('hh').onclick=()=>{paused=!paused;hero(stop,0)};
$('find').onclick=()=>{location.hash='browse';if(view!='browse')route();$('q').focus()};
$('q').oninput=browse;$('more').onclick=()=>{shown+=60;setPage()};$('edit').onclick=()=>{editing=!editing;mine()};
$('shx').onclick=()=>$('sheet').close();$('sheet').onclick=e=>{if(e.target==$('sheet'))$('sheet').close()};
$('pics').onchange=e=>{my.pics=e.target.checked;keep()};
$('big').onclick=$('grow').onclick=()=>location.hash='live';$('mini').onclick=shrink;$('shut').onclick=off;for(const i of['zu','au'])$(i).onclick=()=>zap(-1);for(const i of['zd','ad'])$(i).onclick=()=>zap(1);
$('pp').onclick=()=>V.paused?V.play().catch(()=>{}):V.pause();$('mu').onclick=()=>V.muted=!V.muted;
$('fs').onclick=()=>document.fullscreenElement?document.exitFullscreen():$('stage').requestFullscreen?$('stage').requestFullscreen().then(()=>screen.orientation?.lock?.('landscape').catch(()=>{})).catch(()=>{}):V.webkitEnterFullscreen?.();
for(const i of['cast','tv'])$(i).onclick=castMenu;castSetup();
$('pip').hidden=!document.pictureInPictureEnabled;$('pip').onclick=()=>(document.pictureInPictureElement?document.exitPictureInPicture():V.requestPictureInPicture()).catch(()=>{});
$('save').onclick=()=>{const i=my.saved.indexOf(cur.id);i<0?my.saved.push(cur.id):my.saved.splice(i,1);keep();mark();guide();lit()};
$('dice').onclick=()=>{const a=all.filter(c=>alive(c)&&!local(c)&&c!=cur);play(a[Math.random()*a.length|0])};
$('ver').onclick=()=>sheet('Quality',cur.s.map((s,i)=>[isYT(s)?'YouTube':s[1]?s[1]+'p':'Automatic',s[2]?'In country only':'Stream '+(i+1),i==tune.i,i]),i=>tune(i));
$('zzz').onclick=()=>sheet('Sleep timer',[0,15,30,60,90].map(m=>[m?`Stop in ${m} minutes`:'Off','',sleep==m,m]),m=>{sleep=m;clearTimeout(sleepT);if(m)sleepT=setTimeout(()=>{sleep=0;$('zzz').lastChild.textContent='Sleep';$('zzz').setAttribute('aria-pressed',false);off()},m*6e4);$('zzz').lastChild.textContent=m?m+' min':'Sleep';$('zzz').setAttribute('aria-pressed',!!m)});
// Swipe the picture down for the mini player, up for full screen, sideways to change channel
{let a=null;const s=$('stage'),ease=(t,o)=>{s.style.transition=t?'transform .2s':'';s.style.transform=t===''?'':o||''};
 s.onpointerdown=e=>{if(!e.target.closest('button,a')){a=[e.clientX,e.clientY,e.timeStamp];s.style.transition='';if(e.pointerType!='mouse')try{s.setPointerCapture(e.pointerId)}catch{}}};
 s.onpointermove=e=>{if(e.pointerType=='mouse')return poke();if(!a||view!='live'||document.fullscreenElement)return;const y=e.clientY-a[1];if(y>12&&y>Math.abs(e.clientX-a[0]))s.style.transform=`translateY(${y}px) scale(${Math.max(.5,1-y/1100)})`};
 s.onpointercancel=()=>{a=null;ease(1)};
 s.onpointerup=e=>{if(!a)return;const x=e.clientX-a[0],y=e.clientY-a[1],fast=e.timeStamp-a[2]<260;a=null;if(view!='live')return;const far=(d,n)=>Math.abs(d)>n||fast&&Math.abs(d)>30,full=document.fullscreenElement;
  if(Math.abs(y)>Math.abs(x)&&far(y,80)){ease('');if(y>0)full?$('fs').click():shrink();else if(!full)$('fs').click();return}
  ease(1);if(far(x,60)&&Math.abs(x)>Math.abs(y))return zap(x<0?1:-1);
  s.classList.contains('show')&&e.pointerType!='mouse'?s.classList.remove('show'):poke()}}
{let d=null;const c=$('earth');c.onpointerdown=e=>{d={x:e.clientX,y:e.clientY,a:globe.lon,b:globe.lat,m:0};c.setPointerCapture(e.pointerId);cancelAnimationFrame(globe.f)};
 c.onpointermove=e=>{if(!d)return;const x=e.clientX-d.x,y=e.clientY-d.y;d.m=Math.max(d.m,Math.hypot(x,y));if(d.m>6){paused=true;clearTimeout(tourT);globe.lon=d.a-x/globe.R*57;globe.lat=Math.max(-65,Math.min(65,d.b+y/globe.R*57));globe.draw()}};
 c.onpointercancel=()=>d=null;c.onpointerup=e=>{if(!d)return;const tap=d.m<=6;d=null;const h=$('hh');if(h&&paused){h.innerHTML=ic('play');h.setAttribute('aria-label','Resume tour')}if(!tap)return;const r=c.getBoundingClientRect(),x=e.clientX-r.left,y=e.clientY-r.top;let best=null,bd=34;for(const [z,p] of Object.entries(world.zones)){const q=globe.at(...p);if(q){const k=Math.hypot(q[0]-x,q[1]-y);if(k<bd){bd=k;best=z}}}if(best){const o=all.find(c=>c.z==best);if(o)location.hash='country-'+o.c.toLowerCase()}}}
$('add').onclick=()=>{let name='',n=0;for(const raw of $('m3u').value.split(/\r?\n/)){const l=raw.trim();if(!l)continue;if(l.startsWith('#EXTINF')){name=l.slice(l.lastIndexOf(',')+1).trim();continue}if(l[0]=='#')continue;if(/^https:\/\//i.test(l)){const c={id:'own:'+l,n:name||new URL(l).hostname,c:'',l:[],g:['Your channels'],z:Intl.DateTimeFormat().resolvedOptions().timeZone,w:'',s:[[l,0,0]],own:1};if(!by.has(c.id)){my.own.push(c);all.push(c);by.set(c.id,c)}if(!my.saved.includes(c.id))my.saved.push(c.id);n++;name=''}else if(!/^http:/i.test(l))name=l}
 $('said').textContent=n?`Added ${n}.`:'No https links found in that text.';if(n){$('m3u').value='';keep();tick();mine()}};
let digits='',dt=0;
addEventListener('keydown',e=>{if(/INPUT|TEXTAREA|SELECT/.test(e.target.tagName)||$('sheet').open||e.ctrlKey||e.metaKey||e.altKey){return}
 if(e.key=='/'){e.preventDefault();$('find').click()}
 if(/^\d$/.test(e.key)){digits+=e.key;$('osd').textContent=digits;$('osd').classList.add('on');clearTimeout(dt);dt=setTimeout(()=>{const n=+digits;digits='';play(n<=my.saved.length?by.get(my.saved[n-1]):all.find(c=>c.no==n))},900)}
 if(!cur||view!='live')return;if(e.key=='ArrowUp'||e.key=='PageUp'){e.preventDefault();zap(-1)}if(e.key=='ArrowDown'||e.key=='PageDown'){e.preventDefault();zap(1)}if(e.key=='m')yt?yt.toggleMute():V.muted=!V.muted;if(e.key=='f')$('fs').click();if(e.key==' '&&e.target==B){e.preventDefault();$('pp').click()}});
// ---- shows: web series (series.json) and short films (shorts.json), from their makers' own YouTube channels ----
let SER=[],SHO=[],sp=null,sLangPick='';
const VLANGS=['hin','tam','tel','mal','kan'];
my.vodMiss??={};
const sKey=x=>(x.v?'f:':'s:')+x.id,sAt=x=>(x.v?my.shorts:my.series)?.[x.id],sLang=x=>x.l.map(tongue).join(', ');
// A title that came from the wrong channel or wouldn't play here stays off the shelves for a week
const sGone=x=>Date.now()-(my.vodMiss[sKey(x)]||0)<7*864e5;
const sPic=(x,i)=>`<span class="pic">${ident({id:sKey(x),n:x.n,g:['Film and series'],pi:i},esc)}</span>`;
const sHref=x=>`#${x.v?'short':'series'}-${x.id}`;
const sCard=([x,i])=>{const a=sAt(x);return`<a class="card" href="${sHref(x)}" aria-label="${esc(x.n)}, ${esc(x.by)}">${sPic(x,i)}<small>${esc(a?(x.v?'Carry on watching':`Carry on: episode ${a[0]+1}`):`${x.by}, ${sLang(x)}`)}</small></a>`};
// The ones you started come first, the latest first
const sOrder=list=>kidsOn()?[]:list.map((x,i)=>[x,i]).filter(([x])=>!sGone(x)&&(!sLangPick||x.l.includes(sLangPick))).sort((a,b)=>(sAt(b[0])?.[2]||0)-(sAt(a[0])?.[2]||0));
const sStop=()=>{sp?.t.stop();sp=null};
const sEps=(n,k)=>Array.from({length:n},(_,j)=>`<button data-ep="${j}" aria-pressed="${j==k}" aria-label="Episode ${j+1}">${j+1}</button>`).join('');
function shelf(films){
 const el=$('shows'),list=films?SHO:SER,got=sOrder(list);
 const langs=VLANGS.filter(l=>list.some(x=>x.l.includes(l)));
 el.innerHTML=`<div class="bar"><h1>Shows</h1></div>
 <div class="chips stabs"><a href="#shows" aria-pressed="${!films}">Web series</a><a href="#shorts" aria-pressed="${!!films}">Short films</a></div>
 ${kidsOn()?'<p class="none">Kids mode is on, so shows are hidden.</p>':`<div class="chips" id="slangs"><button data-sl="" aria-pressed="${!sLangPick}">All</button>${langs.map(l=>`<button data-sl="${l}" aria-pressed="${sLangPick==l}">${esc(tongue(l))}</button>`).join('')}</div>
 <p class="none sintro">${films?'Short films':'Whole seasons'} from the makers’ own YouTube channels, in YouTube’s player, ads included.</p>
 <div class="grid">${got.length?got.map(sCard).join(''):`<p class="none">${list.length?'None in this language yet.':'Loading'}</p>`}</div>`}`;
 $('slangs')&&($('slangs').onclick=e=>{const b=e.target.closest('[data-sl]');if(b){sLangPick=b.dataset.sl;shelf(films)}})}
function show(kind,id){
 sStop();const el=$('shows');
 if(kind=='shorts'||!id){if(!SER.length&&!SHO.length){el.innerHTML='<p class="none">Loading shows</p>';return}return shelf(kind=='shorts'||kind=='short')}
 const list=kind=='short'?SHO:SER,i=list.findIndex(x=>x.id==id),x=list[i];
 if(!x||kidsOn())return shelf(kind=='short');
 if(cur)off();
 const film=!!x.v,a=sAt(x)||[0,0];let n=x.e||0;
 el.innerHTML=`<div class="sstage"><div id="sp"></div><div class="sslate" id="ssl">${sPic(x,i)}<p id="sw">${film?'Opening the film':`Opening episode ${a[0]+1}`}</p></div></div>
 <div class="shead"><a class="back" href="${film?'#shorts':'#shows'}">${film?'All short films':'All web series'}</a><h1>${esc(x.n)}</h1><p>${esc([x.by,sLang(x),x.g].filter(Boolean).join(' · '))}</p>${x.a?`<p class="about">${esc(x.a)}</p>`:''}</div>
 ${film?'':`<h2 class="sh2">Episodes</h2><div class="eps" id="eps">${sEps(n,a[0])}</div>`}
 <p class="none">From ${esc(x.by)}’s own YouTube channel, with YouTube’s ads. <a href="${film?`https://www.youtube.com/watch?v=${esc(x.v)}`:`https://www.youtube.com/playlist?list=${esc(x.list)}`}" target="_blank" rel="noopener">Open it on YouTube</a></p>`;
 const mark=k=>document.querySelectorAll('#eps [data-ep]').forEach(b=>b.setAttribute('aria-pressed',b.dataset.ep==k));
 if(!film)$('eps').onclick=e=>{const b=e.target.closest('[data-ep]');if(b&&sp){sp.t.play(+b.dataset.ep);mark(b.dataset.ep)}};
 const lost=why=>{sp=null;if(why=='wrong'||why=='blocked'){my.vodMiss[sKey(x)]=Date.now();keep()}$('ssl').hidden=false;$('sw').textContent=`This ${film?'film':'series'} won’t play here right now. It may still open on YouTube.`};
 const opts={on:()=>{$('ssl').hidden=true},fail:lost,at:(k,t,m)=>{const box=film?(my.shorts??={}):(my.series??={});box[x.id]=[k,t,Date.now()];keep();if(film)return;if(m&&m!=n){n=m;$('eps').innerHTML=sEps(n,k)}else mark(k)}};
 Tube.api().then(()=>{if(view!='shows'||!$('sp'))return;
  sp={id:x.id,t:film?Tube.film($('sp'),{v:x.v,who:x.who,t:a[1]},opts):Tube.series($('sp'),{list:x.list,who:x.who,i:a[0],t:a[1]},opts)}}).catch(()=>lost('slow'))}

function route(){
 const h=location.hash.slice(1)||'home',m=h.match(/^(genre|topic|country|lang|time)-(.+)$/),sm=h.match(/^(shows|shorts|series|short)(?:-(.+))?$/);let v=m?'set':sm?'shows':({now:'home',dial:'mine'}[h]||h);if(!['home','live','tvguide','browse','set','mine','multi','shows'].includes(v))v='home';if(view=='multi'&&v!='multi')mvStop();if(v!='shows')sStop();
 view=v;B.dataset.view=v;for(const s of['home','live','tvguide','browse','set','mine','multi','shows'])$(s).hidden=s!=v;
 const tabs={home:'#home',live:'#live',tvguide:'#tvguide',browse:'#browse',set:'#browse',mine:'#mine',multi:'#live',shows:'#shows'};document.querySelectorAll('nav a').forEach(a=>a.getAttribute('href')==tabs[v]?a.setAttribute('aria-current','page'):a.removeAttribute('aria-current'));
 scrollTo(0,0);if(v!='live')from=h;
 if(v=='set'){f={[m[1]]:m[2]};shown=60;setPage()}if(v=='browse')browse();if(v=='mine')mine();if(v=='tvguide')tvView();if(v=='multi')mvShow();if(v=='shows')show(sm[1],sm[2]);if(v=='home'){prompt1();home();fit();hero(stop,0)}
 if(v=='live'){if(!cur){const c=by.get(my.recent[0])||starters()[0];if(!list.length)list=Object.assign([...listOf(shelfList)],{key:shelfList});play(c,false)}guide();document.querySelector('#strip [aria-selected=true]')?.scrollIntoView({inline:'center',block:'nearest'});if(wide())document.querySelector('.line.on')?.scrollIntoView({block:'center'});scrollTo(0,0)}}
addEventListener('hashchange',route);addEventListener('resize',()=>{fit();wire()});

// ---- the full guide: several days of shows, a file per day and country (tools/build_guide.py) ----
const GD={idx:undefined,f:{}};
const gIndex=()=>GD.idx!==undefined?Promise.resolve(GD.idx):(GD.p??=fetch('guide/index.json').then(r=>r.ok?r.json():null).catch(()=>null).then(x=>GD.idx=x));
// Descriptions are apart, in one of a few files per country and day, picked by the channel id
const bucket=id=>[...id].reduce((t,ch)=>t+ch.charCodeAt(0),0)%(GD.idx?.more||8);
const gFile=(day,cc,more)=>{const k=`${day}/${cc}${more!=null?'.more.'+more:''}`;return GD.f[k]??=fetch(`guide/${k}.json`).then(r=>r.ok?r.json():{ch:{}}).catch(()=>({ch:{}}))};
const nowM=()=>Date.now()/6e4,dayStart=d=>{const t=new Date(d);t.setHours(0,0,0,0);return t};
// The UTC days whose files hold a local day's shows
const utcDays=(a,b)=>{const o=[];for(let t=Math.floor(a/1440)*1440;t<b;t+=1440)o.push(new Date(t*6e4).toISOString().slice(0,10));return o};
async function shows(cs,a,b){const idx=await gIndex();if(!idx)return{};const days=utcDays(a,b).filter(d=>idx.days.includes(d)),ccs=[...new Set(cs.map(c=>c.c))],m={};
 const files=await Promise.all(days.flatMap(d=>ccs.map(cc=>gFile(d,cc).then(f=>[d,f]))));
 for(const c of cs)for(const[d,f]of files){const l=f.ch[c.id];if(!l)continue;const x=m[c.id]??={};l.forEach((p,i)=>{if(p[0]+p[1]>a&&p[0]<b&&!x[p[0]])x[p[0]]=full(p,d,i)})}
 return Object.fromEntries(Object.entries(m).map(([k,v])=>[k,Object.values(v).sort((x,y)=>x[0]-y[0])]))}
// A show: start, length, title, episode, kind, and where its description is: day file and place in it
const full=(p,d,i)=>[p[0],p[1],p[2],p[3]||'',p[4]||'',d,i];
const when=m=>new Date(m*6e4),clockOf=m=>when(m).toLocaleTimeString([],{hour:'numeric',minute:'2-digit'});
const dayName=m=>{const d=dayStart(when(m)),t=dayStart(new Date),n=Math.round((d-t)/864e5);return n==0?'Today':n==1?'Tomorrow':n==-1?'Yesterday':d.toLocaleDateString([],{weekday:'long'})};
let tvDay=0,tvWho='',tvRows=[],tvAt=0,tvData={};const PX=4,RH=64;
function tvChoices(idx){const o=[];if(dials().some(c=>idx.cover[c.c]))o.push(['dial','My dial']);if(homeland&&idx.cover[homeland])o.push([homeland,head.countries[homeland]?.[0]||homeland]);
 Object.keys(idx.cover).filter(cc=>cc!=homeland&&head.countries[cc]).sort((a,b)=>head.countries[a][0].localeCompare(head.countries[b][0])).forEach(cc=>o.push([cc,head.countries[cc][0]]));return o}
async function tvView(){
 const idx=await gIndex();if(view!='tvguide')return;
 if(!idx){$('tvg').hidden=true;$('tvd').innerHTML='';$('tvw').hidden=true;$('tvn').hidden=false;$('tvn').textContent='The TV guide isn’t ready yet. It comes with the next nightly update.';return}
 const ch=tvChoices(idx);if(!ch.some(x=>x[0]==tvWho))tvWho=ch[0]?.[0]||'';$('tvw').hidden=!ch.length;$('tvw').textContent=ch.find(x=>x[0]==tvWho)?.[1]||'';
 // Local days that the files reach
 const last=Math.max(...idx.days.map(d=>Date.parse(d)/6e4+1440)),days=[];for(let d=dayStart(new Date);d/6e4<last&&days.length<8;d=new Date(d.getFullYear(),d.getMonth(),d.getDate()+1))days.push(d);
 tvDay=Math.min(tvDay,days.length-1);$('tvd').innerHTML=days.map((d,i)=>`<button role="tab" data-d="${i}" aria-selected="${i==tvDay}">${esc(dayName(d/6e4))}<small>${d.toLocaleDateString([],{day:'numeric',month:'short'})}</small></button>`).join('');
 tvAt=days[tvDay]/6e4;$('tvq').value?tvFind():tvGrid()}
async function tvGrid(){
 $('tvf').hidden=true;$('tvg').hidden=false;
 const cs=(tvWho=='dial'?dials():all.filter(c=>c.c==tvWho)).filter(alive),a=tvAt,b=a+1440,me=++tvGrid.n;
 tvData=await shows(cs,a,b);if(me!=tvGrid.n)return;
 tvRows=cs.filter(c=>tvData[c.id]?.length);if(tvWho!='dial')tvRows.sort((x,y)=>local(x)-local(y)||num(x)-num(y));
 const none=cs.length-tvRows.length;$('tvn').hidden=!!tvRows.length&&!none;$('tvn').textContent=tvRows.length?`${many1(none,'more channel')} here ${none==1?'publishes':'publish'} no schedule.`:'None of these channels publishes a schedule for this day.';
 const g=$('tvg'),inn=$('tvin'),W=1440*PX;inn.style.cssText=`width:${W}px;height:${tvRows.length*RH+40}px`;
 let ruler='';for(let m=0;m<1440;m+=30)ruler+=`<span style="left:${m*PX}px">${clockOf(a+m)}</span>`;
 const n=nowM();inn.innerHTML=`<div class="tvh"><b class="tvk"></b>${ruler}</div><div class="tvnow" style="left:${(n-a)*PX}px" ${n<a||n>b?'hidden':''}></div><div id="tvrows"></div>`;
 g.scrollTop=0;g.scrollLeft=Math.max(0,((n>a&&n<b?n:a+19*60)-a-30)*PX);tvPaint()}
tvGrid.n=0;
function tvPaint(){const g=$('tvg'),box=$('tvrows');if(!box)return;const i0=Math.max(0,Math.floor((g.scrollTop-40)/RH)-4),i1=Math.min(tvRows.length,i0+Math.ceil(g.clientHeight/RH)+9),a=tvAt,n=nowM(),rem=new Set(my.remind.map(r=>r[0]+'|'+r[1]));
 let h='';for(let i=i0;i<i1;i++){const c=tvRows[i];h+=`<div class="tvr" style="top:${40+i*RH}px"><button class="tvc" data-tc="${esc(c.id)}"><span>${num(c)}</span><b>${esc(c.n)}</b></button>${tvData[c.id].map(p=>{const x=Math.max(0,(p[0]-a)*PX),w=Math.min(1440*PX,(p[0]+p[1]-a)*PX)-x;return w<2?'':`<button class="sh${p[0]<=n&&n<p[0]+p[1]?' on':''}${rem.has(c.id+'|'+p[0])?' rem':''}" data-sh="${esc(c.id)}|${p[0]}" style="left:${x}px;width:${w}px"><b>${esc(p[2])}</b><span>${clockOf(p[0])}${p[3]?' · '+esc(p[3]):''}</span></button>`}).join('')}</div>`}
 box.innerHTML=h}
$('tvg').addEventListener('scroll',()=>{if(!tvPaint.f)tvPaint.f=requestAnimationFrame(()=>{tvPaint.f=0;tvPaint()})},{passive:true});
$('tvd').onclick=e=>{const b=e.target.closest('[data-d]');if(b){tvDay=+b.dataset.d;tvView()}};
$('tvw').onclick=async()=>{const idx=await gIndex();if(!idx)return;sheet('Channels',tvChoices(idx).map(([k,n])=>[n,k=='dial'?'':`${idx.cover[k][0]} with listings`,k==tvWho,k]),k=>{tvWho=k;tvView()})};
$('tvin').onclick=e=>{const t=e.target.closest('[data-tc]');if(t){const c=by.get(t.dataset.tc);list=Object.assign([...tvRows],{key:'tv'});shelfList='list';return play(c)}
 const s=e.target.closest('[data-sh]');if(s){const[id,st]=s.dataset.sh.split('|'),p=tvData[id]?.find(x=>x[0]==+st);if(p)info(by.get(id),p)}};

// ---- a show: details, watch, remind ----
async function info(c,p){
 const n=nowM(),on=p[0]<=n&&n<p[0]+p[1],soon=p[0]>n,set=()=>my.remind.some(r=>r[0]==c.id&&r[1]==p[0]);
 $('sht').textContent=p[2];
 const draw=d=>{$('shb').innerHTML=`<div class="si"><p class="sw">${esc(c.n)} · ${dayName(p[0])}, ${clockOf(p[0])} to ${clockOf(p[0]+p[1])}${on?' · <b>On now</b>':''}</p>${p[3]||p[4]?`<p class="sk">${esc([p[3],p[4]].filter(Boolean).join(' · '))}</p>`:''}<p class="sd">${d===null?'':esc(d||'No description from the broadcaster.')}</p>
  <div class="sa">${on||!soon?`<button class="btn hot" id="siw">${ic('play')}${on?'Watch now':'Watch channel'}</button>`:`<button class="btn hot" id="sir" aria-pressed="${set()}">${ic('bell')}${set()?'Reminder set':'Remind me'}</button><button class="btn" id="siw">Watch channel</button>`}</div></div>`;
  $('siw').onclick=()=>{$('sheet').close();play(c)};if($('sir'))$('sir').onclick=()=>{remind(c,p);draw(d)}};
 $('shb').onclick=null;draw(null);$('sheet').showModal();
 const f=p[5]?await gFile(p[5],c.c,bucket(c.id)):null;if($('sheet').open&&$('sht').textContent==p[2])draw(f?.ch[c.id]?.[p[6]]??'')}

// Reminders go off while channelhop is open in this browser; the Android app also reminds when it's closed
my.remind=(my.remind||[]).filter(r=>r[1]+(r[3]||60)>nowM());
function remind(c,p){const i=my.remind.findIndex(r=>r[0]==c.id&&r[1]==p[0]);if(i>=0)my.remind.splice(i,1);else{my.remind.push([c.id,p[0],p[2],p[1]]);if(window.Notification?.permission=='default')Notification.requestPermission().catch(()=>{})}keep();if(view=='tvguide')tvPaint()}
function ring(){const n=nowM();for(const r of my.remind){if(r[4]||n<r[1]-2)continue;r[4]=1;const c=by.get(r[0]);if(!c)continue;
  try{if(window.Notification?.permission=='granted'&&document.hidden){const x=new Notification(r[2],{body:`Starting now on ${c.n}`,tag:r[0]+r[1]});x.onclick=()=>{focus();play(c);x.close()}}}catch{}
  const g=$('ping');g.innerHTML=`<p><b>${esc(r[2])}</b> is starting on ${esc(c.n)}</p><button class="btn hot" id="pgw">Watch</button><button class="ic" id="pgx" aria-label="Close">${ic('x')}</button>`;g.hidden=false;$('pgw').onclick=()=>{g.hidden=true;play(c)};$('pgx').onclick=()=>g.hidden=true}
 const k=my.remind.length;my.remind=my.remind.filter(r=>r[1]+(r[3]||60)>n);if(k!=my.remind.length||my.remind.some(r=>r[4]))keep()}
setInterval(ring,2e4);

// ---- find a show by name, across the guide for your channels ----
async function findShows(q,ccs,limit=60){const idx=await gIndex();if(!idx)return[];const w=norm(q).split(/\s+/).filter(Boolean),n=nowM(),o=[];
 const files=await Promise.all(idx.days.flatMap(d=>ccs.filter(cc=>idx.cover[cc]).map(cc=>gFile(d,cc).then(f=>[d,f]))));const seen=new Set;
 for(const[d,f]of files)for(const[id,l]of Object.entries(f.ch)){const c=by.get(id);if(!c||!alive(c))continue;l.forEach((p,i)=>{const k=id+p[0];if(p[0]+p[1]<n||seen.has(k))return;const t=norm(p[2]+' '+(p[3]||''));if(w.every(x=>t.includes(x))){seen.add(k);o.push([c,full(p,d,i)])}})}
 return o.sort((a,b)=>a[1][0]-b[1][0]).slice(0,limit)}
const showRow=([c,p])=>`<button class="shr" data-sr="${esc(c.id)}|${p[0]}"><time>${dayName(p[0])}<br>${clockOf(p[0])}</time><span><b>${esc(p[2])}</b><small>${esc(c.n)}${p[3]?' · '+esc(p[3]):''}</small></span>${p[0]<=nowM()?'<i>On now</i>':''}</button>`;
let found1=[];
const myLands=()=>[...new Set([homeland,...dials().map(c=>c.c),...my.recent.map(i=>by.get(i)?.c)].filter(Boolean))];
async function tvFind(){const q=$('tvq').value.trim();if(q.length<2){$('tvf').hidden=true;$('tvg').hidden=false;return tvGrid()}
 const me=++tvFind.n,ccs=tvWho=='dial'?myLands():[tvWho],r=await findShows(q,ccs);if(me!=tvFind.n)return;found1=r;$('tvg').hidden=true;$('tvf').hidden=false;$('tvn').hidden=true;
 $('tvf').innerHTML=r.length?`<h2>${r.length} ${r.length==1?'show':'shows'}</h2>${r.map(showRow).join('')}`:`<p class="none">No show called “${esc(q)}” in the guide for ${esc($('tvw').textContent)} over the next days.</p>`}
tvFind.n=0;$('tvq').oninput=()=>{clearTimeout(tvFind.t);tvFind.t=setTimeout(tvFind,250)};
document.addEventListener('click',e=>{const t=e.target.closest('[data-sr]');if(!t)return;const[id,st]=t.dataset.sr.split('|'),x=found1.find(([c,p])=>c.id==id&&p[0]==+st);if(x)info(...x)});

// ---- audio only: the sound, and the smallest stream there is ----
function earOnly(){if(!hls?.levels?.length)return;const on=!!my.audio;$('stage').classList.toggle('ear',on);
 if(on){const a=hls.levels.findIndex(l=>l.audioCodec&&!l.videoCodec&&!/avc|hvc|hev|vp0|av01/.test(l.codecSet||''));const i=a>=0?a:hls.levels.reduce((b,l,k)=>l.bitrate<hls.levels[b].bitrate?k:b,0);hls.autoLevelCapping=i;hls.currentLevel=i}
 else{hls.autoLevelCapping=-1;hls.currentLevel=-1}}
const earMark=()=>{$('aud').setAttribute('aria-pressed',!!my.audio);$('stage').classList.toggle('ear',!!my.audio&&!$('player').classList.contains('tube'))};
$('aud').onclick=()=>{my.audio=!my.audio;keep();earMark();if(isYT(cur?.s[tune.i])&&my.audio){$('osd').textContent='YouTube channels play with the picture';$('osd').classList.add('on');setTimeout(()=>$('osd').classList.remove('on'),2600)}else earOnly()};

// ---- multi-view: up to four channels at once, one of them heard ----
let mv=[],mvEar=0;const mvPlayers=[];
const mvCan=c=>c&&c.s.some(s=>!isYT(s));
function mvShow(){if(cur)off();const g=$('mvg');g.dataset.n=Math.max(2,mv.length+(mv.length<4));
 g.innerHTML=mv.map((id,i)=>{const c=by.get(id);return`<div class="mvt${i==mvEar?' ear':''}" data-mi="${i}"><span class="pic">${ident(c,esc)}</span><video playsinline muted></video><p>${esc(c.n)}</p><button class="ic mvx" data-mx="${i}" aria-label="Remove ${esc(c.n)}">${ic('x')}</button></div>`}).join('')+(mv.length<4?`<button class="mvt add" id="mva">${ic('plus')}<span>Add a channel</span></button>`:'');
 mvStop(true);mv.forEach((id,i)=>mvPlay(by.get(id),g.querySelector(`[data-mi="${i}"] video`),i));if($('mva'))$('mva').onclick=mvAdd}
async function mvPlay(c,v,i){try{await lib()}catch{}const s=c.s.filter(s=>!isYT(s));let k=0;
 const go=()=>{if(k>=s.length){v.closest('.mvt')?.classList.add('dead');return}const u=s[k++][0];
  if(window.Hls?.isSupported()&&!/\.(mp4|webm)(\?|$)/.test(u)){const h=new Hls({capLevelToPlayerSize:true,maxBufferLength:12,manifestLoadingMaxRetry:0});mvPlayers[i]?.destroy?.();mvPlayers[i]=h;h.on(Hls.Events.ERROR,(_,d)=>{if(d.fatal){h.destroy();go()}});h.on(Hls.Events.MANIFEST_PARSED,()=>v.play().catch(()=>{}));h.loadSource(u);h.attachMedia(v)}
  else{v.onerror=go;v.src=u;v.play().catch(()=>{})}};
 v.muted=i!=mvEar;v.onplaying=()=>v.closest('.mvt')?.classList.add('live');go()}
function mvStop(keep){mvPlayers.forEach(h=>h?.destroy?.());mvPlayers.length=0;document.querySelectorAll('#mvg video').forEach(v=>{v.removeAttribute('src');v.load()});if(!keep)$('mvg').innerHTML=''}
function mvAdd(){const seen=new Set,o=[];for(const c of[cur,...my.recent.map(i=>by.get(i)),...dials(),...starters()])if(c&&mvCan(c)&&alive(c)&&!mv.includes(c.id)&&!seen.has(c.id)){seen.add(c.id);o.push(c)}
 sheet('Add a channel',o.slice(0,30).map(c=>[c.n,sub(c),false,c.id]),id=>{mv.push(id);mvShow()})}
$('mvg').onclick=e=>{const x=e.target.closest('[data-mx]');if(x){mv.splice(+x.dataset.mx,1);mvEar=Math.min(mvEar,Math.max(0,mv.length-1));return mvShow()}
 const t=e.target.closest('[data-mi]');if(t){mvEar=+t.dataset.mi;document.querySelectorAll('#mvg .mvt').forEach((m,i)=>{m.classList.toggle('ear',i==mvEar);const v=m.querySelector('video');if(v)v.muted=i!=mvEar})}};
$('mvx').onclick=()=>{const c=by.get(mv[mvEar]);mvStop();location.hash='live';if(c)setTimeout(()=>play(c),0)};
$('mvb').onclick=()=>{if(cur&&mvCan(cur)&&!mv.includes(cur.id)){if(mv.length>=4)mv.shift();mv.push(cur.id);mvEar=mv.length-1}location.hash='multi'};

// ---- kids mode: only kids' channels, until a 4-digit PIN turns it off ----
const hash=async p=>{try{const b=await crypto.subtle.digest('SHA-256',new TextEncoder().encode('channelhop:'+p));return[...new Uint8Array(b)].map(x=>x.toString(16).padStart(2,'0')).join('')}catch{let h=7;for(const ch of'channelhop:'+p)h=(h*31+ch.charCodeAt())|0;return'x'+h}};
function askPin(title,say){return new Promise(ok=>{const d=$('pind');$('pint').textContent=title;$('pinp').textContent=say;$('pine').textContent='';$('pinv').value='';d.onclose=()=>ok(d.returnValue=='ok'?$('pinv').value:null);d.returnValue='';d.showModal();$('pinv').focus()})}
async function kidsFlip(){
 if(!kidsOn()){const a=await askPin('Choose a PIN','Four digits. You’ll need them to turn kids mode off.');if(!a||!/^\d{4}$/.test(a))return;const b=await askPin('Type it again','The same four digits.');if(b!==a){$('kidp').textContent='The two PINs didn’t match, so kids mode is still off.';return}
  my.kids={on:true,pin:await hash(a)};}
 else{const a=await askPin('Turn off kids mode','Type the PIN.');if(a==null)return;if(await hash(a)!=my.kids.pin){$('pine').textContent='';$('kidp').textContent='That PIN didn’t match, so kids mode stays on.';return}my.kids={on:false}}
 keep();kidsMark();if(cur&&!alive(cur))off();route()}
function kidsMark(){$('kid').hidden=!kidsOn();$('kidb').textContent=kidsOn()?'Turn off kids mode':'Turn on kids mode';B.classList.toggle('kids',kidsOn())}
$('kidb').onclick=kidsFlip;
const remSay=()=>{$('remp').textContent=(my.remind.length?`${many1(my.remind.length,'reminder')} set. `:'Open a show in the TV guide and choose Remind me. ')+'A reminder shows while channelhop is open in this browser. The Android app reminds you even when it’s closed.'};$('kid').onclick=()=>location.hash='mine';

const get=async n=>{const i=$('data-'+n);return i?JSON.parse(i.textContent):(await fetch(n+'.json')).json()};
(async()=>{
 let d;try{[d,world]=await Promise.all([get('channels'),get('world')])}catch{$('when').textContent='The channel list did not load. Check the connection and reload the page.';return}
 head=d[0];all=[...d.slice(1),...my.own];
 all.forEach(c=>by.set(c.id,c));tick();
 // Channel numbers: 1 to 99 are your presets, then each genre starts at the next free hundred
 let base=100;GENRES.forEach(g=>{let n=base;all.filter(c=>c.g[0]==g).sort((a,b)=>local(a)-local(b)||a.n.localeCompare(b.n)).forEach(c=>c.no=++n);base+=100*(Math.floor((n-base)/100)+1)});
 // Neighbouring cards never share a colour
 START.forEach((i,n)=>{const c=by.get(i);if(c)c.pi=n});GENRES.forEach(g=>{const m={},o=[...new Set(spread(all.filter(c=>c.g[0]==g)).map(c=>c.c))];all.filter(c=>c.g[0]==g&&c.pi===undefined).sort((a,b)=>local(a)-local(b)).forEach(c=>{m[c.c]=(m[c.c]??-1)+1;c.pi=m[c.c]+Math.max(0,o.indexOf(c.c))})});
 const z=Intl.DateTimeFormat().resolvedOptions().timeZone.replace('Calcutta','Kolkata');homeland=all.find(c=>c.z==z&&!c.own)?.c||'';
 const at=()=>{const s=TOUR.filter(t=>by.get(t[0])).map(t=>[...t,Globe.dusk(t[2],t[3])?.to??24]);tour=s.filter(t=>alive(by.get(t[0]))).sort((a,b)=>(a[4]>23.2?a[4]-24:a[4])-(b[4]>23.2?b[4]-24:b[4]))};at();
 try{const n=count(c=>[c.z]);globe=new Globe($('earth'),{land:world.land,lights:[...Object.entries(world.zones).map(([z,p])=>[...p,n[z]||1]),...TOUR.map(t=>[t[2],t[3],6])]});if(!globe.g)globe=null}catch(e){console.warn(e);globe=null}
 if(globe){globe.sun=Globe.sun().v;globe.onframe=wire;const t=tour[0];globe.lat=aim(t)[0]+10;globe.lon=aim(t)[1]-50}
 {const ok=x=>x&&x.id&&x.n&&Array.isArray(x.l)&&x.l.some(l=>VLANGS.includes(l));Promise.all([get('series').catch(()=>[]),get('shorts').catch(()=>[])]).then(([a,b])=>{SER=(Array.isArray(a)?a:[]).filter(x=>ok(x)&&/^PL[\w-]{16,40}$/.test(x.list||''));SHO=(Array.isArray(b)?b:[]).filter(x=>ok(x)&&/^[\w-]{11}$/.test(x.v||''));if(view=='shows'){const m=location.hash.match(/^#(shows|shorts|series|short)(?:-(.+))?$/);show(m?.[1],m?.[2])}})}
 kidsMark();route();if(view=='home'&&globe&&!still)hero(0,2200);if(document.fonts)document.fonts.ready.then(wire);
 // Listings come separately, as the channels can play without them
 get('guide').then(g=>{if(!g?.ch)return;G=g.ch;gAt=g.at;if(view=='live')guide();if(cur)listing(cur)}).catch(()=>{});
 setInterval(()=>{tick();listing(cur);if(globe)globe.sun=Globe.sun().v;if(view=='home'&&globe){$('when').textContent=skyline(tour[stop]);globe.draw()}},6e4)
})();
}
