'use strict';
// No renderer or game thread required. Verify the packed visual contract
// and check that every direction/pose remains inside its own cell.
const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {read}=require('./io.cjs');
const {specs,repeatLength}=require('./vehicles.cjs');
const {soldier,bootPath,STRIDE,PHASES}=require('./infantry.cjs');
const asset=path.resolve(__dirname,'../../godot/assets');
const view=path.join(asset,'../view');
const shader=fs.readFileSync(path.join(view,'units.gdshader'),'utf8');
const geo=fs.readFileSync(path.join(view,'model_geo.gd'),'utf8');
const table=key=>JSON.parse(geo.match(new RegExp('const '+key+':=(.+)'))[1]);
const cycle=table('AXLE_CYCLE'),ids=table('BODY');
assert.equal(ids.length,18);
assert.equal(specs.length,15);
for(const v of specs){
 assert.equal(ids[v.id],v.index);
 assert(Math.abs(cycle[v.id]-repeatLength(v))<.00001);
}
assert.equal(STRIDE,table('STRIDE'));
for(let i=0;i<120;i++){
 const left=bootPath(i/120),right=bootPath((i/120+.5)%1);
 assert(Math.min(left[1],right[1])<.104,'airborne walking pose');
 assert(Math.max(left[1],right[1])<.23,'running knee height')
}
for(let f=0;f<.57;f+=.02)assert(Math.abs(bootPath(f)[0]+f*STRIDE-bootPath(0)[0])<.00001,'foot slides');
for(let kit=0;kit<5;kit++){
 let z=-1;
 for(let phase=0;phase<PHASES;phase++)for(const v of soldier(kit,phase).v){
  assert(v.every(Number.isFinite));
  if(phase===0&&kit===0)z=Math.max(z,v[2])
 }
 if(kit===0)assert(z>1.64&&z<1.95,'rifleman height '+z)
}
let total=0;
for(const [name,w,h,n,m] of [
 ['army',100,72,40,48],['mounts',120,80,32,48],['marchers',56,48,64,PHASES*5/2],
 ['portraits',144,82,6,12],['chips',60,34,6,12]
]){
 const sheet=read(path.join(asset,name+'.png'));
 const sprites=!['chips','portraits'].includes(name);
 const hashes=new Set();
 assert.equal(sheet.width,w*n);assert.equal(sheet.height,h*m);
 if(sprites)assert(shader.includes('vec2('+sheet.width+'.,'+sheet.height+'.)'),name+' shader dimensions');
 for(let row=0;row<m;row++)for(let col=0;col<n;col++){
  let solid=0;
  for(let y=0;y<h;y++)for(let x=0,i=4*((row*h+y)*sheet.width+col*w);x<w;x++,i+=4){
   if(sheet.data[i+3]<160)continue;
   if(sprites&&(x===0||y===0||x===w-1||y===h-1))throw Error(name+' clipped '+col+' '+row);
   solid++
  }
  assert(solid>=12,name+' empty '+col+' '+row)
  if(!sprites){
   assert.equal(solid,w*h);
   const hash=require('node:crypto').createHash('sha256');
   for(let y=0;y<h;y++){
    const start=4*((row*h+y)*sheet.width+col*w);
    hash.update(sheet.data.subarray(start,start+4*w));
   }
   hashes.add(hash.digest('hex'));
  }
 }
 if(sprites)total+=n*m;
 else assert.equal(hashes.size,72,name+" reused card");
 console.log(name,n*m,'tiles OK');
}
assert.equal(total,3456+PHASES*5*32)
