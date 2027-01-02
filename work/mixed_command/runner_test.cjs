// Unit-test process boundaries with an in-memory fake child. Never start a game.
'use strict'
const os = require('node:os'), fs = require('node:fs'), path = require('node:path')
const { EventEmitter } = require('node:events')
const assert = require('node:assert/strict')
const mixed=__dirname
const target=fs.mkdtempSync(path.join(__dirname,'.test-'))
const tag=path.basename(target)
let started=0, stopped=0, low=0, cancelled=false
os.setPriority=()=>low++
require('node:child_process').spawn=(file,args,options)=>{
  started++
  assert.equal(options.windowsHide, true)
  assert(args.includes('--sim-serial'))
  const owner=args.find(a=>a.startsWith('--heartbeat=')).slice('--heartbeat='.length)
  assert.equal(fs.readFileSync(owner,'utf8'),String(process.pid))
  assert(!file.includes('_console.exe'))
  const child=new EventEmitter()
  child.pid=777777; child.exitCode=null; child.killed=false
  child.kill=()=>{stopped++;child.killed=true;setImmediate(()=>child.emit('close',null))}
  setImmediate(()=>{
    if(cancelled){process.emit('SIGINT');return}
    fs.writeFileSync(path.join(target,'collection.log'),'header\nJOB 0\nDATA {"side":0}\nJOB 1\nDATA {"side":1}\n')
    child.exitCode=0;child.emit('close',0)
  })
  return child
}
const {collect,parse}=require('./collection.cjs')
const jobs=[0,1].map(i=>({file:i+'.jsonl',args:[1,123,1,5,0,i,0],count:1}))
;(async()=>{
  const first=collect(tag,'study',jobs)
  await assert.rejects(()=>collect(tag,'study',jobs),/active/)
  await first
  assert(!fs.existsSync(path.join(mixed,'.simulation.lock')))
  assert.deepEqual([started,low,stopped],[1,1,0])
  for(let i=0;i<=1;i++)assert.equal(JSON.parse(fs.readFileSync(path.join(target,i+'.jsonl'),'utf8')).side,i)
  const log=path.join(target,'collection.log')
  for(let invalid of ['JOB 0\nDATA {}\n','JOB 0\nDATA {}\nJOB 1\nDATA []\nERROR: bad','JOB 1\nDATA []\nJOB 0\nDATA []','JOB 0\nDATA invalid\nJOB 1\nDATA {}']){
    fs.writeFileSync(log,invalid)
    await assert.rejects(()=>parse(log,jobs))
  }
  cancelled=true
  await assert.rejects(()=>collect(tag,'study',jobs),/stopped/)
  assert.deepEqual([started,low,stopped],[2,2,1])
  assert(!fs.existsSync(path.join(mixed,'.simulation.lock')))
  assert(!fs.readdirSync(target).some(k=>k.startsWith('.owner-')))
  console.log('Passed concurrent rejection, single launch, idle, split, cancellation, 4 malformed collections')
})().catch(err=>{console.error(err);process.exitCode=1}).finally(()=>{
  for(let f of ['0.jsonl','1.jsonl','collection.log']){
    const p=path.join(target,f)
    if(fs.existsSync(p))fs.unlinkSync(p)
  }
  fs.rmdirSync(target)
})
