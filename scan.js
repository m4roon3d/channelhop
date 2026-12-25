// Channel scan: asks every station for its picture from this device, the way a new TV tunes itself.
const Scan={
 DAYS:14,
 async get(u,part){if(!u.startsWith('https:'))throw 0;const r=await fetch(u,{signal:AbortSignal.timeout(7500),credentials:'omit'});if(!r.ok)throw r.status;
  if(part){const d=r.body.getReader(),x=await d.read();d.cancel().catch(()=>{});if(!x.value?.length)throw 0;return}return{text:await r.text(),url:r.url||u}},
 // True when the stream opens here. Streams the nightly test already followed to the video only need their playlists checked.
 async plays(s){
  let{text,url}=await Scan.get(s[0]);if(!text.slice(0,3000).includes('#EXTM3U'))throw 0;
  if(text.includes('#EXT-X-STREAM-INF')){const l=text.split(/\r?\n/).map(x=>x.trim()).filter(Boolean),o=[];
   l.forEach((a,i)=>{const b=l[i+1];if(a.startsWith('#EXT-X-STREAM-INF')&&b&&b[0]!='#')o.push([+(a.match(/[:,]BANDWIDTH=(\d+)/)||[0,0])[1],b,(a.match(/CODECS="([^"]+)"/)||[])[1]])});
   const ok=o.filter(x=>!x[2]||!window.MediaSource||MediaSource.isTypeSupported(`video/mp4; codecs="${x[2]}"`)).sort((a,b)=>a[0]-b[0])[0];if(!ok)throw 0;
   ({text,url}=await Scan.get(new URL(ok[1],url).href))}
  const piece=text.split(/\r?\n/).map(x=>x.trim()).filter(x=>x&&x[0]!='#').pop();if(!piece)throw 0;const p=new URL(piece,url).href;if(!p.startsWith('https:'))throw 0;
  if(s[3]!==1)await Scan.get(p,true);return true},
 async run(channels,{step,signal}){
  const todo=channels.map(c=>[c,c.s.filter(s=>!s[0].startsWith('yt:')&&s[3]!==4).sort((a,b)=>(b[3]===1)-(a[3]===1))]).filter(x=>x[1].length),ok={},no=[];let i=0,n=0;
  // Mix strong and weak candidates so progress feels even
  todo.sort((a,b)=>(a[0].id.length*7+a[0].id.charCodeAt(1))%97-(b[0].id.length*7+b[0].id.charCodeAt(1))%97);
  const work=async()=>{while(i<todo.length&&!signal.aborted){const[c,ss]=todo[i++];let hit='';for(const s of ss){if(signal.aborted)return;try{await Scan.plays(s);hit=s[0];break}catch{}}
   if(signal.aborted)return;hit?ok[c.id]=hit:no.push(c.id);step(++n,todo.length,hit?c:null,Object.keys(ok).length)}};
  await Promise.all(Array.from({length:20},work));return signal.aborted?null:{at:Date.now(),ok,no}}
};
