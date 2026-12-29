// Physical visibility is evaluated for individual targets on both sides.
// The shroud is a lower resolution display layer, never used to authorize a shot.
const viewRange=catalog.map(t=>t.sight),eyeLevel=catalog.map(t=>[1.45,2.1,2.3,3.25,2.1,1.9][t.k]);
const observerGrid=proximityGrid(Math.max(...viewRange),true);
let coverMap,coverWidth,coverGround,coverSource;
function buildSightMap(){
 if(coverSource===zbuf)return;
 coverSource=zbuf;coverWidth=N+1;
 coverMap=new Uint8Array(coverWidth**2);
 coverGround=new Float32Array(coverMap.length);
 for(let y=0,i=0;y<=N;y++)for(let x=0;x<=N;x++,i++){
  let j=I(x,y);
  coverGround[i]=zbuf[j];if(land[j]===2&&!street[j])coverMap[i]=5
 }
 for(let t of trees){
  let x=round(t.x),y=round(t.y);
  if(x<1||y<1||x>=N||y>=N)continue;
  let z=clamp(round(t.h*.8),3,14);
  for(let j=y-1;j<=y+1;j++)for(let i=x-1;i<=x+1;i++)coverMap[i+j*coverWidth]=z
 }
 let id=0;
 for(let b of buildings){
  const roof=32+(id++%8)*8+clamp(round(b.z+1.4),3,7);
  for(let y=Math.max(0,Math.ceil(b.y-b.d*.5));y<=Math.min(N,b.y+b.d*.5);y++)
   for(let x=Math.max(0,Math.ceil(b.x-b.w*.5));x<=Math.min(N,b.x+b.w*.5);x++)coverMap[x+y*coverWidth]=roof
 }
}
function coverIndex(x,y){return clamp(round(x),0,N)+clamp(round(y),0,N)*coverWidth}
function sightLine(a,b,scout=false,origin=a){
 const dx=b.x-origin.x,dy=b.y-origin.y,dist=sqrt(dx*dx+dy*dy);
 const start=coverIndex(origin.x,origin.y),end=coverIndex(b.x,b.y);
 const z=coverGround[start]+eyeLevel[a.k],rise=coverGround[end]+(b.k===0?1.1:1.8)-z;
 if(dist<1.4)return true;
 let woods=0,steps=Math.ceil(dist/1.4),stride=dist/steps;
 const stepX=dx/steps,stepY=dy/steps,stepZ=rise/steps;
 for(let j=1;j<steps;j++){
  const i=((origin.x+stepX*j+.5)|0)+((origin.y+stepY*j+.5)|0)*coverWidth,gap=z+stepZ*j-coverGround[i];
  if(gap<=0)return false;
  let mask=coverMap[i];
  if(mask>=32){
   // A unit abstracted inside a house can see out of its own footprint.
   if(gap<=(mask&7)&&!(mask===coverMap[start]&&j*stride<8)&&!(mask===coverMap[end]&&(steps-j)*stride<8))return false
  }else if(mask&&gap<mask){
   woods+=stride;
   if(woods>(scout?17:10))return false
  }
 }
 return true
}
function observes(u,t){
 if(u.hp<=0)return false;
 const r=u.type.sight,x=u.x-t.x,y=u.y-t.y;
 return x*x+y*y<=r*r&&sightLine(u,t,u.k===3)
}
function spotTargets(){
 for(let s=0;s<2;s++){
  observerGrid.build(sim.sides[s].groups);
  for(let g of sim.sides[1-s].groups){
   let count=0,x=0,y=0;
   for(let t of g.units){
    t.spotted=false;
    if(t.hp<=0)continue;
    if(t.observer&&observes(t.observer,t)){t.spotted=true;count++;x+=t.x;y+=t.y;continue}
    t.observer=null;
    for(let u of observerGrid.near(t)){
     if(!observes(u,t))continue;
     t.observer=u;t.spotted=true;count++;x+=t.x;y+=t.y;break
    }
   }
   if(!s){
    g.visible=count>0;g.detected=count;
    if(count){
     g.last=P(x/count,y/count);g.seen=sim.t;
     const first=g.units.find(u=>u.spotted);g.reportIcon=first.k
    }
   }
  }
 }
}
// A shared contact can direct indirect fire, never a shot through a hill.
function validFire(u,t,origin=u){
 return !!t.spotted&&sightLine(u,t,false,origin)&&clearShot(u,t,origin)
}
function resetVision(){
 buildSightMap();resetShroud();spotTargets();refreshShroud()
}
