const fs=require("fs"),path=require("path"),{chromium}=require("playwright"),{pathToFileURL}=require("url");
(async()=>{
const b=await chromium.launch({executablePath:'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',headless:true});
try{
 const p=await b.newPage();p.on("pageerror",console.error);
 await p.goto(pathToFileURL(path.resolve(__dirname,"../v46/沙盘测试.html")).href);
 await p.waitForFunction(()=>detailReady&&board);
 const out=path.resolve(__dirname,'../../godot/assets');
 const save=(name,s)=>fs.writeFileSync(path.join(out,name+".png"),Buffer.from(s.split(',')[1],"base64"));
 const result=await p.evaluate(()=>{
 if(N!==1600||ortho)throw Error("map");
 const point=({x,y})=>[x,y],grid=[],elevation=[];
 for(let y=0;y<200;y++)for(let x=0;x<200;x++){
 const a=P(x*8+4,y*8+4);grid.push(tileAt(a));elevation.push(round(isoZ*height(a.x,a.y)))}
 const units=catalog.map(t=>({...t,weapons:t.weapons.map(w=>({...w,vs:w.vs||matchup[4],trace:tracePatterns[w.kind]}))}));
 return {units,formations,mobility,amphib,grid,elevation,entries:sim.sides.map(s=>s.entries.map(point)),points:objectives.map(o=>[o.x,o.y,o.owner??-1])}
 });
 fs.writeFileSync(path.join(out,"scenario.json"),JSON.stringify(result));console.log(result.points,result.entries);
 save("valley",await p.evaluate(()=>{
 const buf=surface(4096,2048),ctx=buf.getContext('2d');ctx.drawImage(board,off*2*Q,off*Q,N*2*Q,N*Q,0,0,4096,2048);return buf.toDataURL()
 }));
 save("units",await p.evaluate(()=>{
 const old=c,tmp=surface(64*8,64*36);c=tmp.getContext('2d');
 for(let s=0;s<2;s++)for(let m=0;m<18;m++){
 const u=unit(sim.sides[s].groups[0],m,P(10,10));
 for(let i=0;i<8;i++){
 c.save();c.translate(i*64+32,(s*18+m)*64+37);c.scale(3,3);u.yaw=u.aim=i*TAU/8;
 if(u.k)spriteUnit(u,1);else spriteFoot(u,1,false);c.restore()
 }}
 c=old;return tmp.toDataURL()
 }));
 await p.click('#workshopBtn');
 save('cards',await p.evaluate(async()=>{
 const tmp=surface(144*6,82*3),ctx=tmp.getContext('2d');
 for(const pic of document.querySelectorAll('.modelArt')){
 await pic.decode();const i=catalog.findIndex(t=>t.name===pic.alt);ctx.drawImage(pic,i%6*144,Math.floor(i/6)*82,144,82)}
 return tmp.toDataURL()
 }))
}finally{await b.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
