// Keep only nearby levels of detail, keyed in projected world space.
const tileSize=384, detailTiles=new Map();
const tileDepth=new WeakMap();
let depthSerial=0,detailRevision=0,depthView=null;
let detailWorker=null,detailFailed=false,detailBusy=false,detailQueue=[],detailTimer=0,detailView='',detailReady=false;
let useLocalPainter=typeof Worker==='undefined'||typeof OffscreenCanvas==='undefined';
// Sandboxed file viewers can disable blob workers. Yield after each tile there.
function localPainter(){
 let frame,stopped=false;
 const port={postMessage:data=>{if(!stopped)channel.onmessage({data})}};
 const channel={
 terminate(){stopped=true;cancelAnimationFrame(frame)},
 postMessage(data){
 let run=()=>{try{port.onmessage({data})}catch(e){channel.onerror(e)}};
 if(data.setup)run();else frame=requestAnimationFrame(run)
 }};
 materialPainter(port,surface);
 return channel
}
function launchPainter(){
 if(useLocalPainter)return localPainter();
 let url=URL.createObjectURL(new Blob(['('+materialPainter.toString()+')()'],{type:'text/javascript'}));
 try{return new Worker(url)}finally{URL.revokeObjectURL(url)}
}
function retryDetail(e){
 clearDetail();
 if(useLocalPainter){detailFailed=true;console.warn('高清地块渲染失败',e.message)}
 else useLocalPainter=true;
 dirty=true
}
function clearDetail(){
 detailRevision++;depthView=null;radarKey='';
 clearTimeout(detailTimer);
 if(detailWorker)detailWorker.terminate();
 detailWorker=null;detailView='';detailBusy=detailFailed=detailReady=false;detailQueue=[];
 for(let tile of detailTiles.values())tile.close?.();
 detailTiles.clear()
}
function dispatchDetail(){
 if(!detailWorker||detailBusy||!detailQueue.length)return;
 let job=detailQueue.shift();detailBusy=job.key;
 detailWorker.postMessage(job)
}
function setupDetail(){
 if(detailWorker||detailFailed)return;
 try{
 let worker=detailWorker=launchPainter();
 worker.onerror=e=>{e.preventDefault?.();if(worker===detailWorker)retryDetail(e)};
 worker.onmessage=e=>{
 let {key,image,depth}=e.data;
 if(worker!==detailWorker){image.close?.();return}
 detailTiles.set(key,image);if(depth)tileDepth.set(image,depth);
 detailRevision++;detailBusy=false;
 if(!detailQueue.length)dirty=true;
 dispatchDetail()
 };
 let banks=new Float32Array(Math.ceil(W*4+2)*2);
 for(let i=0;i<banks.length;i+=2){let y=i/8-off;banks[i]=river(y);banks[i+1]=waterWidth(y)}
 let forest=new Float32Array(trees.length*4);
 for(let i=0;i<trees.length;i++){let t=trees[i];forest[4*i]=t.x;forest[4*i+1]=t.y;forest[4*i+2]=t.h;forest[4*i+3]=t.t}
 worker.postMessage({setup:true,S,Q,W,N,off,ortho,isoZ,zbuf,land,banks,noiseData,seed,parcels,roads,buildings,bridges,forest,tileSize},[forest.buffer,banks.buffer])
 }catch(err){retryDetail(err)}
}
function drawDetail(){
 if(detailFailed||!w||!h)return false;
 const level=clamp(Math.round(Math.log(sx*pixelRatio)/Math.log(1.45)),-5,8),scale=1.45**level;
 const size=tileSize/scale,px=sx*size;
 const a=floor(-ox/px),b=floor((w-ox-.001)/px),d=floor(-oy/px),e=floor((h-oy-.001)/px);
 const viewKey=[level,a,b,d,e].join(':');
 depthView={id:++depthSerial,a,d,columns:b-a+1,rows:e-d+1,scale,data:[]};
 let list=[],missing=[];
 for(let j=d;j<=e;j++)for(let i=a;i<=b;i++){
 let key=[level,i,j].join(':'),image=detailTiles.get(key);
 if(image){list.push({image,key,i,j});depthView.data[(j-d)*depthView.columns+i-a]=tileDepth.get(image)}
 else missing.push({key,i,j,scale})
 }
 if(detailView!==viewKey){
 let moving=detailView.startsWith(level+':');
 detailView=viewKey;
 clearTimeout(detailTimer);
 for(let t of list){detailTiles.delete(t.key);detailTiles.set(t.key,t.image)}
 let budget=Math.max(72,list.length+missing.length+18);
 while(detailTiles.size+missing.length>budget){
 let k=detailTiles.keys().next().value;detailTiles.get(k).close?.();detailTiles.delete(k)
 }
 detailQueue=[];
 if(missing.length){
 let start=()=>{
 setupDetail();
 let cost=t=>(t.i-(a+b)*.5)**2+(t.j-(d+e)*.5)**2;
 detailQueue=missing.filter(t=>t.key!==detailBusy&&!detailTiles.has(t.key)).sort((x,y)=>cost(x)-cost(y));
 dispatchDetail()
 };
 if(moving&&detailWorker)start();else detailTimer=setTimeout(start,65)
 }
 }
 detailReady=!missing.length;
 if(missing.length){
 if(!detailTiles.size)return false;
 c.drawImage(board,ox-(ortho?off:W)*sx,oy-off*sx,(ortho?W:2*W)*sx,W*sx);
 // Reuse the nearest available resolution while the requested one is loading.
 for(let k of [-3,3,-2,2,-1,1]){
 let z=level+k,step=sx/(1.45**z),tile=tileSize*step,m=step*2;
 for(let key of detailTiles.keys()){
 if(!key.startsWith(z+':'))continue;
 let [,i,j]=key.split(':'),x=ox+i*tile,y=oy+j*tile;
 if(x>w||y>h||x+tile<0||y+tile<0)continue;
 c.drawImage(detailTiles.get(key),x-m,y-m,tile+2*m,tile+2*m)
 }}
 }
 // Overlapping two-pixel gutters avoid hairline cracks at fractional pan/zoom.
 let gap=sx/scale*2;
 for(let t of list)c.drawImage(t.image,ox+t.i*px-gap,oy+t.j*px-gap,px+gap*2,px+gap*2);
 return true
}
