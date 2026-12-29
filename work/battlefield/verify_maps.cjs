const fs=require("fs"),path=require("path"),assert=require("node:assert/strict"),sharp=require("sharp");
(async()=>{
for(const map of ['home','basin','lake','west']){
 const def=map==='home',now=path.resolve('work/battlefield/maps/'+map),out=path.resolve('godot/assets/',def?'.':'winter/'+map);
 const old=JSON.parse(fs.readFileSync(path.join(out,def?'scenario.json':'map.json')));
 const spec=JSON.parse(fs.readFileSync(path.join(now,'lod/landscape.json')));
 const meta=JSON.parse(fs.readFileSync(path.join(now,'lod/levels.json')));
 const n=meta.extent*meta.scale/meta.tile;
 if(!def){
  const made=JSON.parse(fs.readFileSync(path.join(now,'map.json')));
  for(const k of ['grid','points','bases','entries','sourceStarts','elevation'])assert.deepEqual(old[k],made[k],map+' '+k);
 }
 const a=await sharp(path.join(out,'lod/height.png')).raw().toBuffer();
 const b=await sharp(path.join(now,'lod/height.png')).raw().toBuffer();
 assert(a.equals(b),map+' surface');
 const dep=await sharp(path.join(now,'depth.png')).raw().ensureAlpha().toBuffer();
 let mask=0;
 for(let i=0;i<dep.length;i+=4)if(dep[i]>=128)mask++;
 assert(mask===0,map+' shadows left in depth');
 let tiles=0;
 for(let j=0;j<n;j++)for(let i=-n;i<n;i++){
  if(Math.abs(i+.5)*.5+Math.abs(j+.5-n*.5)>n*.5+1)continue;
  const desc=await sharp(path.join(now,'lod/iso_'+i+'_'+j+'.png')).metadata();
  assert(desc.width===600&&desc.height===600);tiles++;
 }
 console.log(map,spec.counts,'squares',old.grid.length,'tiles',tiles,'occluders',mask);
}
})().catch(e=>{console.error(e.message?.slice(0,300));process.exitCode=1})