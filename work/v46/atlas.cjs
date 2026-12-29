const fs=require("fs");
let s=fs.readFileSync("models.base","utf8").replace("const distantUnits=new Map();",`const distantUnits=new Map(),atlases=[];
function modelSlot(key){
 let slot;
 if(distantUnits.size===2048){
  const oldest=distantUnits.keys().next().value;
  slot=distantUnits.get(oldest);distantUnits.delete(oldest)
 }else{
  let index=distantUnits.size,page=index>>9;
  if(!atlases[page])atlases[page]=surface(2048,1024);
  slot={page:atlases[page],x:(index&31)*64,y:((index>>5)&15)*64}
 }
 distantUnits.set(key,slot);
 return slot
}`).replace("img=surface(64,64);c=img.getContext('2d',{willReadFrequently:true});","img=modelSlot(key);c=img.page.getContext('2d');c.save();c.translate(img.x,img.y);c.clearRect(0,0,64,64);c.beginPath();c.rect(0,0,64,64);c.clip();").replace("  sx=old;c=save;\n  keepSprite(distantUnits,key,img,2048)","  c.restore();sx=old;c=save;").replace("c.drawImage(img,-32/1.8","c.drawImage(img.page,img.x,img.y,64,64,-32/1.8");
fs.writeFileSync("models.js",s)
