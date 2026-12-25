// Plays a broadcaster's official YouTube live stream in YouTube's own player.
// "one" asks YouTube for the channel's live stream, which only works when there is exactly one.
// "list" opens the channel's live playlist, newest first, and steps to the first stream that is live.
const Tube={
 api:()=>window.YT?.Player?Promise.resolve():Tube.p??=new Promise((ok,no)=>{window.onYouTubeIframeAPIReady=ok;const s=document.createElement('script');s.src='https://www.youtube.com/iframe_api';s.onerror=()=>{Tube.p=null;no()};document.head.append(s)}),
 flat:s=>(s||'').toLowerCase().replace(/[^a-z0-9]/g,''),
 // host: element to fill. who: text the channel's name must contain. needPlay: wait for moving pictures.
 open(host,{id,who,first='list'},{muted=false,needPlay=false,full=true,live,fail}){
  let p=null,mode='',step=0,over=false,shown=false,skipped='',seen='',blocked=false,wrong=false,grace=0;const tried=new Set;
  const stop=()=>{over=true;clearTimeout(limit);clearTimeout(grace);try{p?.destroy()}catch{}host.innerHTML=''};
  const lose=()=>{if(over)return;stop();fail({seen,blocked,wrong})};
  const limit=setTimeout(()=>shown||lose(),24000);
  const other=()=>{clearTimeout(grace);const m=['one','list'].find(m=>!tried.has(m));m?start(m):lose()};
  const next=()=>{if(over)return;clearTimeout(grace);grace=0;shown=false;let v={};try{v=p.getVideoData()||{}}catch{}if(v.video_id&&v.video_id==skipped)return;skipped=v.video_id||'';if(mode=='list'&&v.author&&step++<14)p.nextVideo();else other()};
  const show=v=>{if(over||shown)return;shown=true;clearTimeout(limit);live(v)};
  const look=state=>{if(over||shown)return;let v={};try{v=p.getVideoData()||{}}catch{}if(!v.author||v.video_id==skipped)return;seen=v.author;
   if(who&&!Tube.flat(v.author).includes(who)){wrong=true;return other()}if(!v.isLive)return next();
   if(state==1)return show(v);if(!needPlay&&!grace)grace=setTimeout(()=>show(v),1500)};
  const start=m=>{tried.add(m);mode=m;step=0;skipped='';grace=0;try{p?.destroy()}catch{}host.innerHTML='';const d=document.createElement('div');host.append(d);
   const o={width:'100%',height:'100%',playerVars:{autoplay:1,playsinline:1,rel:0,mute:muted?1:0,fs:full?1:0,origin:location.origin},events:{onReady:()=>look(),onStateChange:e=>look(e.data),// Only a live stream from the right channel that refuses to play counts as blocked
    onError:e=>{let v={};try{v=p.getVideoData()||{}}catch{}if(v.author)seen=v.author;if(v.isLive&&Tube.flat(v.author).includes(who||'')&&(e.data==101||e.data==150))blocked=true;next()}}};
   if(m=='one'){o.videoId='live_stream';o.playerVars.channel=id}else{o.playerVars.listType='playlist';o.playerVars.list='UULV'+id.slice(2)}
   p=new YT.Player(d,o)};
  start(first);return{stop,pause(){p?.pauseVideo?.()},toggleMute(){p?.isMuted?.()?p.unMute():p?.mute?.()}}}
};
