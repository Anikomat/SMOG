// Matched observations. A 180 s snapshot of a 540 s fight is not a second seed.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict')
const {read,group,sum}=require('./read.cjs')
const root=path.resolve(__dirname,'../..')
const out=path.join(root,'outputs/SMOG-混编接敌')
const current=process.argv.includes('--current')
const indices=current?[1]:[0,1]
const titles=Object.fromEntries(require('../../godot/assets/battlefields.json').map(m=>[m.id,m.title]))
const output=[['试验','地形或地图','进攻编成或命令','起点距目标约米','观察上限秒','版本','局数',
  '普通班总数','普通班开火','普通班开火率','普通班命中','普通班命中率','普通班经过掩护后开火',
  '普通班首发前在射程外被命中','普通班首发前在射程外被命中占比','普通班未开火全灭','普通班未开火全灭占比',
  '全部步兵班','全部开火班','全部未开火全灭班','徒步到过点班','起始步兵人数','结束步兵人数',
  '载车被毁紧急脱离次数','结束占点局数','受击超射程后未移动且未卧倒班秒','种子',
  '普通班向步兵射击','普通班以反坦克武器射击非步兵','普通班未开火全灭时乘车','普通班未开火全灭于紧急脱离',
  '普通班未开火全灭时已离车','其中最后伤害来自直射武器','普通班未开火全灭且未观察到乘车','普通班未开火全灭状态不明',
  '普通班首发前超射程受击后停留班秒','其中连续停留至少一秒的班','其中连续停留至少三秒的班',
  '普通班未开火全灭末次伤害为炮弹','普通班未开火全灭末次伤害为核爆','普通班未开火全灭末次伤害为其他类型']]
const terrain={clear:'空地无敌军',field:'开阔地阻击',grove:'横向林带',blocks:'街区',armor:'开阔地重装阻击',
  open:'开阔地',north:'北侧林带',south:'南侧林带',street:'房屋间隙',mixed:'北侧林带与混编守军',
  near:'近距接敌',empty:'空地无敌军',wall:'建筑遮挡',advance:'开阔地',stop:'开阔地',side:'侧面林带'}
const forces=['坦克与徒步班','坦克与载人步战车','坦克与乘班车步兵']
const pairs=[
  ['active','单群推进',6201,160,180],
  ['holdout','单群推进复测',7101,96,180],
  ['near','接敌与停止',6301,96,60],
  ['near_full','开阔地接敌',6301,48,600],
  ['cover','掩护与重装阻击',6401,144,480],
  ['wings','步坦协同',7601,384,180],
  ['end','步坦协同',7601,144,540],
  ['patrol','步坦协同',7601,16,1200]]
