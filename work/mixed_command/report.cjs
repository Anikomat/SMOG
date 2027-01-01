// Compile a standalone, network-free comparison from actual Godot samples.
// All assertions run before output, so an incomplete set cannot look finished.
const fs=require("node:fs"),path=require("node:path"),assert=require("node:assert/strict")
const {read,stats,group,sum,median}=require("./read.cjs")
const main=read("study"),orders=read("commands"),ranges=read("contacts"),traces=read("playback")
const controls=read("controls"),holdout=read("holdout")
const layers=read("layers"),repeat=read("repeat")
const adaptive=read("adaptive")
const grouping=controls.concat(holdout,layers,repeat)
const mappings=["plains","crossing","basin","west","lake","freight","four_lakes","moscow"]
const cases=[...read("audits"),...read("verify")].filter(x=>x.limit===4500)
const out=path.resolve(__dirname,"../../outputs/SMOG-混编指挥研究")
const paired=(list,keys,n,arms,per)=>{
  assert.equal(list.length,n,"sample count")
  const matches=new Map(group(list,keys))
  for(const [id,r] of matches){
    assert.equal(r.length,arms,id)
    assert.equal(new Set(r.map(x=>x.mode)).size,arms,id)
    assert.equal(r[0].seed>0,true)
  }
  for(const [id,rows] of group(list,keys.filter(s=>!["seed","pack","side"].includes(s)).concat("mode")))
    assert.equal(rows.length,per,id)
  return matches
}
const tests=paired(main,["layout","pack","side","seed"],1600,10,32)
paired(orders,["layout","pack","side","seed"],192,6,16)
paired(ranges,["range","layout","side","seed"],576,6,16)
paired(traces,["layout","pack","side","seed"],72,9,4)
paired(cases,["map","income","seed"],16,2,1)
const controlKeys=["layout","pack","side","seed"]
const baseline=paired(controls,controlKeys,960,6,32)
const extra=paired(holdout,controlKeys,576,6,32)
for(const [id,rows] of paired(adaptive,controlKeys,576,3,32)){
  const base=rows.find(x=>x.mode==="single")
  const auto=rows.find(x=>x.mode==="adaptive")
  assert(base&&auto&&rows.some(x=>x.mode==="adaptive_sight"))
  for(const r of rows){
    assert(r.t===180&&r.groups===1&&r.orders===1&&r.seed>=8101&&r.seed<=8108)
    assert(r.price===base.price&&r.inf===base.inf&&r.allies===base.allies)
    assert(["single","layers","stagger"].includes(r.choice))
  }
  if(auto.choice==="single")assert.deepEqual(base,{...auto,mode:"single"},id+" retain original order")
}
for(const [runs,ref] of [[layers,baseline],[repeat,extra]]){
  for(const [id,list] of paired(runs,controlKeys,384,4,32)){
    const single=ref.get(id).find(x=>x.mode==="single")
    for(const r of list){
      assert(r.t===180&&r.groups===1&&r.orders===1)
      assert(r.price===single.price&&r.inf===single.inf&&r.allies===single.allies)
      assert(["layers","stagger","delay","shuttle"].includes(r.mode))
      if(r.mode==="shuttle")assert.equal(r.rode,0)
    }
  }
}
for(const [key,rows]of [...baseline,...extra]){
  assert.equal(rows.every(x=>x.price===rows[0].price&&x.allies===rows[0].allies&&x.inf===rows[0].inf&&x.t===180),true,key)
  for(const row of rows){
    const byRole=["roles","parallel","screen"].includes(row.mode)
    if(byRole)assert.equal(row.rode,0,"unexpected cross-group ride "+key)
    assert.equal(row.groups,row.mode==="single"?1:2)
    assert.equal(row.orders,["single","wings","roles"].includes(row.mode)?1:2)
  }
  if(!baseline.has(key)){
    assert(!tests.has(key)&&rows[0].seed>=7101&&rows[0].seed<=7108,key)
    continue
  }
  assert(!extra.has(key),"overlapping seeds "+key)
  const one=rows.find(x=>x.mode==="single"),live=tests.get(key).find(x=>x.mode==="live")
  for(const k of Object.keys(one))if(k!=="mode"&&k in live)assert.equal(one[k],live[k],key+" single "+k)
}
for(const [key,rows] of tests){
  const live=rows.find(x=>x.mode==="live"),ctrl=rows.find(x=>x.mode==="neutral")
  assert.deepEqual(live,{...ctrl,mode:"live"},key+" observation control")
  for(const r of rows)assert.equal(r.t,180)
}
const playback={}
for(const {frames,units,events,zone,...x} of traces){
  const match=main.find(y=>["seed","mode","side","pack","layout"].every(k=>x[k]===y[k]))
  assert.deepEqual(match,x,"trace metrics differ from batch")
  assert.equal(frames.length,180)
  assert.equal(frames.at(-1)[3].filter((p,i)=>p[2]>0&&units[i][2]!==x.side).length,x.foes)
  frames.forEach((f,i)=>{assert.equal(f[0],i+1);assert.equal(f[3].length,units.length)})
  if(x.side)continue
  const k=x.layout+"-"+x.pack
  playback[k]??={units,zone}
  playback[k][x.mode]={frames,events,capture:x.capture}
}
function bucket(list,fields,convert){
  const result={}
  for(const [k,r]of group(list,fields))result[k]=convert(r)
  return result
}
const totals=(r,names)=>Object.fromEntries(names.split(" ").map(k=>[k,sum(r,k)]))
const results={
  counts:{advances:main.length,commands:orders.length,ranges:ranges.length,neutral:tests.size,verified:traces.length,grouping:controls.length,holdout:holdout.length,repeated:baseline.size,internal:layers.length+repeat.length,adaptive:adaptive.length},
  adaptive:bucket(adaptive,["layout","mode"],r=>({
    n:r.length,cap:median(r.filter(t=>t.capture>=0).map(t=>t.capture)),
    decisions:["single","layers","stagger"].map(k=>r.filter(x=>x.choice===k).length),
    veh:sum(r,"veh")/r.length,...totals(r,"own inf alive allies rode cars visited rifles rifle_hits rescues silent_loss last")
  })),
  grouping:bucket(grouping.flatMap(x=>[{...x,batch:x.seed<7000?"initial":"extra"},{...x,batch:"both"}]),["batch","layout","mode"],r=>({
    n:r.length,groups:r[0].groups,orders:r[0].orders,cap:median(r.filter(t=>t.capture>=0).map(t=>t.capture)),
    veh:sum(r,"veh")/r.length,...totals(r,"own inf alive allies rode cars visited rifles rifle_hits rescues silent_loss last presence together solo")
  })),
  study:bucket(main,["layout","mode"],r=>{
    const s=stats(r)
    return {n:r.length,held:s.own,cap:s.cap,drop:s.drop,veh:s.veh,far:s.far,...totals(r,"allies alive visited inf rifles rifle_hits at_teams rescues first_hit_count no_prior_shot outside_range not_moving first_dead no_response silent_loss support_scans")}
  }),
  packs:bucket(main.filter(x=>x.mode==="live"),["layout","pack"],r=>({n:r.length,...totals(r,"own allies alive inf visited rifles at_teams silent_loss")})),
  orders:bucket(orders,["layout","mode"],r=>({n:r.length,cap:median(r.filter(t=>t.capture>=0).map(t=>t.capture)),...totals(r,"before after dropped car10 car20 own inf")})),
  range:bucket(ranges,["range","layout","mode"],r=>({n:r.length,...totals(r,"inf alive allies carriers rifles at_teams first_hit_count outside_range not_moving no_prior_shot first_dead no_response responded pressured exposed idle upright rescues")})),
  finance:mappings.map(map=>{
    const auto=cases.find(x=>x.map===map&&x.mode==="auto")
    const off=cases.find(x=>x.map===map&&x.mode==="hold")
    assert(auto&&off)
    assert.equal(auto.income,off.income)
    assert.equal(auto.tick,4500)
    assert.equal(off.tick,4500)
    assert.equal(off.cuts.length,0)
    for(const e of auto.cuts){
      assert(e.grace>=100&&e.gap>=1&&e.next_buy===-1&&e.count*2<e.slots,"inspect changed decision "+map)
      assert(e.credit<=e.estimate)
    }
    assert.equal(sum(auto.cuts,"credit"),auto.credited[0]+auto.credited[1])
    return {map,auto,off}
  })
}
const original=results.study["blocks-live"],sight=results.study["blocks-sight"]
assert.equal(original.visited,113)
assert.equal(sight.rifles,55)
const csv=(rs)=>{
  const keys=Object.keys(rs[0])
  const cell=v=>{const str=String(Array.isArray(v)?JSON.stringify(v):v);return '"'+str.replaceAll('"','""')+'"'}
  return "\ufeff"+[keys.join(","),...rs.map(r=>keys.map(k=>cell(r[k])).join(","))].join("\r\n")+"\r\n"
}
const src=fs.readFileSync(path.join(__dirname,"report.html.in"),"utf8")
const json=value=>JSON.stringify(value).replaceAll("<","\\u003c")
assert(src.includes("/*METRICS*/")&&src.includes("/*PLAYBACK*/"))
const html=src.replace("/*METRICS*/",()=>json(results)).replace("/*PLAYBACK*/",()=>json(playback))
fs.mkdirSync(out,{recursive:true})
for(const [file,rows] of Object.entries({advance:main,orders,contact:ranges,grouping,adaptive,finance:cases}))
  fs.writeFileSync(path.join(out,file+".csv"),csv(rows))
fs.writeFileSync(path.join(out,"metrics.json"),JSON.stringify(results,null,2)+"\n")
fs.writeFileSync(path.join(out,"index.html"),html)
console.log(out,results.counts,"matches",cases.length,html.length,"chars")
