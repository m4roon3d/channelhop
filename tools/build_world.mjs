// Makes world.json: land outlines for the globe, city positions for the lights,
// and each language's name in its own script. Run once; re-run if channels gain
// a new time zone or language.
//   npm i world-atlas@2 topojson-client@3 topojson-simplify@3
//   node tools/build_world.mjs channels.json world.json
import fs from 'node:fs';import {createRequire} from 'node:module';
const need=createRequire(process.cwd()+'/x.js'),topo=need('topojson-client'),simp=need('topojson-simplify');
const [,,src,out]=process.argv,chs=JSON.parse(fs.readFileSync(src,'utf8'));
let w=simp.presimplify(JSON.parse(fs.readFileSync(need.resolve('world-atlas/land-50m.json'),'utf8')));
w=simp.simplify(w,.12);
const land=[];
for(const f of topo.feature(w,w.objects.land).features)for(const poly of f.geometry.type=='Polygon'?[f.geometry.coordinates]:f.geometry.coordinates)for(const ring of poly){
  if(ring.length<5)continue;const r=ring.map(([x,y])=>[Math.round(x*20),Math.round(y*20)]);let [a,b]=r[0];const o=[a,b];
  for(const [x,y] of r.slice(1)){if(x==a&&y==b)continue;o.push(x-a,y-b);a=x;b=y}if(o.length>8)land.push(o)}
const zone={};for(const l of fs.readFileSync('/usr/share/zoneinfo/zone.tab','utf8').split('\n')){if(!l||l[0]=='#')continue;const [,p,z]=l.split('\t'),m=p.match(/([+-])(\d{2})(\d{2})(?:\d{2})?([+-])(\d{3})(\d{2})/);zone[z]=[+(m[1]+(+m[2]+m[3]/60).toFixed(1)),+(m[4]+(+m[5]+m[6]/60).toFixed(1))]}
const zones={};for(const c of chs.slice(1))if(zone[c.z])zones[c.z]=zone[c.z];else console.log('no position for',c.z);
const native={};for(const l of new Set(chs.slice(1).flatMap(c=>c.l)))try{const t=Intl.getCanonicalLocales(l)[0],n=new Intl.DisplayNames([t],{type:'language',fallback:'none'}).of(t);const e=new Intl.DisplayNames(['en'],{type:'language',fallback:'none'}).of(t);if(n&&(n!==e||t=='en'))native[l]=[n,t]}catch{}
fs.writeFileSync(out,JSON.stringify({zones,native,land}));console.log(land.length,'rings',Object.keys(zones).length,'zones',Object.keys(native).length,'native names',fs.statSync(out).size,'bytes');
