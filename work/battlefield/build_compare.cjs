const fs=require('fs'),path=require('path');
const out=path.resolve(__dirname,'../../outputs/战场重制');
fs.mkdirSync(out,{recursive:true});
const read=(name,enc)=>fs.readFileSync(path.resolve(__dirname,name),enc);
const images=['town','fsr1','fsr2','fsr3','fsr4','fsr5','fsr6'].map(f=>'data:image/png;base64,'+read('shots/'+f+'.png').toString('base64'));
const readBench=resolution=>['','-vulkan','-d3d12'].map(key=>{
 const name='bench-'+resolution+key+'-dense-compare.json', m=JSON.parse(read(name,'utf8'));
 if(m.resolution!=='('+resolution.replace('x',', ')+')'||!m.fine||!m.dense||!m.interleaved)throw Error('incorrect environment '+name);
 if(m.results.length!==14 || m.results.some((r,i)=>r.samples!==240||r.paired!==(i>=7)||r.intermediate_count!==(i>=7?120:0)))throw Error('incomplete '+name);
 console.log(key||'OpenGL',m.on_screen,m.results.map(r=>r.wall_ms_mean.toFixed(2)).join(' '));
 return m
});
const metrics=readBench('1440x900'),panel=readBench('2560x1600');
function collect(driver,trials){

 if(trials.length!==4 || trials.some((t,i)=>t.tick!==110 || t.paired!==(i===1||i===2) || (t.generated>0)!==t.paired || !(t.mean_ms>0 && t.p95_ms>0 && t.total>0)))throw Error('incomplete '+driver);
 const pairs=[false,true].map(paired=>{
  const tt=trials.filter(t=>t.paired===paired);
  const sum=k=>tt.reduce((n,t)=>n+t[k],0);
  return {paired,mean_ms:sum('mean_ms')/tt.length,mean_p95_ms:sum('p95_ms')/tt.length,total:sum('total'),generated:sum('generated')};
 });
 const saved=100*(1-pairs[1].mean_ms/pairs[0].mean_ms);
 console.log(driver,pairs,saved.toFixed(1)+'%');
 return {driver,trials,pairs};
}
const live=['opengl3','vulkan','d3d12'].map(driver=>collect(driver,JSON.parse(read('live-'+driver+'.json','utf8'))));
const panelTrials=JSON.parse(read('live-d3d12-2560x1600-quality.json','utf8'));
if(panelTrials.length!==16)throw Error('incomplete panel trials');
const quality=[0,1,3,5].map(mode=>({mode,name:metrics[2].results[mode].name,...collect('d3d12',panelTrials.filter(t=>t.mode===mode))}));
if(new Set([...live,...quality].flatMap(row=>row.trials.map(t=>t.checksum))).size!==1) throw Error('inconsistent simulation');
fs.writeFileSync(path.join(out,'实测数据.json'),JSON.stringify({device:'RTX 5060 Laptop',driver:'621.47',engine:'Godot 4.5.1',resolution:[1440,900],panelResolution:[2560,1600],vsync:false,dense:metrics,panel,live,quality,panelOrder:panelTrials.map(trial=>[trial.mode,trial.paired])},null,2));
const html=read('compare.html.in','utf8').replace('__PICTURES__',JSON.stringify(images)).replace('__RESULTS__',JSON.stringify([metrics,panel])).replace('__LIVE__',JSON.stringify(live)).replace('__QUALITY__',JSON.stringify(quality));
fs.writeFileSync(path.join(out,'超分对照.html'),html);
