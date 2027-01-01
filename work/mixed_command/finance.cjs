// node work/mixed_command/finance.cjs <tag> [map,seed,cash,income,minutes ...]
const path=require("node:path"),fs=require("node:fs"),{spawn}=require("node:child_process")
const engine=process.env.GODOT||path.resolve("work/engine/Godot_v4.5.1-stable_win64_console.exe")
const [tag="audits",...specs]=process.argv.slice(2)
if(!/^[a-z0-9_-]+$/.test(tag))throw new Error("tag")
const dir=path.join(__dirname,tag)
fs.mkdirSync(dir,{recursive:true})
const defaults=["plains,711,2160,1,15","freight,712,2160,0.1,15","west,713,2160,0,15","moscow,714,2160,0.25,15"]
const jobs=(specs.length?specs:defaults).flatMap(s=>{
  if(!/^[a-z_]+,\d+,\d+,[\d.]+,\d+$/.test(s))throw new Error(s)
  const [map,seed,...args]=s.split(",")
  return ["auto","hold"].map(mode=>[map,seed,mode,...args])
})
async function worker(){
  while(jobs.length){
    const args=jobs.shift(),file=path.join(dir,args.join("-")+".jsonl")
    const row=await new Promise((resolve,reject)=>{
      const cp=spawn(engine,["--headless","--path","godot","--log-file",file+".log","--script",path.join(__dirname,"finance.gd"),"--",...args],{windowsHide:true})
      let out="",err=""
      cp.stdout.setEncoding("utf8").on("data",v=>out+=v)
      cp.stderr.setEncoding("utf8").on("data",v=>err+=v)
      cp.on("error",reject)
      cp.on("close",code=>{
        const line=out.split(/\r?\n/).find(x=>x.startsWith("DATA "))
        if(code||!line||/error:|warning:|fail /i.test(out+err))return reject(Error(file+" "+code+" "+err.slice(0,900)+" "+out.slice(-240)))
        resolve(JSON.parse(line.slice(5)))
      })
    })
    fs.writeFileSync(file,JSON.stringify(row)+"\n")
    console.log(args.join(" "),row.tick,row.vp,row.cuts.length,"cuts",row.mean_gap,"mean gap",row.weak_seconds,"weak",row.ms,"ms")
  }
}
Promise.all(Array.from({length:2},worker)).catch(e=>{jobs.length=0; console.error(e);process.exitCode=1})
