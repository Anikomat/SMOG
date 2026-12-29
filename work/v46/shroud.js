// Cache the display mask of each observation post, not rendered screen pixels.
const mistStep=5;
let mistSide,known,lit,mistCache,mistCanvas,mistImage,mistRevision=0,paintedMist=-1,isoLookup,isoMist,isoImage;
function resetShroud(){
 mistSide=N/mistStep+1;
 known=new Uint8Array(mistSide**2);lit=new Uint8Array(known.length);mistCache=new Set();cacheRays();
 mistCanvas=surface(mistSide,mistSide);mistImage=mistCanvas.getContext('2d').createImageData(mistSide,mistSide);
 isoLookup=null;mistRevision++;setupMistThread()
}
function mistIndex(p){return clamp(round(p.x/mistStep),0,mistSide-1)+mistSide*clamp(round(p.y/mistStep),0,mistSide-1)}
function inSight(p){return !!lit[mistIndex(p)]}
function refreshShroud(){
 const posts=[],contacts=[];
 for(let k of [3,2,1,0,4,5])for(let g of allied())for(let u of g.units)if(u.k===k&&u.hp>0)posts.push(mistIndex(u)*eyeLevel.length+u.m);
 for(let g of sim.sides[1].groups)for(let t of g.units)if(t.spotted)contacts.push(mistIndex(t));
 if(mistWorker&&!sim.paused){sendMist({posts,contacts,epoch:mistEpoch});return}
 mistEpoch++;mistNext=null;lit.fill(0);mistCache.clear();
 for(let key of posts)shroudPost(floor(key/eyeLevel.length),key%eyeLevel.length);
 for(let at of contacts)lit[at]=1;
 commitShroud()
}
function commitShroud(){
 for(let i=0;i<lit.length;i++)known[i]|=lit[i];
 mistRevision++
}
function buildIsoMist(){
 const span=mistSide*2;
 isoMist=surface(span,mistSide);isoImage=isoMist.getContext('2d').createImageData(span,mistSide);
 isoLookup=new Int32Array(span*mistSide);isoLookup.fill(-1);
 for(let j=0;j<mistSide;j++)for(let i=0;i<span;i++){
  const x=(i-mistSide)*mistStep,y=j*mistStep;
  const z=heights[round((x+W)*Q)+round((y+off)*Q)*2*S]/Q;
  let a=round((y+z+x/2)/mistStep),b=round((y+z-x/2)/mistStep);
  if(a>=0&&a<mistSide&&b>=0&&b<mistSide)isoLookup[i+j*span]=a+b*mistSide
 }
}
function paintShroud(){
 if(paintedMist===mistRevision&&(ortho||isoLookup))return;
 let pixels=new Uint32Array(mistImage.data.buffer);
 for(let i=0;i<lit.length;i++)pixels[i]=lit[i]?0:known[i]?0x7025190b:0xb0241609;
 mistCanvas.getContext('2d').putImageData(mistImage,0,0);
 if(!ortho){
  if(!isoLookup)buildIsoMist();
  const data=new Uint32Array(isoImage.data.buffer);
  for(let i=0;i<data.length;i++)data[i]=isoLookup[i]<0?0:pixels[isoLookup[i]];
  isoMist.getContext('2d').putImageData(isoImage,0,0)
 }
 paintedMist=mistRevision
}
function drawShroud(){
 paintShroud();
 let canvas=ortho?mistCanvas:isoMist,step=mistStep*sx;
 c.save();c.imageSmoothingEnabled=true;
 c.drawImage(canvas,ox-(ortho?.5:mistSide+.5)*step,oy-.5*step,canvas.width*step,canvas.height*step);
 c.restore()
}
