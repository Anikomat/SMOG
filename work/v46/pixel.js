// Align the scene to integer display pixels. Text and input stay at screen resolution.
const landscapeLayer=surface(1,1),combatLayer=surface(1,1);
let pixelRatio=1;
function layerBegin(layer){
 let a=Math.ceil(w*pixelRatio),b=Math.ceil(h*pixelRatio);
 if(layer.width!==a||layer.height!==b){layer.width=a;layer.height=b}
 c=layer.getContext('2d');
 c.setTransform(pixelRatio,0,0,pixelRatio,0,0);
 c.imageSmoothingEnabled=false;c.lineCap='square';c.lineJoin='miter';
 if(layer===combatLayer)c.clearRect(0,0,w+1,h+1)
}
function layerEnd(layer){
 c=screen;c.imageSmoothingEnabled=false;
 c.drawImage(layer,0,0,layer.width/pixelRatio,layer.height/pixelRatio)
}
const terrainFrame=surface(1,1);
let baseKey='',guideKey='',radarKey='';
function drawLandscape(){
 let stride=Math.max(1,round(dpr*(sx<2.6?1:sx<6.9?2:2.35)));
 pixelRatio=dpr/stride;
 let key=[w,h,ox,oy,sx,pixelRatio,ortho,show.contour,detailRevision].join('|');
 if(key!==baseKey){
  baseKey=key;depthView=null;layerBegin(landscapeLayer);mapBase()
 }
 const guides=[key,mistRevision,show.grid,show.control,!!battleView,dpr,show.control?floor(sim.t):0].join('|');
 if(guides!==guideKey){
  guideKey=guides;
  if(terrainFrame.width!==cv.width||terrainFrame.height!==cv.height){
   terrainFrame.width=cv.width;terrainFrame.height=cv.height
  }
  c=terrainFrame.getContext('2d',{alpha:false});
  c.setTransform(dpr,0,0,dpr,0,0);c.lineCap=c.lineJoin='round';c.imageSmoothingEnabled=false;
  c.drawImage(landscapeLayer,0,0,landscapeLayer.width/pixelRatio,landscapeLayer.height/pixelRatio);
  mapGuides();drawShroud()
 }
 c=screen;c.imageSmoothingEnabled=false;
 c.drawImage(terrainFrame,0,0,cv.width/dpr,cv.height/dpr)
}
function actionLayer(){
 if(sx<1.12&&!battleView&&!sim.shots.length)return [];
 layerBegin(combatLayer);
 effects(true);let visible=drawUnits();effects();layerEnd(combatLayer);
 return drawHealthBars(visible)
}
function selectionBrackets(u,size){
 let col=u.role==='flank'?gold:'#8fff32',k=1/(pixelRatio*size);
 for(let a of [-1,1])for(let b of [-1,1]){
 let x=a*7.4,y=b*(ortho?6.8:4.8)-1.2;
 for(let t=0;t<2;t++){
 let m=t?k:2.2*k;
 line3([x,y],[x-2*a,y],t?col:'#172b16',m);
 line3([x,y],[x,y-1.65*b],t?col:'#172b16',m)
 }}
}
// CPU canvases avoid forcing a GPU readback on sprite misses.
const unitCache=new Map(),footCache=new Map();
function keepSprite(cache,key,img,limit){
 if(cache.size>=limit)cache.delete(cache.keys().next().value);
 cache.set(key,img)
}
function lookupSprite(cache,key){
 let img=cache.get(key);
 if(img){cache.delete(key);cache.set(key,img)}
 return img
}
// Preserve the original one-pixel ink outline, using a reusable alpha plane.
const alphaScratch=new Uint8Array(128*128+258);
const palette=Uint8ClampedArray.from({length:256},(_,i)=>round((i*1.13-9)/16)*16);
function harden(g,width,height){
 const img=g.getImageData(0,0,width,height),p=img.data,packed=new Uint32Array(p.buffer);
 const border=width+1,count=packed.length;
 alphaScratch.fill(0,0,border);alphaScratch.fill(0,border+count,border*2+count);
 for(let i=0;i<count;i++)alphaScratch[border+i]=packed[i]>>>24;
 for(let i=0;i<count;i++){
  const a=border+i,v=packed[i];
  if(alphaScratch[a]<124){
   packed[i]=alphaScratch[a+1]>187||alphaScratch[a-1]>187||alphaScratch[a+width]>187||alphaScratch[a-width]>187?0xff160f0a:0
  }else packed[i]=0xff000000|palette[v&255]|palette[v>>>8&255]<<8|palette[v>>>16&255]<<16
 }
 g.putImageData(img,0,0)
}
function spriteUnit(u,t,bake=false){
 let frame=round(u.yaw*32/TAU)&31,aim=u.k===5?0:round(u.aim*32/TAU)&31;
 let recoil=round(clamp(1-(t-u.fired)*3.9)*3);
 let key=((((Number(ortho)*18+(u.m??u.k))*2+u.g.s)*32+frame)*32+aim)*4+recoil;
 let img=lookupSprite(unitCache,key);
 if(!img){
 let save=c,old=sx;img=surface(96,96);c=img.getContext('2d',{willReadFrequently:true});
 c.translate(48,62);c.scale(3.6,3.6);c.lineCap='square';c.lineJoin='miter';
 sx=4;vehicle({m:u.m,k:u.k,g:u.g,yaw:frame*TAU/32,aim:aim*TAU/32,fired:t-(1-recoil/3)/3.9},t);sx=old;
 harden(c,96,96);c=save;
 keepSprite(unitCache,key,img,1024)
 }
 if(!bake)c.drawImage(img,-48/3.6,-62/3.6,96/3.6,96/3.6)
}
function spriteFoot(u,time,wet,bake=false){

 let stride=round((u.travel-(u.motion||0)*(1-acc*5))*1.6*12/TAU)%12;
 let yaw=round(u.yaw*16/TAU)&15,aim=round(u.aim*16/TAU)&15,phase=wet?floor(time*9)%8:0;
 let key=['foot',u.m??0,ortho,u.g.s,u.motion>.01?false:!!u.g.contact,yaw,aim,wet,phase,u.motion>.01?stride:-99].join();
 let buf=lookupSprite(footCache,key);
 if(!buf){
 let save=c;buf=surface(72,68);
 c=buf.getContext('2d',{willReadFrequently:true});c.translate(36,37);c.scale(4,4);c.lineCap='square';
 footSquad({...u,yaw:yaw*TAU/16,aim:aim*TAU/16},time,wet);harden(c,72,68);c=save;
 keepSprite(footCache,key,buf,1024)
 }
 if(!bake)c.drawImage(buf,-9,-9.25,18,17)
}
function warmSprites(){
 const projection=ortho;
 let tasks=[];
 for(let i=0;i<9;i++)tasks.push(()=>smokeSprite(i));
 for(let i=0;i<16;i++)tasks.push(()=>burstTile(i));
 for(let i=0;i<32;i++)for(let s=0;s<2;s++){
  let yaw=(i*7%32)*TAU/32;
  for(let k=1;k<=5;k++)tasks.push(()=>spriteUnit({k,g:{s},yaw,aim:yaw,fired:-1},1,true));
  if(i%2===0)for(let contact of [true,false])tasks.push(()=>spriteFoot({k:0,g:{s,contact},yaw,aim:yaw,travel:0,motion:0},1,false,true))
 }
 const later=fn=>window.requestIdleCallback?requestIdleCallback(fn):setTimeout(fn,40);
 let i=0;
 function batch(deadline){
  if(projection!==ortho)return;
  const limit=performance.now()+2;
  while(i<tasks.length&&performance.now()<limit&&(!deadline||deadline.timeRemaining()>1))tasks[i++]();
  if(i<tasks.length)later(batch)
 }
 later(batch)
}

