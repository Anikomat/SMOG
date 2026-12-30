'use strict';
// Generate paired continuous and pixel-art supervision from the same camera.
// No photo generator output and no outside game art in the training set.
const fs=require('fs'),path=require('path');
const {machine,crew}=require('./poses.cjs');
const {save}=require('../miniatures/io.cjs');
const dir=path.join(__dirname,'local','pairs');
fs.mkdirSync(dir,{recursive:true});
const examples=[];
for(let id=0;id<24;id++){
 if(crew.includes(id))continue;
 for(let e=0;e<3;e++){
  for(let k=0;k<6;k++){
   const [w,h]=k%2?[144,82]:[60,34];
   const pan=[0,-.17,.141][k>>1],tilt=[0,.139,.041][k>>1];
   const key=e+'_'+id+'_'+k;
   const dest1=path.join(dir,key+'_x.png');
   const dest2=path.join(dir,key+'_y.png');
   if(!fs.existsSync(dest1)||!fs.existsSync(dest2)){
    save(dest1,machine(id,e,w*4,h*4,2,pan,tilt));
    save(dest2,machine(id,e,w,h,6,pan,tilt));
   }
   examples.push({key,id,e,w,h,holdout:[3,11,15,22].includes(id)});
  }
 }
 console.log(id,examples.length);
}
fs.writeFileSync(path.join(dir,'pairs.json'),JSON.stringify(examples));
