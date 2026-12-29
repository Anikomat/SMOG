// Fixed surface lighting inputs. Both the runtime generator and the offline
// rebake use identical arithmetic. No live full-resolution terrain ray casts.
function compute(height,side,grid) {
 const n=side-1,w=n/8;
 const L=new Uint8ClampedArray(side*side*4),S=new Uint8ClampedArray(side*side*4);
 const z=new Float32Array(side*side);
 for(let k=0;k<z.length;k++)z[k]=(height[k*4]*256+height[k*4+1])/64;
 const bound=(x)=>x<0?0:x>n?n:x,at=(x,y)=>z[bound(y)*side+bound(x)];
 const directions=[[-1,0],[-1,-1],[0,-1],[1,-1],[1,0],[1,1],[0,1],[-1,1]];
 const horizons=new Float32Array(8);
 for(let y=0;y<side;y++)for(let x=0;x<side;x++){
  const k=side*y+x,o=k*4,H=z[k];
  const dx=.35*(at(x+1,y)-at(x-1,y))+.05*(at(x+3,y)-at(x-3,y));
  const dy=.35*(at(x,y+1)-at(x,y-1))+.05*(at(x,y+3)-at(x,y-3));
  let ambient=0;
  for(let d=0;d<8;d++){
   const ax=directions[d][0],ay=directions[d][1],scale=d%2===0?1:.7071;
   let slope=0;
   for(let r=3;r<120;r*=2){
    const delta=at(x+r*ax,y+r*ay)-H;
    if(delta>r*slope)slope=delta/r;
   }
   horizons[d]=slope*scale;ambient+=Math.max(0,horizons[d]-(dx*ax+dy*ay)*scale);
  }
  L[o]=128-188*dx;L[o+1]=128-188*dy;L[o+2]=255-Math.min(185,ambient*79);L[o+3]=255;
  S[o]=Math.max(horizons[0],.74*horizons[1],.62*horizons[7])*400;
  S[o+1]=Math.max(horizons[2],.74*horizons[1],.62*horizons[3])*400;
  S[o+2]=grid[Math.min(w-1,y>>3)*w+Math.min(w-1,x>>3)]*32;
  S[o+3]=255;
 }
 return [L,S]
}
const maps=['illumination','horizon'];
module.exports=async function bake(page,save){
 const data=await page.evaluate(async ({fn,keys})=>{
  const read=async(id)=>{
   const image=await fetch(id).then(r=>r.blob()).then(b=>createImageBitmap(b));
   const m=surface(image.width,image.height),g=m.getContext('2d');
   g.drawImage(image,0,0);image.close();
   return g.getImageData(0,0,m.width,m.height).data;
  };
  const input=await read(keys.height);
  const result=(0,eval)('('+fn+')')(input,N+1,keys.grid);
  return result.map(a=>{
   const s=surface(N+1,N+1),g=s.getContext('2d');
   g.putImageData(new ImageData(a,N+1,N+1),0,0);
   return s.toDataURL()
  })
 },{fn:compute.toString(),keys:save.input});
 maps.forEach((name,i)=>save.write(name,data[i]));
}
if(require.main===module){
 const sharp=require('sharp'),path=require('path'),fs=require('fs');
 (async()=>{
  for(const key of process.argv.slice(2)){
   const src=path.resolve(key),file=f=>path.join(src,'lod/'+f+'.png');
   const grid=JSON.parse(fs.readFileSync(path.join(src,fs.existsSync(path.join(src,'map.json'))?'map.json':'scenario.json'))).grid;
   const {data,info}=await sharp(file('height')).ensureAlpha().raw().toBuffer({resolveWithObject:true});
   const arrays=compute(data,info.width,grid);
   for(const i in maps){
    await sharp(Buffer.from(arrays[i]),{raw:{width:info.width,height:info.height,channels:4}}).png().toFile(file(maps[i]))
   }
   console.log(key,info.width,'baked normal, ambient, horizons, material');
  }
 })().catch(e=>{console.error(e);process.exitCode=1})
}