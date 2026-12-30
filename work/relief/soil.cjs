'use strict';
// Bake material in world XY (no isometric warping, buildings or shadows).
// The same generator is used by the interactive map designer and the five maps.
const fs=require('fs'),path=require('path');
const DIR=path.resolve(__dirname,'../../godot/assets');
const {pathToFileURL}=require('url');
async function soil(page,dir){
 const dest=path.join(dir,'surface3d');
 fs.mkdirSync(dest,{recursive:true});
 const tile=600;
 const n=await page.evaluate(side=>{
  const banks=new Float32Array(Math.ceil(W*4+2)*2),forest=new Float32Array(trees.length*4);
  for(let i=0;i<banks.length;i+=2){let y=i/8-off;banks[i]=river(y);banks[i+1]=waterWidth(y)}
  trees.forEach((t,i)=>forest.set([t.x,t.y,t.h,t.t],4*i));
  const port={postMessage:({image})=>{
   port.g.drawImage(image,2,2,side,side,port.x,port.y,side,side);
   image.close?.()
  }};
  materialPainter(port,surface);
  port.onmessage({data:{setup:true,S,Q,W,N,off,ortho:true,isoZ,zbuf,land,banks,noiseData,seed,parcels,roads,buildings,bridges,forest,tileSize:side}});
  window.diskSoil=(scale,i,j,all)=>{
   const size=all?Math.round(N*scale):side,canvas=surface(size,size);
   port.g=canvas.getContext('2d');
   for(let y=0;y<Math.ceil(size/side);y++)for(let x=0;x<Math.ceil(size/side);x++){
    port.x=x*side;port.y=y*side;
    port.onmessage({data:{i:i+x,j:j+y,key:0,scale}})
   }
   return canvas.toDataURL()
  };
  return N
 },tile);
 const write=(name,data)=>fs.writeFileSync(path.join(dest,name+'.png'),Buffer.from(data.split(',')[1],'base64'));
 const count=Math.min(16,Math.round(n/100)),scale=count*tile/n;
 // Radar parity guards against a change of seed or climate during re-baking.
 const overview=path.join(dir,'top.png');
 if(fs.existsSync(overview)){
  const {PNG}=require('../miniatures/io.cjs'),a=PNG.sync.read(fs.readFileSync(overview));
  const b=PNG.sync.read(Buffer.from((await page.evaluate(()=>window.diskSoil(.625,0,0,true))).split(',')[1],'base64'));
  if(!a.data.equals(b.data))throw Error('Surface mismatch in '+dir)
 }
 write('region',await page.evaluate(r=>window.diskSoil(r,0,0,true),Math.min(2,3200/n)));
 for(let j=0;j<count;j++){
  for(let i=0;i<count;i++)write('page_'+i+'_'+j,await page.evaluate(p=>window.diskSoil(...p),[scale,i,j,false]));
  if(j%4===3)console.log(path.basename(path.dirname(dir)),j+1,'of',count)
 }
 const levels=JSON.parse(fs.readFileSync(path.join(dir,'levels.json'),'utf8'));
 fs.writeFileSync(path.join(dest,'layout.json'),JSON.stringify({extent:n,count,tile,scale,surface_build:levels.surface_build}));
 console.log('land material ready',dir)
}
module.exports=soil;
if(require.main===module)(async()=>{
 const {chromium}=require('playwright');
 const browser=await chromium.launch({executablePath:'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',headless:true});
 const cases=process.argv.length>2?process.argv.slice(2):['crossing','home','west','lake','basin'];
 try{
  for(const area of cases){
   const page=await browser.newPage({viewport:{width:1440,height:900}});
   try{
    await page.goto(pathToFileURL(path.resolve(__dirname,'../v46/沙盘测试.html')).href);
    await page.waitForFunction(()=>detailReady);
    const winter=!['home','crossing'].includes(area);
    const folder=area==='home'?DIR:path.join(DIR,winter?'winter':'',area);
    const dir=path.join(folder,'lod');
    if(winter)await require('../migration/winter.cjs')(page,area);
    if(area==='crossing')await page.evaluate(()=>{amphib=amphib.map(()=>false);prepare(8,52523,1,false,false);reset()});
    const config=area==='crossing'?require('../../godot/assets/crossing/environment.json'):{};
    const map=JSON.parse(fs.readFileSync(path.join(folder,area==='home'?'scenario.json':'map.json'),'utf8'));
    await require('../migration/terrain_layers.cjs')(page,winter,rows=>{
     const orig=JSON.parse(fs.readFileSync(path.join(dir,'landscape.json'),'utf8'));
     if(JSON.stringify(orig.objects.filter(p=>p[2]!==4))!==JSON.stringify(rows.objects))throw Error('landscape mismatch '+area)
    },map,config);
    await soil(page,dir)
   }finally{await page.close()}
  }
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
