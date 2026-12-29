'use strict';
const path=require('path'),fs=require('fs'),{createRequire}=require('module');
const Runtime=createRequire(path.join(path.dirname(process.execPath),'../package.json'));
function dep(name){try{return require(name)}catch{return Runtime(name)}}
const {PNG}=dep('pngjs');
const read=filename=>PNG.sync.read(fs.readFileSync(filename));
const save=(filename,img)=>fs.writeFileSync(filename,PNG.sync.write(img,{deflateLevel:7}));
function image(width,height,bg=null){
 let img=new PNG({width,height});img.data.fill(0);
 if(bg)for(let i=0;i<img.data.length;i+=4)img.data.writeUInt32BE(bg,i);
 return img
}
function put(dst,src,x=0,y=0,k=1){
 for(let i=0;i<src.height*k;i++){
  let j=Math.floor(i/k)*src.width*4;
  let a=((y+i)*dst.width+x)*4;
  if(i+y<0||i+y>=dst.height)continue;
  for(let n=0;n<src.width*k;n++,a+=4){
   let p=j+Math.floor(n/k)*4,alpha=src.data[p+3]/255;
   if(!alpha||x+n<0||x+n>=dst.width)continue;
   const r=(1-alpha)*(dst.data[a+3]/255),s=alpha+r;
   for(let t=0;t<3;t++)dst.data[a+t]=Math.round((src.data[p+t]*alpha+dst.data[a+t]*r)/s);
   dst.data[a+3]=Math.round(s*255);
  }
 }
}
function bounds(img,limit=64){
 let x0=img.width,x1=-1,y0=img.height,y1=-1;
 for(let y=0;y<img.height;y++)for(let x=0;x<img.width;x++)if(img.data[(x+y*img.width)*4+3]>=limit){
  x0=Math.min(x,x0);x1=Math.max(x,x1);y0=Math.min(y,y0);y1=Math.max(y,y1);
 }
 return [x0,y0,x1,y1]
}
module.exports={PNG,read,save,image,put,bounds,dep}
