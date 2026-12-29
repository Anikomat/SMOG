// The worker owns display-only visibility. Spotting and fire authorization
// always run on the simulation clock with the original terrain samples.
function mistThread(){
 const {floor}=Math,screenRays=new Map(),mistCache=new Set();
 let rays,raySamples,rayEnds,eyeLevel,mistStep,mistSide,coverWidth,coverGround,coverMap,lit;
 /*renderPost*/
 self.onmessage=({data})=>{
  if(data.setup){
   ({rays,raySamples,rayEnds,eyeLevel,mistStep,mistSide,coverWidth,coverGround,coverMap}=data);
   return
  }
  mistCache.clear();lit=new Uint8Array(mistSide*mistSide);
  for(const key of data.posts)render(floor(key/eyeLevel.length),key%eyeLevel.length);
  for(const at of data.contacts)lit[at]=1;
  self.postMessage({lit,epoch:data.epoch},[lit.buffer])
 }
}
let mistWorker=null,mistPending=false,mistNext=null,mistEpoch=0;
function setupMistThread(){
 mistWorker?.terminate();mistWorker=null;mistPending=false;mistNext=null;mistEpoch++;
 if(typeof Worker==='undefined')return;
 let url;
 try{
  const source='('+mistThread.toString().replace('/*renderPost*/','const render='+shroudPost.toString()+';')+')()';
  url=URL.createObjectURL(new Blob([source],{type:'text/javascript'}));
  const worker=mistWorker=new Worker(url);
  worker.onerror=e=>{
   if(worker!==mistWorker)return;
   e.preventDefault();worker.terminate();mistWorker=null;mistNext=null;mistPending=false;
   refreshShroud();dirty=true
  };
  worker.onmessage=({data})=>{
   if(worker!==mistWorker)return;
   if(data.epoch===mistEpoch){
    lit=data.lit;commitShroud();radarKey='';dirty=true
   }
   mistPending=false;
   if(mistNext){sendMist(mistNext);mistNext=null}
  };
  worker.postMessage({setup:true,rays,raySamples,rayEnds,eyeLevel,mistStep,mistSide,coverWidth,coverGround,coverMap})
 }catch(e){mistWorker?.terminate();mistWorker=null}
 finally{if(url)URL.revokeObjectURL(url)}
}
function sendMist(frame){
 if(mistPending){mistNext=frame;return}
 mistPending=true;mistWorker.postMessage(frame)
}
