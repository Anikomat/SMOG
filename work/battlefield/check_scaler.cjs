// Compare same-pose OpenGL readbacks captured in tests/landscape_view.gd.
// All images are real viewport outputs and are read without any resampling.
const path=require('path'),sharp=require('sharp');
const shot=file=>sharp(path.join(__dirname,'shots',file+'.png')).removeAlpha().raw().toBuffer({resolveWithObject:true});
async function test(){
 const {data:a,info:{width:w,height:h}}=await shot('town');
 for(const mode of [1,2,3,4,5,6,0]){
  const {data:b,info}=await shot('fsr'+mode);
  if(info.width!==w||info.height!==h) throw Error("inconsistent viewport sizes");
  let world=0,deck=0,squared=0;
  for(let y=0,i=0;y<h;y++)for(let x=0;x<w;x++,i+=3){
   if(a[i]===b[i]&&a[i+1]===b[i+1]&&a[i+2]===b[i+2]) continue;
   if(x>=Math.round(w*1260/1440)) deck++;
   else {
    world++;
    for(let c=0;c<3;c++) squared+=(a[i+c]-b[i+c])**2;
   }
  }
  const rmse=Math.sqrt(squared/(3*h*Math.round(w*1260/1440)));
  console.log('mode',mode,'world pixels changed',world,'deck pixels changed',deck,'world RMSE',rmse.toFixed(3));
  if(deck||(mode===0?world>0:world<1000||rmse>27)) throw Error("unexpected scaling result");
 }
}
test().catch(err=>{console.error(err);process.exitCode=1});
