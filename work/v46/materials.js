// Self-contained painter runs in a local worker. Game state remains on the main thread.
function materialPainter(port,Surface){
'use strict';
port=port||self;Surface=Surface||OffscreenCanvas;
const {sin,cos,floor,abs,sqrt,min,max,PI}=Math,TAU=PI*2;
const sat=x=>x<0?0:x>1?1:x,lerp=(a,b,t)=>a+(b-a)*t;
let S,Q,W,N,off,ortho,isoZ,zbuf,land,banks,noiseData,seed,parcels,roads,buildings,bridges,forest,tileSize;
let bins=new Map(),objects=new Map(),routes=[],spans=[],atlas=[],shadows=[],leaves=[];
let depth,depthX,depthY,depthScale,depthStride;
function noise(x,y){
 let i=floor(x),j=floor(y),a=x-i,b=y-j;a*=a*(3-2*a);b*=b*(3-2*b);
 let u=i&255,v=(i+1)&255,h=(j&255)*256,k=((j+1)&255)*256;
 return lerp(lerp(noiseData[h+u],noiseData[h+v],a),lerp(noiseData[k+u],noiseData[k+v],a),b)
}
function point(x,y){
 if(ortho)return [x,y];
 let a=(x+off)*Q,b=(y+off)*Q,i=floor(a),j=floor(b),k=i+j*S;
 let z=lerp(lerp(zbuf[k],zbuf[k+1],a-i),lerp(zbuf[k+S],zbuf[k+S+1],a-i),b-j)||0;
 return [x-y,(x+y)*.5-z*isoZ]
}
function addItem(map,key,item){
 let v=map.get(key);if(!v)map.set(key,v=[]);v.push(item)
}
function setup(data){
 ({S,Q,W,N,off,ortho,isoZ,zbuf,land,banks,noiseData,seed,parcels,roads,buildings,bridges,forest,tileSize}=data);
 for(let f of parcels){
 let [x,y,c,s,a,b]=f,R=abs(c)*a+abs(s)*b+1,T=abs(s)*a+abs(c)*b+1;
 for(let u=floor((x-R)/20);u<=floor((x+R)/20);u++)
 for(let v=floor((y-T)/20);v<=floor((y+T)/20);v++)addItem(bins,u+v*512,f)
 }
 let put=t=>addItem(objects,floor(t.x/64)+floor(t.y/64)*512,t);
 for(let i=0;i<forest.length;i+=4){
 let [x,y]=point(forest[i],forest[i+1]);put({x,y,h:forest[i+2],t:forest[i+3],base:(forest[i]+forest[i+1])*.5})
 }
 // Connect neighbouring courtyards with dirt walks, painted underneath the roads.
 const lots=new Map();
 for(let b of buildings){
  const [x,y]=point(b.x,b.y),o={...b,x,y,base:(b.x+b.y)*.5,paths:[]};
  const i=floor(b.x/15),j=floor(b.y/15);
  const gate=point(b.x+(ortho?0:b.w*.5),b.y+(ortho?b.d*.5:b.d)+1.6);
  for(let a=i-1;a<=i+1;a++)for(let k=j-1;k<=j+1;k++){
   const list=lots.get(a+512*k);if(!list)continue;
   for(let l of list){
    const dx=abs(l.x-b.x),dy=abs(l.y-b.y);
    if(dx+dy<15&&min(dx,dy)<3.1)o.paths.push([gate,l.gate])
   }
  }
  addItem(lots,i+512*j,{...b,gate});put(o)
 }
 for(let b of bridges)spans.push(point(b.x,b.y));
 for(let r of roads){
 let pts=[];
 for(let i=1;i<r.a.length;i++){
 let [x,y]=r.a[i-1],[a,b]=r.a[i],n=Math.ceil(Math.hypot(a-x,b-y)/1.6);
 for(let j=0;j<n;j++)pts.push(point(lerp(x,a,j/n),lerp(y,b,j/n)))
 }
 pts.push(point(...r.a.at(-1)));routes.push({pts,m:r.main})
 }
 for(let i=0;i<28;i++){
 let tree=foliage(i),shadow=new Surface(96,96),g=shadow.getContext('2d');
 g.drawImage(tree,0,0,96,96);g.globalCompositeOperation='source-in';
 g.fillStyle='#10261bd1';g.fillRect(0,0,96,96);
 atlas.push(tree);shadows.push(shadow);
 leaves.push(tree.getContext('2d').getImageData(0,0,32,32).data)
 }
}
const crops=[[189,155,53],[107,147,50],[222,185,87],[138,119,50],[151,175,63],[156,112,48]];
function terrain(g,X,Y,L,scale){
 let image=g.createImageData(L,L),pixels=image.data,k=0,inc=1/scale;
 let grainScale=min(3,scale),rows=sat((scale-.55)*.8),detail=sat((scale-.8)*.35);
 for(let j=0;j<L;j++){
 let v=Y+(j+.5)*inc,previous=0,bin=-1,plots;
 for(let i=0;i<L;i++,k+=4){
 let u=X+(i+.5)*inc;
 let x=ortho?u:v+u*.5,y=ortho?v:v-u*.5;
 let lift=previous,ax,ay,id,z,dx,dy;
 for(let t=0;t<8;t++){
 let a=(x+lift+off)*Q,b=(y+lift+off)*Q,tx=floor(a),ty=floor(b);
 if(tx<1||ty<1||tx>=S-2||ty>=S-2){id=-1;break}
 ax=a-tx;ay=b-ty;id=tx+S*ty;
 let z0=zbuf[id],zx=zbuf[id+1]-z0,zy=zbuf[id+S]-z0,warp=zbuf[id+S+1]-z0-zx-zy;
 dx=(zx+ay*warp)*Q;dy=(zy+ax*warp)*Q;z=z0+ax*zx+ay*zy+ax*ay*warp;
 if(ortho||abs(z*isoZ-lift)<.018)break;
 lift+=(z*isoZ-lift)/max(.35,1-isoZ*(dx+dy))
 }
 if(id<0){previous=0;pixels[k]=25;pixels[k+1]=37;pixels[k+2]=39;pixels[k+3]=255;continue}
 x+=lift;y+=lift;previous=lift;
 if(depth&&!ortho)depth[k>>2]=max(0,lift*64+.5);
 let n=id+(ax>.5?1:0)+(ay>.5?S:0),t=land[n];
 let by=(y+off)*4,iy=floor(by),f=by-iy,p=iy*2;
 let river=lerp(banks[p],banks[p+2],f),width=lerp(banks[p+1],banks[p+3],f);
 let d=width?abs(x-river)-width:200;
 let fog=noise(x*.043+2,y*.043),fine=noise(x*.59,y*.59),clump=noise(x*.18+6,y*.18);
 let grains=(noiseData[(floor(x*grainScale*1.75+1321*y)*73^floor(y*grainScale*1.8)*11639)&65535]-.5);
 let grain=(fine-.5)*18+grains*19+(clump-.5)*19;
 let r,gc,b,shade=0;
 if(d<0){
 let edge=sat(1+d/5.2),surf=noise(u*.35+fog,v*2.3+clump*1.5);
 let ripple=noise(u*.87+clump,v*5.7+surf*2.3);
 let foam=sat(1+d/.44)*(.26+.74*fine);
 let shine=(surf-.5)*14+(ripple-.5)*13+max(0,ripple+surf-1.49)*146;
 let shoal=sat(1+d/12+clump*.17)*sat(.4+fog);
 r=14+edge*35+foam*193+shoal*24;gc=74+edge*98+foam*114+shoal*39;b=159+edge*46+foam*64-shoal*32;
 if(abs(d+1.9+.82*clump)<.14)shine+=30*fine;
 shade=shine*min(1,.27+scale*.44)+grains*5+fog*12+clump*6+(surf>.81&&ripple>.47?43:0)
 }else{
 let light=(dx*.8+dy*.46)*(108+62*sat(d/25));
 let meadow=noise(x/38+17,y/38)*.55+clump*.28+fine*.17;
 r=70+meadow*79;gc=118+meadow*68;b=39+meadow*27;
 shade=grain*.63+light+(fog-.5)*35+(noise(x*.085,y*.085)-.5)*15;
 let forestWeight=(land[id]===2?(1-ax)*(1-ay):0)+(land[id+1]===2?ax*(1-ay):0)+(land[id+S]===2?(1-ax)*ay:0)+(land[id+S+1]===2?ax*ay:0);
 let cover=t===3?1:0;
 if(z>7){
 let rock=sat((z-9.2)*.25+(clump-.5)*1.5+fine*.53);
 let fault=noise(x*.22+y*.12,y*.46-x*.2)*.6+noise(x*.52,y*.75)*.4;
 let ridge=abs((z*.71+fault*.8)%1-.5);
 let facet=abs(fault-.47)*77-9+max(0,.08-ridge)*-135;
 r=lerp(r,123+z*1.08,rock);gc=lerp(gc,115+z*1.03,rock);b=lerp(b,95+z*.92,rock);
 shade+=rock*(facet+(fog-.5)*17+grains*4+(ridge<.15?-12:2));
 }
 if(t!==2&&t!==3&&z<15&&d>2.4){
 let cell=floor(x/20)+floor(y/20)*512;if(bin!==cell){bin=cell;plots=bins.get(bin)}
 if(plots)for(let m=plots.length-1;m>=0;m--){
 let plot=plots[m],a=x-plot[0],q=y-plot[1],uu=a*plot[2]+q*plot[3],vv=q*plot[2]-a*plot[3];
 let edge=min(plot[4]-abs(uu),plot[5]-abs(vv))+(fine-.5)*.4;
 if(edge<0)continue;
 let crop=plot[6],color=crops[crop],mix=sat(edge*scale+.18)*sat((15-z)*.22);
 let row=(uu+plot[4]+.08*clump)*(.4+crop*.038);
 let furrow=abs(row-floor(row)-.5);
 let tram=abs((row+21)%4-2);
 let stripe=(furrow<.115?-14:furrow<.23?6:1)+(tram<.13?-15:0);
 let fieldTone=(edge<.54?-23:edge<1?7:0)+stripe*rows+(noise(uu*1.22,vv*.092)-.5)*17;
 if(detail>.05){
  const lane=abs(uu)-plot[4]*.58;
  if(abs(abs(lane)-.68)<.16)fieldTone-=detail*29;
  const bands=noise(uu*.34,vv*.06+crop);
  if(crop===1||crop===4){
   const stalks=abs((vv+plot[5])%1.65-.83);
   fieldTone+=detail*(furrow<.24&&stalks<.44?18:furrow>.33?-19:-6);
  }else if(crop===5){
   fieldTone+=detail*(bands*37-21+(grains>.31?19:0))
  }else fieldTone+=detail*((bands-.5)*22+(fine>.7?18:0));
  if(edge<.32)fieldTone-=detail*18;
 if(crop===0||crop===2)fieldTone+=detail*(abs(vv%3.05)<.32&&bands>.39?-12:5)
 }
 r=lerp(r,color[0]+fieldTone,mix);gc=lerp(gc,color[1]+fieldTone,mix);b=lerp(b,color[2]+fieldTone,mix);
 shade*=.78;break
 }}
 if(forestWeight>0){
 let m=sat(forestWeight*1.08+(fine-.5)*.5);
 r=lerp(r,32+meadow*47,m);gc=lerp(gc,75+meadow*47,m);b=lerp(b,36+meadow*18,m)
 }
 if(cover){
  let amount=sat((clump+.08)*1.54);
  r=lerp(r,153,amount);gc=lerp(gc,141,amount);b=lerp(b,115,amount);
  const seam=min(abs(x%3),abs(y%2.2));
  shade+=detail*(seam<.13?-19:seam<.26?7:0)+grains*7
 }
 if(d<5){
 let beach=sat((2.7+fine*1.4-d)*.74);
 r=lerp(r,215,beach);gc=lerp(gc,195,beach);b=lerp(b,151,beach);
 shade=shade*(1-.58*beach)+beach*(grains*29+(d<.4?25:0)-max(0,1-abs(d-1.2))*22)
 }
 shade+=detail*(noise(x*1.8,y*1.95)-.5)*13
 }
 pixels[k]=r+shade;pixels[k+1]=gc+shade;pixels[k+2]=b+shade*.89;pixels[k+3]=255
 }}
 g.putImageData(image,0,0)
}
function polygon(g,points,color){
 g.beginPath();for(let p of points)g.lineTo(p[0],p[1]);g.closePath();g.fillStyle=color;g.fill()
}
function dot(g,x,y,rx,ry,color){
 g.fillStyle=color;g.beginPath();g.ellipse(x,y,rx,ry,0,0,TAU);g.fill()
}
/*PIXEL_TERRAIN*/
// Cached tile details use stable world coordinates, including across tile boundaries.
function yards(g,x,y,w,scale){
 if(scale<.78)return;
 const walk=new Path2D();
 for(let i=floor((x-26)/64);i<=floor((x+w+26)/64);i++)for(let j=floor((y-26)/64);j<=floor((y+w+26)/64);j++){
  const batch=objects.get(i+j*512);if(!batch)continue;
  for(let item of batch)if(item.paths)for(let [a,b] of item.paths){walk.moveTo(...a);walk.lineTo(...b)}
 }
 g.lineCap='round';
 for(let [width,ink] of [[1.75,'#70583ba6'],[1.24,'#d5b779'],[.39,'#b39162']]){
  g.lineWidth=width;g.strokeStyle=ink;g.stroke(walk)
 }
 for(let a=floor((x-22)/64);a<=floor((x+w+22)/64);a++)for(let b=floor((y-22)/64);b<=floor((y+w+22)/64);b++){
  const list=objects.get(a+b*512);if(!list)continue;
  for(const o of list){
   if(!o.w||abs(o.x-x-w/2)>w/2+20||abs(o.y-y-w/2)>w/2+20)continue;
   const {t,d}=o,W=o.w;
   g.save();
   if(ortho)g.translate(o.x-W*.5,o.y-d*.5);else g.transform(1,.5,-1,.5,o.x,o.y);
   g.fillStyle=t>.75?'#7b786b':'#9e926f';g.fillRect(-.9,-1,W+2.2,d+3.1);
   g.fillStyle=t>.75?'#9f9a89':'#c0aa81';g.fillRect(-.7,-.8,W+1.8,d+2.55);
   g.fillStyle='#7f7056';g.fillRect(W*.44,d,1.16,3.65);
   g.fillStyle='#d5c69f';g.fillRect(W*.44+.15,d,.83,3.55);
   if(t>.75){
    for(let j=0;j<4;j++){
     g.fillStyle='#dbcb95';g.fillRect(.45+1.2*j,d+.22,.12,1.23)
    }
    g.fillStyle='#473829';g.fillRect(-.47,d+.22,1.44,.83);
    g.fillStyle='#b87b3d';g.fillRect(-.6,d+.12,1.33,.66)
   }else if(t<.53){
    for(let j=0;j<3;j++){
     g.fillStyle='#563b22';g.fillRect(.12,d+.15+.52*j,W*.38,.41);
     g.fillStyle=j===0?'#9fbb4e':'#49682e';g.fillRect(.14,d+.07+.52*j,W*.37,.28)
    }
    g.fillStyle='#524932';g.fillRect(-.95,-.89,.24,d+3.47);g.fillRect(-.91,d+2.33,W*.47,.22);
    g.fillStyle='#e5d6aa';g.fillRect(-1,-.96,.16,d+3.32);g.fillRect(-.91,d+2.19,W*.47,.19)
   }else{
    g.fillStyle='#343c25';g.fillRect(W-.91,d+.23,1.7,1.64);
    g.fillStyle='#718439';g.fillRect(W-1.06,d+.05,1.61,1.5)
   }
   g.restore()
  }
 }
}
function verge(g,x,y,w,scale){
 if(scale<1.24)return;
 for(const {pts,m} of routes){
  for(let i=2;i<pts.length-1;i+=2){
   const [u,v]=pts[i];
   if(u<x-11||v<y-11||u>x+w+11||v>y+w+11)continue;
   const dx=pts[i+1][0]-pts[i-1][0],dy=pts[i+1][1]-pts[i-1][1];
   const d=Math.hypot(dx,dy);if(d<.01)continue;
   const f=noiseData[(i*117+floor(pts[0][0])*177)&65535],side=f<.5?1:-1;
   g.save();g.transform(dx/d,dy/d,-dy/d,dx/d,u,v);
   for(const j of [-1,1]){
    g.fillStyle=m?'#171d272e':'#5c331866';g.fillRect(-1.5,j*(.49+m*.44),2.9,.19);
    g.fillStyle='#e8c69488';g.fillRect(f,j*(1.25+m*.94),.33+f,.23)
   }
   if(f>.8){g.fillStyle='#24262863';g.fillRect(-.78,.12,.86,.39);g.fillRect(-.22,.5,.27,.41)}
   if(m&&i%14===0){
    g.translate(0,side*(1.96+m*.97));g.fillStyle='#23201a';g.fillRect(-.28,-.28,.56,.56);
    if(!ortho)g.rotate(-Math.atan2(dy,dx));
    g.fillStyle='#e5ddc3';g.fillRect(-.2,-1.18,.4,1.13);
    g.fillStyle='#351f13';g.fillRect(-.2,-.87,.41,.43)
   }
   g.restore()
  }
 }
}
function grainStore(g,o){
 const {w,d,z}=o,a=w*.5,h=d*.5;
 polygon(g,[[-d,h],[w-d,a+h],[w-d,a+h-z],[-d,h-z]],'#934b31');
 polygon(g,[[w-d,a+h],[w,a],[w,a-z],[w-h,a+h*.5-z-1.7],[w-d,a+h-z]],'#703d2c');
 g.save();g.transform(1,.5,0,1,-d,h);
 for(let i=.35;i<w;i+=.65){g.fillStyle='#c1754c';g.fillRect(i,-z,.11,z)}
 g.fillStyle='#3b271e';g.fillRect(w*.21,-z*.85,w*.58,z*.85);
 g.fillStyle='#9e5832';g.fillRect(w*.23,-z*.78,w*.54,z*.78);
 g.strokeStyle='#e3c59b';g.lineWidth=.18;g.beginPath();
 g.moveTo(w*.23,-z*.79);g.lineTo(w*.77,0);g.moveTo(w*.23,0);g.lineTo(w*.77,-z*.79);g.stroke();g.restore();
 polygon(g,[[0,-z],[w+.35,a-z],[w-h+.25,a+h*.5-z-1.85],[-h,h*.5-z-1.85]],'#adb5af');
 polygon(g,[[-d-.48,h-z],[-h,h*.5-z-1.85],[w-h+.28,a+h*.5-z-1.85],[w-d+.3,a+h-z]],'#53626b');
 for(let i=0;i<w;i+=1){g.strokeStyle='#344043';g.lineWidth=.14;g.beginPath();g.moveTo(i-h,h*.5-z-1.85+i*.5);g.lineTo(i-d,h-z+i*.5);g.stroke()}
}

function roadbed(g,x,y,w,scale){
 let paths=[new Path2D(),new Path2D(),new Path2D()];
 for(let {pts,m} of routes){
 let path=paths[m],on=false;
 for(let i=0;i<pts.length;i++){
 let p=pts[i],X=p[0],Y=p[1];
 if(X<x-10||X>x+w+10||Y<y-10||Y>y+w+10){on=false;continue}
 if(!on)path.moveTo(X,Y);else path.lineTo(X,Y);on=true
 }}
 g.lineJoin=g.lineCap='round';
 function stroke(m,width,color,dash=[]){
 g.setLineDash(dash);g.lineWidth=width;g.strokeStyle=color;g.stroke(paths[m])
 }
 for(let m=0;m<3;m++)stroke(m,3.8+m*2,'#65513960');
 for(let m=0;m<3;m++){
 let d=2.2+m*1.87;
 stroke(m,d+1.5,'#54452d');stroke(m,d+.63,m?'#c9b58d':'#c9a064');
 stroke(m,d-.44,m?'#393a43':'#976a3d');stroke(m,d-1.12,m?'#61636a':'#c59551');
 if(m===2){stroke(m,3.96,'#333443');stroke(m,3.65,'#5c5f62')}
 if(m===2)stroke(m,.33,'#ffdc6c',[2.5,2.35]);
 }
 g.setLineDash([]);
 for(let [u,v] of spans){
 if(abs(u-x-w/2)>w/2+50||abs(v-y-w/2)>w/2+50)continue;
 g.save();g.translate(u,v);g.rotate(ortho?0:Math.atan(.5));let l=ortho?23:27;
 g.fillStyle='#102a3177';g.fillRect(-l+4,-2,2*l+4,11);
 g.fillStyle='#443d32';g.fillRect(-l,-5,2*l,11);
 g.fillStyle='#d9c9a8';g.fillRect(-l,-4.6,2*l,9);
 g.fillStyle='#a28d76';g.fillRect(-l,-3.7,2*l,7);
 g.fillStyle='#48464c';g.fillRect(-l,-3,2*l,6);
 g.fillStyle='#ede2af';g.fillRect(-l,-4.7,2*l,.7);g.fillRect(-l,3.7,2*l,.65);
 for(let i=-l;i<=l+.1;i+=l/10){g.fillStyle='#edcf88';g.fillRect(i,-.15,2,.36)}
 for(let i=-l;i<=l+.1;i+=l/6)for(let sign of [-1,1]){
 g.fillStyle='#483f38';g.fillRect(i-.7,sign*4-1,1.55,2.3);g.fillStyle=i%2?'#ffbe26':'#eee4bc';g.fillRect(i-.95,sign*4-1.4,1.55,1.6)
 }
 g.restore()
 }
}
function house(g,o){
 let {x,y,w,d,z,t}=o;
 let roof=t<.35?'#ab341f':t<.74?'#76332b':'#303856',lit=t<.35?'#ff8644':t<.74?'#c86743':'#598fac';
 g.save();g.translate(x,y);
 if(ortho){
 g.fillStyle=roof;g.fillRect(-w/2,-d/2,w,d);g.fillStyle=lit;g.fillRect(-w/2,-d/2,w,d*.52);
 for(let i=.35;i<w;i+=.79){g.fillStyle='#231f234d';g.fillRect(i-w*.5,-d*.5,.13,d)}
 g.fillStyle='#323431';g.fillRect(-w*.27,d*.06,.7,.83);g.fillStyle='#d5be93';g.fillRect(-w*.29,d*.04,.71,.21);
 g.fillStyle='#fce3ad';g.fillRect(-w/2,-.1,w,.21);g.restore();return
 }
 if(t>.585&&t<.685){grainStore(g,o);g.restore();return}
 if(t>.75){mill(g,o);g.restore();return}
 let a=w*.5,h=d*.5,peak=1.65+t*.75;
 polygon(g,[[-d,h],[w-d,a+h],[w-d,a+h-z],[-d,h-z]],t<.17?'#b28860':t<.32?'#e6c489':t<.49?'#e2ded0':'#9caea9');
 if(t<.17){roof='#403e36';lit='#928972'}else if(t>.46){roof='#36475f';lit='#8b9ea4'}
 polygon(g,[[w-d,a+h],[w,a],[w,a-z],[w-h,a-z+h*.5-peak],[w-d,a+h-z]],'#997960');
 g.save();g.transform(1,.5,0,1,-d,h);
 g.fillStyle='#ab977b';g.fillRect(0,-z,w,.54);g.fillStyle='#b5a083';g.fillRect(0,-.35,w,.38);
 g.fillStyle='#563e32';g.fillRect(w*.44,-1.82,1,1.85);
 if(t<.17)for(let j=-.42;j>-z;j-=.44){g.fillStyle='#563d2c88';g.fillRect(0,j,w,.11)}
 if(t>.32&&t<.48){
  g.fillStyle='#563924';g.fillRect(.12,-z*.81,w-.24,.64);
  for(let j=.14;j<w-.38;j+=.42){g.fillStyle=floor(j/.42)%2?'#f7deaf':'#8f3927';g.fillRect(j,-z*.86,.43,.39)}
 }
 for(let x of [.73,w-1.39]){
 g.fillStyle='#343738';g.fillRect(x,-z*.63,.77,.94);g.fillStyle='#ffdc8c';g.fillRect(x+.06,-z*.63+.1,.46,.42);
 g.fillStyle='#eae6d1';g.fillRect(x-.16,-z*.63+.99,1.03,.2)
 }
 g.restore();g.save();g.transform(1,-.5,0,1,w-d,a+h);
 g.fillStyle='#3a3430';g.fillRect(d*.39,-z*.66,.87,1.06);g.restore();
 polygon(g,[[-.12,-z],[w+.5,a-z],[w-h+.4,a+h*.5-z-peak],[-h,h*.5-z-peak]],lit);
 polygon(g,[[-d-.55,h-z],[-h-.1,h*.5-z-peak],[w-h+.4,a+h*.5-z-peak],[w-d+.25,a+h-z]],roof);
 for(let i=.4;i<w;i+=.9){g.beginPath();g.moveTo(i-d,h+i*.5-z-.05);g.lineTo(i-h,h*.5+i*.5-z-peak);g.strokeStyle='#451c2380';g.lineWidth=.19;g.stroke()}
 g.fillStyle='#fff0c4aa';g.transform(1,.5,0,1,-h,h*.5-z-peak);g.fillRect(0,-.1,w,.22);
 if(t<.82){g.fillStyle='#57453b';g.fillRect(w*.75,-1,.69,1.6);g.fillStyle='#efc38e';g.fillRect(w*.75-.14,-1.17,.92,.31)}
 g.restore()
}
// Seeded ground cover stays anchored to the same world positions across tiles.
function groundCover(g,x,y,w,scale){
 if(scale<1.3)return;
 let opacity=sat((scale-1.3)*.7);
 g.globalAlpha=opacity;
 let lowX=ortho?x:y+x*.5,lowY=ortho?y:y-(x+w)*.5;
 let span=ortho?w:w*1.5,extra=ortho?4:115;
 for(let i=floor((lowX-4)/3);i<(lowX+span+extra)/3;i++){
 for(let j=floor((lowY-4)/3);j<(lowY+span+extra)/3;j++){
 let r=((Math.imul(i,31769)^Math.imul(j,134431)^seed)>>>0)&65535;
 let a=noiseData[r],b=noiseData[(r+81)&65535],c=noiseData[(r+155)&65535];
 let X=3*(i+a),Y=3*(j+b),idx=Math.round((X+off)*Q)+Math.round((Y+off)*Q)*S;
 let t=land[idx];if(t!==0&&t!==4&&t!==5&&!(t===2&&c>.75))continue;
 let [u,v]=point(X,Y);
 if(u<x-3||v<y-3||u>x+w+3||v>y+w+3)continue;
 let py=Math.round(4*(Y+off))*2,water=banks[py+1];
 let edge=water?abs(X-banks[py])-water:100;
 if(edge<-.38||t===5&&edge>1)continue;
 if(edge<3.8&&edge>-.32&&noise(X*.05,Y*.05)>.43){
  dot(g,u+.4,v+.15,1.13,.47,'#372e2085');
  for(let j=-3;j<=3;j++){
   const len=.83+noiseData[(r+j*11)&65535]*1.61;
   g.fillStyle=j%2?'#545a22':'#848233';g.fillRect(u+j*.28,v-len,.2,len);
   g.fillStyle='#d1b05d';g.fillRect(u+j*.28,v-len-.29,.2,.43)
  }
  continue
 }
 if(t===0&&edge>6&&c>.984&&noise(X*.08,Y*.08)>.57&&zbuf[idx]<8){
  dot(g,u+.57,v+.35,1.37,.69,'#50361586');
  g.fillStyle='#9d692d';g.fillRect(u-1.07,v-.82,2.13,1.25);
  g.fillStyle='#e9bd53';g.fillRect(u-1.07,v-1.05,2.13,.75);
  for(let a of [-.66,.52]){g.fillStyle='#72512e';g.fillRect(u+a,v-1.05,.16,1.41)}
  continue
 }
 if(t===2){
  dot(g,u,v,1.25,.57,'#1e371cb5');dot(g,u-.3,v-.4,.84,.55,'#697438');
  g.fillStyle='#b1af58';g.fillRect(u-.52,v-.89,.47,.29);continue
 }
 if(edge<1.5||t===4&&a<.37&&noise(X*.19,Y*.19)>.56){
 let rad=.42+.68*b;
 dot(g,u+.29,v+.26,rad*1.23,rad*.59,'#48392770');
 polygon(g,[[u-rad,v],[u-rad*.4,v-rad*.72],[u+rad*.59,v-rad*.58],[u+rad,v],[u,v+rad*.32]],'#796d59');
 polygon(g,[[u-rad,v],[u-rad*.4,v-rad*.72],[u+rad*.59,v-rad*.58],[u,v-rad*.1]],edge<1.5?'#ead5ad':'#c2b9a1');
 }else if(t===0&&c>.35&&noise(X*.27,Y*.27)>.59){
 let color=edge<4?'#777236ce':'#49552386',k=(.4+c)*(edge<4?1.4:.65);
 polygon(g,[[u-k*.55,v-k],[u,v-k*.31],[u+k*.13,v-k*1.23],[u+k*.33,v-k*.44],[u+k,v-k*.89],[u+k*.35,v],[u,v]],color);
 if(b>.74)dot(g,u+k*.13,v-k*1.23,.24,.18,'#fbdf93')
 }
 }}
 g.globalAlpha=1
}
// The low half of the depth buffer stores terrain lift. The upper half
// stores the camera depth at the base of a tree, wall or rock face.
function silhouette(o){
 const L=depthStride,s=depthScale;
 let X=(o.x-depthX)*s,Y=(o.y-depthY)*s;
 let base=ortho?65535:32768+floor((o.base+512)*6);
 if(!o.w){
  let size=o.h*1.24*s,left=X-size*.5,top=Y-size*(ortho?.5:.92);
  let alpha=leaves[floor(o.t*leaves.length)],step=32/size;
  for(let j=max(0,Math.ceil(top-.5));j<min(L,top+size-.5);j++){
   let row=floor((j+.5-top)*step)*32;
   for(let i=max(0,Math.ceil(left-.5));i<min(L,left+size-.5);i++){
    if(alpha[(row+floor((i+.5-left)*step))*4+3]>120)depth[j*L+i]=base
   }
  }
  return
 }
 // Scan each projected house column from roof to the nearer wall.
 let {w,d,z,t}=o,mill=t>.75;
 if(mill)z*=t>.966?1.44:1.16;
 let left=ortho?-w/2:-d,right=ortho?w/2:w;
 for(let i=max(0,Math.ceil(X+left*s-.5));i<min(L,X+right*s-.5);i++){
  let dx=(i+.5-X)/s,front=min(dx*.5+d,w-dx*.5);
  let roof=abs(dx)*.5-z-(mill?.36:0);
  if(!mill){
   let ridge=max(0,min(1,2*(dx+d)/d,2*(w-dx)/d));
   roof=min(roof,dx*.5+d*.5-z-(1.65+t*.75)*ridge)
  }else if(t>.966&&dx>-.41&&dx<.82)roof=-z-3.6;
  let value=ortho?base:base+floor(front*6);
  let end=min(L,Y+(ortho?d*.5:front)*s-.5);
  for(let j=max(0,Math.ceil(Y+(ortho?-d*.5:roof)*s-.5));j<end;j++)depth[j*L+i]=value
 }
}
function scatter(g,x,y,w,scale){
 let visible=[];
 for(let a=floor((x-30)/64);a<=floor((x+w+30)/64);a++)for(let b=floor((y-30)/64);b<=floor((y+w+30)/64);b++){
 let batch=objects.get(a+b*512);if(!batch)continue;
 for(let item of batch){
 let X=item.x,Y=item.y;
 if(X<x-27||X>x+w+23||Y<y-18||Y>y+w+22)continue;
 visible.push(item)
 }}
 visible.sort((a,b)=>a.y-b.y);
 for(let o of visible){
 let {x,y,h,w,d,z}=o;
 if(w){
 if(ortho){g.fillStyle='#211e1980';g.fillRect(x-w/2+1,y-d/2+1,w,d)}
 else polygon(g,[[x-d,y+d*.5],[x+w-d,y+(w+d)*.5],[x+w+z*1.4,y+w*.5],[x+w+z*1.4,y-1],[x,y]],'#382e2180');
 }else{
 dot(g,x+h*.07,y+.05*h,h*.32,h*.14,'#10251755');
 if(!ortho&&scale>1){
 g.save();g.transform(.47,.37,-.94,-.14,x,y);g.globalAlpha=.49;
 g.drawImage(shadows[floor(o.t*atlas.length)],-h*.55,-h*1.012,h*1.1,h*1.1);g.restore()
 }else dot(g,x+h*.26,y+.1*h,h*.46,h*.23,'#10251740')
 }}
 g.imageSmoothingEnabled=scale<1.65;
 for(let o of visible){
 if(depth)silhouette(o);
 if(o.w){house(g,o);continue}
 let {x,y,h,t}=o,size=h*1.24;
 g.drawImage(atlas[floor(t*atlas.length)],x-size*.5,y-size*(ortho?.5:.92),size,size)
 }
}
port.onmessage=({data})=>{
 if(data.setup){setup(data);return}
 let {key,i,j,scale}=data,L=tileSize+4,X=(tileSize*i-2)/scale,Y=(tileSize*j-2)/scale;
 depth=scale>=.95?new Uint16Array(L*L):null;
 depthStride=L;depthX=X;depthY=Y;depthScale=scale;
 let canvas=new Surface(L,L),g=canvas.getContext('2d',{alpha:false});
 terrain(g,X,Y,L,scale);
 g.setTransform(scale,0,0,scale,-X*scale,-Y*scale);
 groundCover(g,X,Y,L/scale,scale);yards(g,X,Y,L/scale,scale);roadbed(g,X,Y,L/scale,scale);verge(g,X,Y,L/scale,scale);scatter(g,X,Y,L/scale,scale);
 gradeMap(g,L,i,j);
 let image=canvas.transferToImageBitmap?canvas.transferToImageBitmap():canvas;
 port.postMessage({key,image,depth},depth?[image,depth.buffer]:[image])
}
}
