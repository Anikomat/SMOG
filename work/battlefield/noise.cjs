// Periodic multi-scale fields shared by the cloud, damp-ground and smoke
// shaders. The alpha channel stays opaque for unpremultiplied texture upload.
const sharp=require('sharp'),path=require('path');
const N=512,px=Buffer.alloc(N*N*4),g=new Float32Array(N*N);
let seed=41981;
for(let i=0;i<g.length;i++)g[i]=((seed=Math.imul(seed,1664525)+1013904223|0)>>>0)/4294967296;
const smooth=t=>t*t*(3-2*t),lerp=(a,b,f)=>a+(b-a)*f;
function noise(x,y,w,seed){
 const u=Math.floor(x/w),v=Math.floor(y/w),m=N/w-1;
 const p=seed*243,q=seed*579;
 const h=(a,b)=>g[(((u+a)&m)+p&511)+(((v+b)&m)+q&511)*N];
 const f=smooth(x/w-u),s=smooth(y/w-v);
 return lerp(lerp(h(0,0),h(1,0),f),lerp(h(0,1),h(1,1),f),s);
}
for(let i=0;i<N*N;i++){
 const x=i%N,y=Math.floor(i/N);
 px[4*i]=255*(noise(x,y,128,3)*.32+noise(x,y,64,5)*.29+noise(x,y,32,1)*.18+noise(x,y,16,4)*.11+noise(x,y,8,0)*.06+noise(x,y,4,6)*.04);
 px[4*i+1]=255*(noise(x,y,32,11)*.46+noise(x,y,16,2)*.31+noise(x,y,8,12)*.13+noise(x,y,4,8)*.10);
 px[4*i+2]=255*g[i];px[4*i+3]=255
}
sharp(px,{raw:{width:N,height:N,channels:4}}).png().toFile(path.resolve(__dirname,'../../godot/assets/lod/clouds.png'))