'use strict'
// Gather only reproducible evidence. Check private logs locally, keep their
// paths and the isolated player profiles out of the release and the report.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict'),sharp=require('sharp')
const {createHash}=require('node:crypto')
const root=path.resolve(__dirname,'../..')
const read=name=>fs.readFileSync(path.resolve(root,name),'utf8').replace(/\r/g,'')
const local=name=>'work/ground/local/'+name
const json=name=>JSON.parse(read(name))
const sha=data=>createHash('sha256').update(data).digest('hex')
async function asset(name){
 const file=path.resolve(root,name),hash=createHash('sha256')
 for await(const buf of fs.createReadStream(file))hash.update(buf)
 return {bytes:fs.statSync(file).size,sha256:hash.digest('hex')}
}
function ok(text){
 assert(!/^ERROR|^WARNING|^FAIL |SCRIPT ERROR|SHADER ERROR|^QA_FAIL|failures [1-9]/m.test(text))
 return text
}
function match(text,re){
 const m=re.exec(text)
 assert(m,'Missing '+re)
 return m.slice(1)
}
function run(name){
 const data=ok(read(local('release/'+name+'.log')))
 assert(read(local('release/'+name+'.txt')).includes('Process exited 0 in '))
 return data
}
async function main(){
 const result={date:'2026-12-30',engine:'Godot 4.5.1 • Windows x64'}
 const zip=await asset('outputs/试玩包/Windows-x64.zip')
 assert.deepEqual(zip,await asset('work/delivery/Windows-x64.zip'))
 const exe=await asset(local('unpacked/Play.exe'))
 assert.deepEqual(exe,await asset('work/delivery/dist/Play.exe'))
 const previous=await asset('archived/2026-12-30-地表更新前/Windows-x64.zip')
 const old=await asset(local('preupdate/Play.exe'))
 const manifest=json('work/delivery/manifest.json')
 const raw=Object.keys(manifest).filter(name=>/^assets\/.*\.(png|json|bin)$/.test(name))
 const layers=raw.filter(name=>name.includes('grain_'))
 assert.equal(layers.length,9)
 for(const name of [...layers,...raw.filter(name=>name.endsWith('/levels.json'))]){
  assert.equal((await asset('godot/'+name)).sha256,manifest[name])
 }
 result.windows={zip,exe,previous,previousExe:old,extraZipBytes:zip.bytes-previous.bytes}
 result.ground={mippedLayers:layers.length,sharedRGBA8Bytes:9*4*(4**11-1)/3}
 const qa=run('ground')
 const maps={}
 for(const [,key,...vals] of qa.matchAll(/^GROUND_MAP (\w+) paths (\d+) plots (\d+) entries (\d+) peak (\d+) clipped (\d+) bytes (\d+)/gm)){
  const [paths,plots,entries,peak,clipped,bytes]=vals.map(Number)
  assert.equal(clipped,0)
  maps[key]={paths,plots,entries,peak,clipped,bytes}
 }
 assert.equal(Object.keys(maps).length,6)
 result.ground.maps=maps
 const stress=ok(read(local('ground_layout.log')))
 const large=[]
 for(const [,key,...vals] of stress.matchAll(/^SURVEY (\d+) paths (\d+) plots (\d+) entries (\d+) peak (\d+) clipped (\d+)/gm)){
  const [paths,plots,entries,peak,clipped]=vals.map(Number)
  const sourceExtent=json(local('large/cover-'+key+'.json')).extent
  const displayKm=sourceExtent*1.25/100
  assert.equal(clipped,0)
  large.push({displayKm,sourceExtent,seed:Number(key),paths,plots,entries,peak,clipped})
 }
 assert.equal(large.length,4)
 result.layoutTest={checks:Number(match(stress,/GROUND LAYOUT checks (\d+) records \d+ failures 0/)[0]),additionalTables:large}
 const suites={}
 for(const name of ['ground3_v1','ground2_v1','ground_gl3','ground_gl2','ground_head']){
  const lines=ok(read('work/ingame/local/'+name+'.log')).trim().split('\n')
  assert(lines.length&&lines.every(line=>line.includes(' OK ')))
  suites[name]=lines.map(line=>line.split(' ')[0])
 }
 result.suites=suites
 const checks={}
 for(const [name,log]of Object.entries({vk3d:read(local('surface-3d.log')),vk2d:read(local('surface-2d.log')),
  gl3d:read(local('surface_gl-3d.log')),gl2d:read(local('surface_gl-2d.log')),releaseVulkan:qa,releaseGL:run('ground-gl'),reference:run('previous')})){
  checks[name]=Number(match(ok(log),/GROUND checks (\d+) scenes 24 failures 0/)[0])
 }
 result.camera={scenes:24,checks}
 const differences={}
 for(const [,key]of qa.matchAll(/^MATERIAL (\w+) /gm)){
  const [a,b]=await Promise.all(['previous','ground'].map(name=>sharp(path.join(root,'work/delivery/qa-'+name+'/ground/'+key+'.png')).removeAlpha().raw().toBuffer()))
  assert.equal(a.length,b.length)
  assert.equal(a.length,1280*720*3)
  let sum=0
  for(let j=0;j<a.length;j++)sum+=Math.abs(a[j]-b[j])
  if(key==='far')assert.equal(sum,0)
  else assert(sum>0)
  differences[key]=Number((sum/a.length).toFixed(5))
 }
 assert.equal(Object.keys(differences).length,24)
 result.camera.meanAbsoluteRGB8Difference=differences
 const benchmarks=ok(read(local('benchmark1-3d.log')))
 const medians={}
 for(const [,key,on,ms]of benchmarks.matchAll(/^GROUND_BENCH (\w+) enabled ([01]) frames 108 median ([\d.]+)/gm)){
  const rows=medians[key]??={off:[],on:[]}
  rows[on==='1'?'on':'off'].push(Number(ms))
 }
 assert.equal(Object.keys(medians).length,3)
 result.pan={device:'RTX 5060 Laptop GPU',backend:'Vulkan mobile',field:[1300,900],framesPerPass:108,medianFrameMs:medians}
 const modes=['smoke','stress','full','large','gl','play','losses','losses-gl','match']
 const log=Object.fromEntries(modes.map(k=>[k,run(k)]))
 for(const k of ['stress','full','large','gl','match'])assert(log[k].includes('QA_DONE issues=0'))
 for(const k of ['losses','losses-gl'])assert(log[k].includes('FIELD LOSSES checks 82 failures 0'))
 const custom=match(log.full,/QA_GROUND custom paths (\d+) plots (\d+) peak (\d+) clipped 0/).map(Number)
 const [extent,sourceExtent,plots]=match(log.large,/QA_MAXIMUM (\d+) source (\d+) plots (\d+)/).map(Number)
 const mapDir=path.join(root,'work/delivery/qa-large/profile/Roaming/Godot/app_userdata/SMOG')
 const baked=['mapA','mapB'].map(name=>path.join(mapDir,name,'lod/levels.json')).find(name=>fs.existsSync(name)&&json(name).extent===sourceExtent)
 assert(baked)
 assert.equal(sha(JSON.stringify(json(baked).ground)),sha(JSON.stringify(json(local('large/cover-93452.json')).ground)))
 for(const site of [1050,2080,3070])assert(fs.existsSync(path.join(root,'work/delivery/qa-large/detail'+site+'.png')))
 const maximum={displayKm:extent/100,sourceExtent,seed:93452,plots,identicalToGenerator:true,sampledViews:3}
 const reference=json(local('generated/lod/levels.json')).ground
 const miniDir=path.join(root,'work/delivery/qa-full/profile/Roaming/Godot/app_userdata/SMOG')
 const pair=['mapA','mapB'].map(name=>{
  const dir=path.join(miniDir,name)
  assert.equal(json(path.join(dir,'map.json')).seed,74219)
  return json(path.join(dir,'lod/levels.json')).ground
 })
 assert.equal(pair.filter(Boolean).length,1)
 assert.deepEqual(pair.find(Boolean),reference)
 assert.equal(reference.paths.length,custom[0])
 assert.equal(reference.plots.length,custom[1])
 const legacyLoadChecks={}
 for(const [mode,file] of Object.entries({vulkan3d:'3d',vulkan2d:'2d',gl3d:'gl-3d',gl2d:'gl-2d'})){
  const report=ok(read(local('custom-'+file+'.log')))
  const [baseline,alignment]=match(report,/CUSTOM baseline difference ([\d.]+) alignment difference ([\d.]+)/).map(Number)
  assert.equal(baseline,0)
  assert(alignment>.5)
  legacyLoadChecks[mode]=Number(match(report,/GROUND CUSTOM checks (\d+) failures 0/)[0])
 }
 const orders=text=>text.match(/^(?:ORDER LINE|PLAY STEP|FIELD ORDERS 1350).+$/gm)
 const manual=orders(log.play)
 assert.equal(manual.length,8)
 for(const name of ['ground3_v1','ground2_v1'])assert.deepEqual(manual,orders(read('work/pixels/logs/'+name+'-field_orders.log')))
 const [ticks,winner,blue,red]=match(log.match,/QA_VICTORY (\d+) winner (\d+) scores \[(\d+), (\d+)\]/).map(Number)
 const [fallen,retained]=match(log.match,/QA_CASUALTIES (\d+) recorded, (\d+) retained/).map(Number)
 const targetStep=Number(match(log.match,/QA_TARGET (\d+) selected flight 3 AA corners 4/)[0])
 result.releaseTests={modes,maximum,generated:{displayKm:10,seed:74219,paths:custom[0],plots:custom[1],peak:custom[2],clipped:0,identicalToGenerator:true,legacyLoadChecks},
  opening:{ticks:1350,records:manual.length,sha256:sha(manual.join('\n')),final:manual.at(-1)},
  freight:{ticks,winner,scores:[blue,red],fallen,retained,targetStep}}
 const film=json(local('reel/audit.json'))
 const video=await asset('outputs/地表细节/SMOG-近景地表.mp4')
 assert.equal(film.sha256,video.sha256)
 result.outputs={film,viewer:await asset('outputs/地表细节/SMOG-地表对照.html'),plate:await asset('outputs/地表细节/近景对照.png')}
 fs.writeFileSync(path.join(__dirname,'verification.json'),JSON.stringify(result,null,2)+'\n')
 console.log(result.windows.zip,result.releaseTests.freight,result.camera.checks)
}
main().catch(e=>{console.error(e);process.exitCode=1})
