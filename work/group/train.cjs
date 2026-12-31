// Run from the project root. Only replace the shipped policy after validation.
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const { spawn } = require('node:child_process')
const exe = process.env.GODOT || 'work/engine/Godot_v4.5.1-stable_win64_console.exe'
const workers = Math.max(1, Math.min(6, os.availableParallelism() - 2))
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'smog-groups-'))
const initial = [[.62,84,12],[1,54,18],[1.55,19,33],[.66,27,88],[1,62,65],[1.5,96,25]]
// Constrained search keeps all tiers distinct even with noisy small samples.
const pools = [
  [[.41,92,9],[.74,68,14],[.53,75,11],[.69,89,10]],
  [[.85,59,15],[1.14,42,23],[.92,46,20],[1.06,57,22]],
  [[1.9,10,44],[1.33,17,30],[1.72,14,39],[1.42,11,37]],
  [[.55,17,100],[.77,32,75],[.62,23,95],[.71,18,79]],
  [[.94,50,52],[1.06,68,59],[1,46,67],[.98,58,46]],
  [[1.32,82,38],[1.75,118,13],[1.6,87,21],[1.41,105,35]]
]
const mean = rows => rows[0].map((_,j) => rows.reduce((s,r)=>s+r[j],0)/rows.length)
const round = x => +x.toFixed(5)
const dot = (a,b) => a.reduce((s,v,i)=>s+v*b[i],0)
// damage, surviving health, integrated progress, ever reached, on station
const utility = [[.48,.38,.1,.02,.02],[.24,.24,.23,.14,.15],[.06,.1,.29,.26,.29]]
function score(metrics, axis, level) {
  if (!axis) return dot(utility[level], metrics)
  const w = [.58,.38,.46][level]
  return w*metrics[5+level] + (1-w)*dot(utility[1], metrics)
}
async function run(jobs) {
  let done=0
  const output=[]
  console.log('Simulating',jobs.length,'battles on',workers,'workers')
  await Promise.all(Array.from({length:workers}, (_,i)=>new Promise((resolve,reject)=>{
    const file = path.join(dir, i+'.json')
    const batch=jobs.filter((_,j)=>j%workers===i)
    fs.writeFileSync(file,JSON.stringify(batch))
    const child=spawn(exe,['--headless','--path','godot','-s','res://tests/group_training.gd','--quit-after','2','--',file,'--sim-serial'],{windowsHide:true})
    let buffer='', errors='', n=0
    child.on('error',reject)
    child.stderr.on('data',x=>{errors+=x})
    child.stdout.on('data',x=>{
      const lines=(buffer+x).split('\n')
      buffer=lines.pop()
      for (const line of lines) if(line.startsWith('RESULT ')){
        const [id,result]=JSON.parse(line.slice(7))
        output[id]=result
        n++
        if(++done%60===0) console.log('finished',done)
      }
    })
    child.on('exit',code=>{if (code) console.error('exit',code)})
    child.on('close',code=>{
      fs.unlinkSync(file)
      if(code || errors.includes('ERROR') || n!==batch.length) reject(Error(errors.slice(0,1000)+' completed '+n))
      else resolve()
    })
  })))
  return output
}
async function fit() {
  const jobs=[], groups=[]
  // Paired comparisons. Vary the other control across all three levels.
  for(let i=0;i<6;i++){
    const axis=+(i>=3), level=i%3
    const cases=[]
    for(const row of [initial[i],...pools[i]]){
      const rows=structuredClone(initial)
      rows[i]=row
      const ids=[]
      for(let k=0;k<36;k++){
        const other=(k+Math.floor(k/6))%3
        ids.push(jobs.length)
        jobs.push([jobs.length,k,axis?other:level,axis?level:other,rows])
      }
      cases.push({row,ids})
    }
    groups.push(cases)
  }
  const output=await run(jobs)
  const fit = groups.map((cases,i)=>cases.map(({row,ids})=>{
    const metrics=mean(ids.map(id=>output[id]))
    return {row,score:round(score(metrics,+(i>=3),i%3)),metrics:metrics.map(round)}
  }))
  const rows=fit.map(cases=>cases.reduce((a,b)=>a.score>=b.score?a:b).row)
  console.log('Selected',rows,fit.map(c=>c.map(v=>v.score)))
  const model={schema:'group-1',rows}
  fs.writeFileSync(path.join(__dirname,'candidate.json'),JSON.stringify(model,null,2)+'\n')
  fs.writeFileSync(path.join(dir,'scores.json'),JSON.stringify(fit))
  return model
}
async function evaluate(model) {
  const jobs=[]
  for (let t=0;t<3;t++) for(let d=0;d<3;d++) for (let k=90;k<114;k++) {
    jobs.push([jobs.length,k,t,d,model.rows])
  }
  const output=await run(jobs)
  const result=[]
  for (let i=0;i<6;i++){
    const axis=+(i>=3), level=i%3
    const metrics=mean(output.filter((_,j)=>jobs[j][2+axis]===level))
    result.push({level:i,metrics:metrics.map(round),score:round(score(metrics,axis,level))})
  }
  console.log('Held out',JSON.stringify(result))
  fs.writeFileSync(path.join(dir,'validation.json'),JSON.stringify({jobs,output,result}))
}
async function main(){
  console.log('Logs',dir)
  const model = process.argv[2] ? JSON.parse(fs.readFileSync(process.argv[2])) : await fit()
  await evaluate(model)
}
main().catch(e=>{console.error(e);process.exitCode=1})
