'use strict'
// Re-run only the street survey, leaving terrain pixels and the scenario
// unchanged. Fail on a moved plot, a changed object order or a class change.
const fs=require('node:fs'),path=require('node:path')
const {pathToFileURL}=require('node:url')
const plan=require('./plan.cjs')
const assets=path.resolve(__dirname,'../../godot/assets')
const read=file=>JSON.parse(fs.readFileSync(file,'utf8'))
const jobs=read(path.join(assets,'battlefields.json'))
const root=path.join(__dirname,'local')
function parameters(map,config={}){
 const extra=(config.objects||[]).filter(o=>o.at&&o.size).map(o=>[
  ...o.at.map(k=>k/1.25),o.kind==='house'?1:3,o.variant||0,...o.size.map(k=>k/1.25)])
 return {points:map.points,bases:map.bases,entries:map.entries,freight:map.map_id==='freight',extra}
}
function addNote(area,base,result){
 const houses=result.objects.filter(o=>o[2]===1)
 const old=base.objects.filter(o=>o[2]===1)
 const expanded=houses.filter((o,i)=>o[4]>old[i][4]+.001||o[5]>old[i][5]+.001)
 const vehicles=result.street.filter(o=>o[3]<6)
 const a=houses.map(o=>o[4]*o[5])
 const stats={houses:houses.length,models:new Set(houses.map(o=>o[3])).size,expanded:expanded.length,
   big:a.filter(k=>k>=55).length,largest:Math.max(...a),wrecks:vehicles.length,bodies:result.street.length-vehicles.length}
 console.log(area,JSON.stringify(stats))
 return {stats,expanded}
}
async function survey(browser,{id,folder}){
 const place=path.join(assets,folder),target=path.join(place,'lod/landscape.json')
 const scenario=path.join(place,folder?'map.json':'scenario.json')
 const baseDir=path.join(root,'base',id)
 fs.mkdirSync(baseDir,{recursive:true})
 const file=path.join(baseDir,'landscape.json')
 if(!fs.existsSync(file))fs.copyFileSync(target,file)
 if(!fs.existsSync(path.join(baseDir,'map.json')))fs.copyFileSync(scenario,path.join(baseDir,'map.json'))
 const map=read(scenario),current=read(target)
 if(map.landscape&&JSON.stringify(current)!==JSON.stringify(map.landscape))throw Error(id+' catalogue mismatch')
 const config=map.environment_file?read(path.join(assets,map.environment_file.replace('res://assets/',''))):{}
 const page=await browser.newPage({viewport:{width:1440,height:900}})
 try{
  await page.goto(pathToFileURL(path.resolve(__dirname,'../v46/沙盘测试.html')).href)
  await page.waitForFunction(()=>detailReady)
  const winter=folder.includes('winter')
  if(winter)await require('../migration/winter.cjs')(page,id)
  if(id==='freight')await require('../ingame/freight.cjs').install(page)
  if(id==='crossing')await page.evaluate(()=>{amphib=amphib.map(()=>false);prepare(8,52523,1,false,false);reset()})
  const fresh=await page.evaluate(require('../migration/terrain_layers.cjs').raw,winter)
  if(id==='freight')require('../ingame/freight.cjs').props(fresh)
  const original=read(file)
  const strip=d=>d.objects.filter(o=>o[2]!==4).map(o=>o[2]===1?o.slice(0,3):o)
  if(JSON.stringify(strip(fresh))!==JSON.stringify(strip(current)))throw Error('Survey mismatch '+id)
  // Keep retired rocks, along with all subsequent row numbers.
  const before=fresh.objects.filter(o=>o[2]===1)
  const scene=JSON.parse(JSON.stringify(current))
  let h=0
  scene.objects=scene.objects.map(o=>o[2]===1?before[h++]:o)
  delete scene.street
  const result=await page.evaluate(plan,{district:scene,...parameters(map,config)})
  const report=addNote(id,scene,result)
  if(!report.stats.wrecks||!report.stats.bodies||!report.stats.big)throw Error('Empty layer '+id)
  if(!current.street&&JSON.stringify(original.objects)!==JSON.stringify(scene.objects))throw Error('Unbaked catalogue drift '+id)
  const save=path.join(root,id+'.json')
  fs.writeFileSync(save,JSON.stringify(result))
  return {target,scenario,map,result,report,folder}
 }finally{await page.close()}
}
async function main(){
 const {chromium}=require('playwright')
 const browser=await chromium.launch({executablePath:'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',headless:true})
 try{
  const done=[],notes={}
  for(const entry of jobs){
   const data=await survey(browser,entry)
   done.push(data);notes[entry.id]=data.report
  }
  fs.writeFileSync(path.join(root,'surveys.json'),JSON.stringify(notes,null,1))
  if(process.argv.includes('--write'))for(const {target,scenario,map,result,folder} of done){
   fs.writeFileSync(target,JSON.stringify(result))
   if(folder)fs.writeFileSync(scenario,JSON.stringify({...map,landscape:result}))
  }
  if(process.argv.includes('--verify'))for(const {target,result} of done){
   if(JSON.stringify(read(target))!==JSON.stringify(result))throw Error('Stale city layer '+target)
  }
 }finally{await browser.close()}
}
module.exports={parameters}
if(require.main===module)main().catch(e=>{console.error(e);process.exitCode=1})
