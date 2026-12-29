// Every observation post uses the same offsets. Walk from near to far and
// visit each already revealed terrain sample at most once per observer.
let rays,raySamples,rayEnds;
const screenRays=new Map();
function cacheRays(){
 screenRays.clear();
 const r=Math.ceil(Math.max(...viewRange)/mistStep),entries=[],samples=[];
 for(let y=-r;y<=r;y++)for(let x=-r;x<=r;x++){
  const d=Math.hypot(x,y)*mistStep;
  if(d<=r*mistStep)entries.push({x,y,d})
 }
 entries.sort((a,b)=>a.d-b.d);rays=new Int32Array(entries.length*6);
 let i=0;
 for(const {x,y,d} of entries){
  let count=Math.ceil(d/3.5);
  rays[i++]=x;rays[i++]=y;rays[i++]=x+y*mistSide;rays[i++]=(x+y*coverWidth)*mistStep;
  rays[i++]=samples.length;
  if(d>7.1)for(let j=1;j<count;j++)samples.push(round(x*mistStep*j/count)+round(y*mistStep*j/count)*coverWidth);
  rays[i++]=samples.length
 }
 rayEnds=viewRange.map(reach=>entries.filter(t=>t.d<=reach).length*6);
 raySamples=Int32Array.from(samples)
}
function shroudPost(at,k){
 const key=at*eyeLevel.length+k;
 if(mistCache.has(key))return;
 mistCache.add(key);
 let cache=screenRays.get(key);
 if(!cache){
  if(screenRays.size>=2048)screenRays.delete(screenRays.keys().next().value);
  cache=new Uint8Array(rayEnds[k]/6);screenRays.set(key,cache)
 }
 const x=at%mistSide,y=floor(at/mistSide),base=mistStep*(x+y*coverWidth);
 const eye=coverGround[base]+eyeLevel[k],maxTrees=eyeLevel[k]===3.25?5:3;
 outer:for(let i=0,r=0,limit=rayEnds[k];i<limit;i+=6,r++){
  const target=at+rays[i+2];
  if(lit[target]||cache[r]===2)continue;
  if(cache[r]){lit[target]=1;continue}
  const tx=x+rays[i],ty=y+rays[i+1];
  if(tx<0||ty<0||tx>=mistSide||ty>=mistSide)continue;
  const from=rays[i+4],end=rays[i+5],slope=(coverGround[base+rays[i+3]]+1.6-eye)/(end-from+1);
  cache[r]=2;let z=eye,trees=0;
  for(let m=from;m<end;m++){
   const idx=base+raySamples[m],h=(z+=slope)-coverGround[idx],type=coverMap[idx];
   if(h<=0||type>=32&&m>from&&m<end-1&&h<(type&7))continue outer;
   if(type&&type<32&&h<type&&++trees>maxTrees)continue outer
  }
  cache[r]=1;lit[target]=1
 }
}
