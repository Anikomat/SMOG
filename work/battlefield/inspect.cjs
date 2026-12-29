const fs=require("fs"),path=require("path"),{chromium}=require("playwright"),{pathToFileURL}=require("url");
(async()=>{
const browser=await chromium.launch({executablePath:'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',headless:true});
try{
 const page=await browser.newPage({viewport:{width:1440,height:900}});
 await page.goto(pathToFileURL(path.resolve(__dirname,"../v46/沙盘测试.html")).href);
 await page.waitForFunction(()=>detailReady);
 for(const map of ['home','basin','lake','west']){
 const def=map==='home',src=require(path.resolve('godot/assets/',def?'scenario.json':'winter/'+map+'/map.json'));
 if(!def)await require('../migration/winter.cjs')(page,map)
 const info=await page.evaluate(src=>{
 const grid=[],stats=[],cover={},hits={};
 const add=(t,o)=>{const x=Math.floor((o.x+(o.w||0)*.5)/8),y=Math.floor((o.y+(o.d||0)*.5)/8),k=x+y*(N/8),j=src.grid[k];cover[t+j]=(cover[t+j]||0)+1;hits[k]=1};
 for(let y=4;y<N;y+=8)for(let x=4;x<N;x+=8){const t=tileAt(P(x,y));grid.push(t);stats[t]=(stats[t]||0)+1}
 trees.forEach(t=>add('t',t));buildings.forEach(t=>add('h',t));
 const missing={};src.grid.forEach((v,i)=>{if(!hits[i]&&v>=2&&v<=3)missing[v]=(missing[v]||0)+1})
 return {N,seed,biome,oldSeed:src.seed,stats,nTrees:trees.length,nHouses:buildings.length,nBridges:bridges.length,b:bridges.slice(0,2),cover,missing,painter:materialPainter.toString().includes("scatter(g,X,Y,L/scale,scale);"),gridDiff:grid.filter((t,i)=>t!==src.grid[i]).length,tree:trees[2],building:buildings[1]}
 },src)
 console.log(map,info)
 }
}finally{await browser.close()}})()