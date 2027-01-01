// Run from the project root. Each process writes to its own log.
const path=require('node:path'), fs=require('node:fs'), {spawn}=require('node:child_process')
const engine=process.env.GODOT||path.resolve("work/engine/Godot_v4.5.1-stable_win64_console.exe")
const jobs=[]
const [tag="study",start="6201",seeds="8",maps="01234",packs="23",modes="0123456789",limit="180",trace=""]=process.argv.slice(2)
const study=path.join(__dirname,trace==="adaptive"?"control.gd":(["contact","control","assault"].includes(trace)?trace+".gd":"study.gd"))
if(!/^[a-z0-9_-]+$/.test(tag)||![start,seeds,maps,packs,modes,limit].every(x=>/^\d+$/.test(x))||
   +seeds<1||+limit<1||!["","trace","input","contact","control","adaptive","assault"].includes(trace)) throw new Error("check arguments")
const dir=path.join(__dirname,tag)
fs.mkdirSync(dir,{recursive:true})
for(const p of packs)for(const m of maps)for(const s of "01"){
  const file=path.join(dir,[p,m,s].join("-")+".jsonl")
  const args=[p,start,seeds,limit,m,s,modes]
  if(trace=="trace")args.push("--trace")
  if(trace=="input")args.push("--input")
  if(trace=="adaptive")args.push("--adaptive")
  jobs.push({file,args})
}
let done=0
const total=jobs.length
async function take(){
  while(jobs.length){
    const {file,args}=jobs.shift()
    const rows=await new Promise((res,rej)=>{
      const exe=spawn(engine,['--headless','--path','godot','--log-file',file+'.log','--script',study,'--',...args],{windowsHide:true})
      let out='',err=''
      exe.stdout.setEncoding('utf8').on('data',x=>out+=x)
      exe.stderr.setEncoding('utf8').on('data',x=>err+=x)
      exe.once('error',rej)
      exe.on('close',code=>{
        const data=out.split(/\r?\n/).filter(x=>x.startsWith('DATA ')).map(x=>x.slice(5))
        if(code||data.length!==modes.length*Number(seeds)||/ERROR|FAIL|WARNING/i.test(out+err))return rej(new Error(file+' '+err.slice(0,1200)+' '+out.slice(-400)))
        for(const line of data)JSON.parse(line)
        res(data)
      })
    })
    fs.writeFileSync(file,rows.join('\n')+'\n')
    console.log(++done+'/'+total,path.basename(file),rows.length)
  }
}
Promise.all(Array.from({length:4},take)).catch(e=>{jobs.length=0;console.error(e);process.exitCode=1})
