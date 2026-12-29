const fs=require('fs'),dir=__dirname+'/../../outputs/Godot/';
module.exports=async p=>{
const save=(name,data)=>fs.writeFileSync(dir+name,Buffer.from(data.split(',').pop(),'base64'));
await p.evaluate(()=>{
 window.buf64=a=>{let s='';for(let i=0;i<a.length;i+=24576)s+=String.fromCharCode(...a.subarray(i,i+24576));return btoa(s)};
 let banks=new Float32Array(Math.ceil(W*4+2)*2);
 for(let i=0;i<banks.length;i+=2){let y=i/8-off;banks[i]=river(y);banks[i+1]=waterWidth(y)}
 let forest=new Float32Array(trees.length*4);
 for(let i=0;i<trees.length;i++){let t=trees[i];forest[4*i]=t.x;forest[4*i+1]=t.y;forest[4*i+2]=t.h;forest[4*i+3]=t.t}
 window.worker={postMessage:d=>{window.tile=d}};materialPainter(worker,surface);
 worker.onmessage({data:{setup:true,S,Q,W,N,off,ortho,isoZ,zbuf,land,banks,noiseData,seed,parcels,roads,buildings,bridges,forest,tileSize:960}})
});
for(const name of ['land','street','zbuf']){
 let data=await p.evaluate(n=>window.buf64(new Uint8Array(eval(n).buffer)),name);
 fs.writeFileSync(dir+'sim/'+name+'.gz',require('zlib').gzipSync(Buffer.from(data,'base64')))
}
console.log('land done')
save('assets/units.png',await p.evaluate(()=>{
 let old=c,oldS=sx,img=surface(16*96,12*96);
 c=img.getContext('2d',{willReadFrequently:true});sx=4;
 for(let s=0;s<2;s++)for(let k=0;k<6;k++)for(let d=0;d<16;d++){
  let yaw=d*TAU/16,u={k,g:{s},yaw,aim:yaw,travel:0,motion:0,fired:-1};
  c.save();c.translate(d*96+48,(s*6+k)*96+54);c.scale(2.6,2.6);c.lineCap='square';
  if(k)vehicle(u,1);else footSquad(u,1,false);c.restore()
 }
 harden(c,img.width,img.height);c=old;sx=oldS;return img.toDataURL()
}));
for(let [k,data] of (await p.evaluate(()=>Array.from(document.querySelectorAll('.portrait'),c=>c.toDataURL()))).entries())save('assets/card'+k+'.png',data)
save('assets/mini.png',await p.evaluate(()=>miniGround.toDataURL()))
for(let j=0;j<4;j++)for(let i=-4;i<4;i++){
 let [img,depth]=await p.evaluate(({i,j})=>{
 worker.onmessage({data:{key:'a',i,j,scale:2.4}});
 let out=surface(960,960),ctx=out.getContext('2d');ctx.drawImage(tile.image,-2,-2);
 let col=out.toDataURL(),mask=ctx.createImageData(960,960);
 for(let y=0;y<960;y++)for(let x=0;x<960;x++){
 let n=tile.depth[(y+2)*964+x+2],k=(y*960+x)*4;
 mask.data[k]=n>>8;mask.data[k+1]=n&255;mask.data[k+3]=255
 }
 ctx.putImageData(mask,0,0);return [col,out.toDataURL()]
 },{i,j})
 save('assets/map'+(i+4+j*8)+'.png',img);save('assets/depth'+(i+4+j*8)+'.png',depth)
 if(i===3)console.log('row',j)
}
}
