// The globe: one shaded sphere, lit by where the sun really is.
class Globe{
 constructor(cv,world){
  this.cv=cv;this.lon=0;this.lat=0;this.sun=[0,0,1];this.c=[.5,.5];this.R=200;this.busy=false;this.onframe=()=>{};
  const g=this.g=cv.getContext('webgl',{alpha:true,antialias:false,premultipliedAlpha:true});
  if(!g)return;
  const sh=(t,s)=>{const o=g.createShader(t);g.shaderSource(o,s);g.compileShader(o);if(!g.getShaderParameter(o,g.COMPILE_STATUS))throw g.getShaderInfoLog(o);g.attachShader(p,o)},p=g.createProgram();
  sh(g.VERTEX_SHADER,'attribute vec2 a;void main(){gl_Position=vec4(a,0.,1.);}');
  sh(g.FRAGMENT_SHADER,`precision highp float;uniform vec2 c;uniform float R;uniform vec2 v;uniform vec3 S;uniform sampler2D T;
vec3 world(vec3 p){float a=cos(v.y),b=sin(v.y);p=vec3(p.x,p.y*a+p.z*b,p.z*a-p.y*b);a=cos(v.x);b=sin(v.x);return vec3(p.x*a+p.z*b,p.y,p.z*a-p.x*b);}
float hash(vec2 p){return fract(sin(dot(p,vec2(12.9898,78.233)))*43758.5453);}
void main(){vec2 p=(gl_FragCoord.xy-c)/R;float r=length(p);
 vec3 rim=normalize(vec3(p,.02)),W=world(rim);float ds=dot(W,S);
 // air around the edge, blue by day and peach at dusk
 float lit=smoothstep(-.35,.35,ds),dk=exp(-pow(ds/.28,2.));
 vec3 air=mix(vec3(.10,.17,.46),vec3(.36,.68,1.),lit);air=mix(air,vec3(1.,.55,.50),dk*.8);
 float halo=exp(-max(r-1.,0.)*13.)*.62*(.25+.9*max(lit,dk*.9));
 vec4 o=vec4(air*halo,halo*.0);
 float edge=smoothstep(1.+1.2/R,1.-1.2/R,r);
 if(edge>0.){vec3 n=vec3(p,sqrt(max(0.,1.-r*r))),w=world(n);
  vec2 uv=vec2(atan(w.x,w.z)/6.2831853+.5,.5-asin(clamp(w.y,-1.,1.))/3.14159265);vec3 t=texture2D(T,uv).rgb;
  float d=dot(w,S),land=smoothstep(.38,.62,t.r);
  vec3 sea=mix(vec3(.07,.30,.72),vec3(.14,.52,.90),n.z)+t.g*vec3(.10,.20,.10);
  vec3 dry=mix(vec3(.93,.70,.55),vec3(1.,.90,.76),smoothstep(-.1,.9,d));
  vec3 D=mix(sea,dry,land)*(.80+.26*max(d,0.));
  vec3 N=mix(vec3(.035,.07,.21)+t.g*vec3(.01,.02,.05),vec3(.10,.17,.42),land);
  // day, then peach, then rose, then night
  vec3 A=mix(vec3(.96,.62,.60),vec3(1.,.76,.60),land),C=mix(vec3(.50,.20,.46),vec3(.80,.33,.46),land);
  float day=smoothstep(-.02,.30,d);
  vec3 col=mix(N,C,smoothstep(-.20,-.05,d));col=mix(col,A,smoothstep(-.09,.07,d));col=mix(col,D,day);
  col+=vec3(1.,.80,.52)*t.b*(1.-day)*1.5;
  float f=pow(1.-n.z,3.);col=mix(col,air*1.05,f*.75*(.3+.7*max(lit,dk)));
  col+=(hash(gl_FragCoord.xy)-.5)*.012;
  o=mix(o,vec4(col,1.),edge);}
 gl_FragColor=o;}`);
  g.linkProgram(p);g.useProgram(p);g.bindBuffer(g.ARRAY_BUFFER,g.createBuffer());g.bufferData(g.ARRAY_BUFFER,new Float32Array([-1,-1,3,-1,-1,3]),g.STATIC_DRAW);
  g.enableVertexAttribArray(0);g.bindAttribLocation(p,0,'a');const a=g.getAttribLocation(p,'a');g.enableVertexAttribArray(a);g.vertexAttribPointer(a,2,g.FLOAT,false,0,0);
  this.u={};for(const k of'cRvST')this.u[k]=g.getUniformLocation(p,k);
  this.paint(world);
 }
 // Red is land, green is shallow water, blue is city light
 paint({land,lights}){
  const g=this.g,W=Math.min(4096,g.getParameter(g.MAX_TEXTURE_SIZE)),k=W/360,x=Object.assign(document.createElement('canvas'),{width:W,height:W/2}).getContext('2d');
  x.fillStyle='#000';x.fillRect(0,0,W,W/2);const P=new Path2D;
  // Outlines that cross the date line are unrolled and drawn on both sides; Antarctica is closed at the pole
  for(const r of land){const q=[];let a=0,b=0;for(let i=0;i<r.length;i+=2){let d=r[i];if(i)d=((d+3600)%7200+7200)%7200-3600;a+=d;b+=r[i+1];q.push([a/20+180,90-b/20])}
   if(Math.abs(q.at(-1)[0]-q[0][0])>300){const e=b<0?180:0;q.push([q.at(-1)[0],e],[q[0][0],e])}
   const lo=Math.min(...q.map(p=>p[0])),hi=Math.max(...q.map(p=>p[0]));for(const o of[-360,0,360]){if(hi+o<=0||lo+o>=360)continue;q.forEach((p,i)=>P[i?'lineTo':'moveTo']((p[0]+o)*k,p[1]*k));P.closePath()}}
  x.globalCompositeOperation='lighter';x.lineJoin='round';
  for(const [w,a] of[[34,.10],[22,.14],[12,.2],[6,.24]]){x.strokeStyle=`rgba(0,255,0,${a})`;x.lineWidth=w*W/4096;x.stroke(P)}
  x.fillStyle='#f00';x.fill(P,'evenodd');
  for(const [la,lo,n] of lights){const X=(lo+180)*k,Y=(90-la)*k,r=(5+3.4*Math.sqrt(Math.min(n,40)))*W/4096,q=x.createRadialGradient(X,Y,0,X,Y,r*2.6);q.addColorStop(0,'rgba(0,0,255,1)');q.addColorStop(.22,'rgba(0,0,255,.75)');q.addColorStop(.4,'rgba(0,0,255,.22)');q.addColorStop(1,'rgba(0,0,255,0)');x.fillStyle=q;x.fillRect(X-r*3,Y-r*3,r*6,r*6)}
  g.bindTexture(g.TEXTURE_2D,g.createTexture());g.texImage2D(g.TEXTURE_2D,0,g.RGB,g.RGB,g.UNSIGNED_BYTE,x.canvas);
  for(const [a,b] of[[g.TEXTURE_MIN_FILTER,g.LINEAR],[g.TEXTURE_MAG_FILTER,g.LINEAR],[g.TEXTURE_WRAP_S,g.CLAMP_TO_EDGE],[g.TEXTURE_WRAP_T,g.CLAMP_TO_EDGE]])g.texParameteri(g.TEXTURE_2D,a,b);
 }
 size(cx,cy,R){const d=Math.min(devicePixelRatio||1,2),w=this.cv.clientWidth,h=this.cv.clientHeight;this.d=d;this.w=w;this.h=h;this.c=[cx,cy];this.R=R;if(this.cv.width!=w*d||this.cv.height!=h*d){this.cv.width=w*d;this.cv.height=h*d}this.draw()}
 draw(){const g=this.g;if(!g||!this.w)return;const D=Math.PI/180;g.viewport(0,0,this.cv.width,this.cv.height);g.uniform2f(this.u.c,this.c[0]*this.d,(this.h-this.c[1])*this.d);g.uniform1f(this.u.R,this.R*this.d);g.uniform2f(this.u.v,this.lon*D,this.lat*D);g.uniform3f(this.u.S,...this.sun);g.drawArrays(g.TRIANGLES,0,3);this.onframe()}
 // Where a place is on screen, or null when it is round the back
 at(la,lo){const D=Math.PI/180,a=la*D,b=(lo-this.lon)*D,t=this.lat*D,x=Math.cos(a)*Math.sin(b),y0=Math.sin(a),z0=Math.cos(a)*Math.cos(b),y=y0*Math.cos(t)-z0*Math.sin(t),z=z0*Math.cos(t)+y0*Math.sin(t);return z<.05?null:[this.c[0]+x*this.R,this.c[1]-y*this.R]}
 fly(la,lo,ms=1500){cancelAnimationFrame(this.f);const a=this.lat,b=this.lon,dl=((lo-b+540)%360+360)%360-180,t0=performance.now();if(!ms){this.lat=la;this.lon=lo;return this.draw()}
  const go=t=>{const k=Math.min(1,(t-t0)/ms),e=k<.5?4*k*k*k:1-(-2*k+2)**3/2;this.lat=a+(la-a)*e;this.lon=b+dl*e;this.draw();if(k<1)this.f=requestAnimationFrame(go)};this.f=requestAnimationFrame(go)}
 // Sun direction for a moment in time, good to about half a degree
 static sun(t=Date.now()){const D=Math.PI/180,n=t/864e5-10957.5,L=(280.46+.9856474*n)*D,G=(357.528+.9856003*n)*D,l=L+(1.915*Math.sin(G)+.02*Math.sin(2*G))*D,e=23.439*D,dec=Math.asin(Math.sin(e)*Math.sin(l)),ra=Math.atan2(Math.cos(e)*Math.sin(l),Math.cos(l)),gm=(18.697374558+24.06570982441908*n)*15*D,lon=ra-gm;return{dec,lon,v:[Math.cos(dec)*Math.sin(lon),Math.sin(dec),Math.cos(dec)*Math.cos(lon)]}}
 // Hours until sunset (negative: hours since), null in polar day or night
 static dusk(la,lo,t=Date.now()){const D=Math.PI/180,s=Globe.sun(t),x=(Math.sin(-.833*D)-Math.sin(la*D)*Math.sin(s.dec))/(Math.cos(la*D)*Math.cos(s.dec));if(Math.abs(x)>1)return null;const H=Math.acos(x)/D;let h=((lo-s.lon/D)%360+540)%360-180;let to=(H-h)/15;return{to:((to%24)+24)%24,night:h>H||h<-H,since:((-to%24)+24)%24}}
}
