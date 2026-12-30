'use strict'
// Recreate only the alignment table. Never replace the terrain PNGs, buildings,
// generators' random streams, control points, or pathfinding data.
const {chromium}=require('playwright'),fs=require('node:fs'),path=require('node:path'),{pathToFileURL}=require('node:url')
const chart=require('./chart.cjs'),yard=require('../ingame/freight.cjs')
const assets=path.resolve(__dirname,'../../godot/assets')
const read=name=>JSON.parse(fs.readFileSync(name,'utf8'))
async function survey(browser,{id,folder}){
 const root=path.join(assets,folder,'lod')
 const target=path.join(root,'levels.json')
 const info=read(target),land=read(path.join(root,'landscape.json'))
 const page=await browser.newPage({viewport:{width:1440,height:900}})
 try {
  await page.goto(pathToFileURL(path.resolve(__dirname,'../v46/沙盘测试.html')).href)
  await page.waitForFunction(()=>detailReady)
  if(folder.includes('winter'))await require('../migration/winter.cjs')(page,id)
  if(id==='freight')await yard.install(page)
  if(id==='crossing')await page.evaluate(()=>{amphib=amphib.map(()=>false);prepare(8,52523,1,false,false);reset()})
  const r=await page.evaluate(()=>({N,seed,roads,parcels}))
  if(land.extent!==r.N||land.seed!==r.seed||info.extent!==r.N)throw Error('Geometry mismatch on '+id)
  const ground=chart(r.roads,r.parcels,r.N,id==='freight'?yard.rails:[])
  ground.mask=await page.evaluate(require('./cover.cjs'))
  console.log(id,ground.mask.length,'cover',ground.paths.length,'segments',ground.plots.length,'plots')
  if(!ground.paths.length)throw Error('Missing paths on '+id)
  if(process.argv.includes('--verify')&&JSON.stringify(info.ground)!==JSON.stringify(ground))throw Error('Stale alignments on '+id)
  return [target,JSON.stringify({...info,ground})]
 }finally{await page.close()}
}
// Exercise maximum-size maps without producing 256 redundant page images.
// This runs the same prepare()/raster and alignment code as the offline tool.
async function stress(browser){
 const dest=path.join(__dirname,'local/large')
 fs.mkdirSync(dest,{recursive:true})
 for(const [size,seed,style,old]of [[32,74219,3,false],[32,93452,2,false],[24,52523,1,false],[8,3821,0,true]]){
  const page=await browser.newPage({viewport:{width:1440,height:900}})
  try{
   await page.goto(pathToFileURL(path.resolve(__dirname,'../v46/沙盘测试.html')).href)
   await page.waitForFunction(()=>detailReady)
   const r=await page.evaluate(args=>{
    prepare(...args)
    return {N,roads,parcels}
   },[size,seed,style,old,false])
   const ground=chart(r.roads,r.parcels,r.N)
   ground.mask=await page.evaluate(require('./cover.cjs'))
   console.log('LARGE',size,seed,ground.paths.length,'segments',ground.plots.length,'plots',ground.mask.length,'cover')
   fs.writeFileSync(path.join(dest,'cover-'+seed+'.json'),JSON.stringify({extent:r.N,ground}))
  }finally{await page.close()}
 }
}
async function main(){
 const browser=await chromium.launch({channel:'msedge',headless:true})
 try{
  if(process.argv.includes('--large'))return await stress(browser)
  const jobs=[]
  for(const m of read(path.join(assets,'battlefields.json')))jobs.push(await survey(browser,m))
  if(process.argv.includes('--write'))for(const [name,data]of jobs)fs.writeFileSync(name,data)
 }finally{await browser.close()}
}
main().catch(e=>{console.error(e);process.exitCode=1})