const versions=['改动前','当前']
const pct=(n,d)=>d?(100*n/d).toFixed(2)+'%':''
function paired(a,b,n,key){
  for(const arr of [a,b]){
    assert.equal(arr.length,n)
    assert.equal(new Set(arr.map(key)).size,n,'重复样本')
  }
  assert.deepEqual(a.map(key).sort(),b.map(key).sort(),'样本未配对')
}
function emit(label,scene,pack,dist,t,version,r,seed,live=false){
  const basic=!live&&r[0].tempo!==undefined
  const fixed=!live&&r[0].range!==undefined
  const amount=k=>r.every(x=>Number.isFinite(x[k]))?sum(r,k):''
  const all=amount(live?'initial':'inf')
  // Both 12-unit packs and the four-BMP group contain one missile team.
  const ordinary=live?amount('rifle'):all-(basic?0:r.length)
  const fire=amount(live?'ordinary_fire':basic?'fires':'rifles')
  const hit=amount(live?'ordinary_hit':basic?'hits':'rifle_hits')
  const total=live?amount('fire'):fixed?fire+amount('at_teams'):amount('fires')
  assert.ok([all,ordinary,fire,hit,total].every(Number.isInteger))
  assert.ok(all>=ordinary&&ordinary>=fire&&fire>=hit&&all>=total&&total>=fire)
  const silent=amount('ordinary_silent'),overmatched=amount('ordinary_overmatched')
  if(live) assert.ok(Number.isInteger(silent)&&Number.isInteger(overmatched)&&silent<=ordinary-fire&&overmatched<=ordinary)
  const loss=key=>live&&r.every(x=>x.loss_state)?r.reduce((n,x)=>n+x.loss_state[key],0):''
  const cause=key=>live&&r.every(x=>x.loss_kind)?r.reduce((n,x)=>n+(x.loss_kind[key]??0),0):''
  const dwell=amount('outside_ticks')
  output.push([label,scene,pack,dist,t,version,r.length,ordinary,fire,pct(fire,ordinary),hit,pct(hit,ordinary),
    amount('then_fire'),overmatched,live?pct(overmatched,ordinary):'',silent,live?pct(silent,ordinary):'',all,total,amount(live?'silent':'silent_loss'),
    amount(basic?'arrived':'visited'),amount('allies'),amount('alive'),amount('rescues'),amount('own'),
    fixed?sum(r,'upright')/5:'',seed,amount('ordinary_soft'),amount('ordinary_against_armor'),
    loss('aboard'),loss('bailout'),loss('after'),amount('loss_direct_after'),loss('never'),loss('unknown'),
    dwell===''?'':dwell/5,amount('outside_1s'),amount('outside_3s'),
    cause('shell'),cause('nuclear'),cause('shell')===''?'':silent-cause('shell')-cause('nuclear')])
  assert.equal(output.at(-1).length,output[0].length)
}
let count=0
for(const [tag,label,start,n,t] of pairs){
  const data=indices.map(i=>read(tag+'_'+(i?'engaged':'before')))
  paired(data[0],data.at(-1),n,x=>[x.seed,x.side,x.layout,x.pack,x.range,x.mode,x.tempo,x.t,x.inf,x.allies].join('|'))
  count+=n
  const key=x=>[x.layout,x.range,x.pack].join('|')
  for(const [id,rows] of group(data[0],['layout','range','pack'])){
    const x=rows[0],basic=x.tempo!==undefined,fixed=x.range!==undefined
    const pack=basic?forces[x.pack]:fixed?(x.layout==='stop'?'四辆载人步战车，第2秒停止':'四辆载人步战车，继续推进'):'12单位编制 '+(x.pack===2?'甲':'乙')
    const dist=basic?(x.layout==='near'?256:x.pack===0?536:1108):x.range??1160
    for(const [pos,i] of indices.entries()){
      const r=data[pos].filter(y=>key(y)===key(x))
      assert.equal(r.length,16,id)
      assert.ok(terrain[x.layout]&&pack)
      assert.ok(r.every(y=>y.t===t&&y.seed>=start&&y.seed<start+8&&[0,1].includes(y.side)&&
        (basic?y.tempo===1:y.mode==='live')))
      emit(label,terrain[x.layout],pack,dist,t,versions[i],r,start+' 至 '+(start+7))
    }
  }
}
function maps(tag){
  const f=path.join(__dirname,'audits',tag+'.log')
  return fs.readFileSync(f,'utf8').replace(/^\uFEFF/,'').split(/\r?\n/)
    .filter(x=>x.startsWith('DATA ')).map(x=>JSON.parse(x.slice(5)))
}
const runs=['official','extra'].map(tag=>{
  const pair=indices.map(i=>maps(tag+'_'+(i?'engaged':'old')))
  paired(pair[0],pair.at(-1),8,x=>[x.map,x.seed].join('|'))
  for(const list of pair) assert.deepEqual(list.map(x=>x.map).sort(),Object.keys(titles).sort())
  for(const row of pair.flat()){
    assert.ok((row.time===4500||row.winner>=0)&&row.time<=4500)
    assert.equal(row.seed===270101,tag==='extra')
    assert.ok(row.ordinary_soft<=row.ordinary_fire&&row.ordinary_against_armor<=row.ordinary_fire)
    if(row.loss_state){
      assert.equal(Object.values(row.loss_state).reduce((a,b)=>a+b,0),row.ordinary_silent)
      assert.equal(Object.values(row.loss_kind).reduce((a,b)=>a+b,0),row.ordinary_silent)
      assert.ok(row.loss_direct_after<=row.loss_state.after)
      assert.ok(row.outside_3s<=row.outside_1s&&row.outside_1s<=row.outside_stationary&&row.outside_stationary<=row.ordinary_overmatched)
    }
  }
  return pair
})
for(const map of ['',...Object.keys(titles)]){
  for(const [pos,i] of indices.entries()){
    const r=runs.flatMap(pair=>pair[pos]).filter(x=>!map||x.map===map)
    const name=map?titles[map]:'八图合计'
    emit('正式地图',name,'双方 AI，正常经济','',900,versions[i],r,map?r.map(x=>x.seed).join('、'):'各图默认与 270101',true)
    if(!map) console.log(versions[i],r.length,'ordinary fire / hit / silent / total',...['ordinary_fire','ordinary_hit','ordinary_silent','rifle'].map(k=>sum(r,k)))
  }
}
const quote=v=>'"'+String(v).replaceAll('"','""')+'"'
fs.mkdirSync(out,{recursive:true})
const filename=current?'混编接敌现状.csv':'混编接敌对照.csv'
fs.writeFileSync(path.join(out,filename),'\uFEFF'+output.map(r=>r.map(quote).join(',')).join('\r\n')+'\r\n')
console.log(filename,count,'controlled scenarios and 16 maps per version,',output.length-1,'summary rows')
// Optional local viewing page. Keep the historical report and shipping game separate.
if(process.argv.includes('--review')){
  assert.ok(!current,'The comparison needs both versions')
  const clips=['SMOG-乘车展开-2x.mp4','SMOG-河湾货场-一次推进-5x.mp4']
  for(const f of [...clips,'SMOG-射程提示.jpg']) assert.ok(fs.statSync(path.join(out,f)).size>0,f)
  const maps=output.slice(1).filter(r=>r[0]==='正式地图').map(row=>Object.fromEntries(output[0].map((k,i)=>[k,row[i]])))
  assert.equal(maps.length,18)
  const template=fs.readFileSync(path.join(__dirname,'debrief.html.in'),'utf8')
  const data=JSON.stringify({maps,clips}).replaceAll('<','\\u003c')
  fs.writeFileSync(path.join(out,'index.html'),template.replace('/*DATA*/',()=>data))
}
