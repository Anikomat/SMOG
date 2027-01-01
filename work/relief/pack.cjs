'use strict';
// Geometry only. Original model coordinates are forward, right, up.
// The decoder reads three primitive packed arrays per mesh, never objects.
const fs=require('fs'),path=require('path'),{deflateSync}=require('zlib');
const {Mesh,M,paint,tint}=require('../miniatures/mesh.cjs');
const V=require('../miniatures/vehicles.cjs'),I=require('../miniatures/infantry.cjs');
const Era=require('../air/vehicles.cjs'),Air=require('../air/art.cjs');
const dst=path.resolve(__dirname,'../../godot/assets/relief');
fs.mkdirSync(dst,{recursive:true});
fs.writeFileSync(path.join(dst,'.gdignore'),'');
const index={},parts=[];
let size=0;
function array(type,values,stride){
 const a=Buffer.alloc(8+values.length*4);
 a.writeUInt32LE(type); a.writeUInt32LE(values.length/stride,4);
 Buffer.from(new (type===30?Int32Array:Float32Array)(values).buffer).copy(a,8);
 return a;
}
function store(name,model,flags=null){
 const positions=[],colors=[],indices=[],seen=new Map();
 for(const [a,b,c,value] of model.tri){
  if(!Number.isFinite(value)||a===b||a===c||b===c)throw Error(name+' malformed triangle');
  for(const id of [a,b,c]){
   const [x,z,y]=model.v[id];
   if(!Number.isFinite(x+y+z))throw Error(name+' invalid vertex');
   const material=(value>>>24)+(flags?flags(id):0);
   const key=id+'_'+value+'_'+material;
   if(!seen.has(key)){
    seen.set(key,positions.length/3);
    positions.push(x,y,z);
    colors.push(((value>>16)&255)/255,((value>>8)&255)/255,(value&255)/255,material/255)
   }
   indices.push(seen.get(key))
  }
 }
 if(index[name]||indices.length<3)throw Error('duplicate or empty '+name);
 const p=array(36,positions,3),c=array(37,colors,4),i=array(30,indices,1);
 const bytes=deflateSync(Buffer.concat([p,c,i]),{level:6});
 index[name]=[size,bytes.length,p.length,c.length,i.length,indices.length/3];
 parts.push(bytes);size+=bytes.length
}
// At strategic zoom use closed low polygon meshes. The bore is still a
// separate moving part, and silhouette, relative lengths, heading and ID remain.
function lowBase(s){
 const m=new Mesh(),l=s.l,w=s.w,h=s.h,c=s.color;
 for(const side of [-1,1]){
  m.box(0,side*w*.369,.404,l*.943,w*.233,.78,M.tyre);
  m.box(0,side*w*.374,.843,l*.954,w*.256,.14,tint(c,.83))
 }
 if(s.truck && s.n<0){
  m.box(l*.29,0,h*.53,l*.32,w*.86,h*.7,c);
  m.box(l*.34,0,h*.755,l*.24,w*.9,h*.144,M.glass);
  m.box(-l*.18,0,h*.61,l*.57,w*.96,h*.74,0xa09671);
 }else{
  m.hull([[.39,0,l*.86,w*.74,.25],[h*.73,.01,l,w,.25],[h,0,l*.92,w*.95,.35]],c)
 }
 m.box(-l*.29,0,h+.004,.35,w*.86,.049,M.unit);
 return m
}
function lowTop(s){
 const m=new Mesh(),z=s.bore-s.h,c=s.color,rad=Math.min(s.w*.42,1.48);
 m.lathe([[0,0,0,rad,rad*.88],[s.roof-s.h,-.19,0,rad*.71,rad*.72]],c,7);
 m.disk(-.35,-.26,s.roof-s.h,.35,.13,M.unit,6);
 const start=m.v.length;
 m.tube([.12,0,z],[s.tip,0,z+s.rise],s.tank||s.art?.166:.116,M.gun,5);
 m.tube([s.tip*.3,0,z+s.rise*.3],[s.tip*.37,0,z+s.rise*.37],.182,M.unit,5);
 return [m,id=>id>=start?8:0]
}
function lowMan(kit,pose){
 const m=new Mesh(),low=pose===2,step=pose===1||pose===4;
 const z=low?.87:1.28,c=paint(0x777c4f);
 if(pose===3){
  for(const d of [-1,1])m.tube([-1.04,.302*d,.146],[-.061,.126*d,.249],.104,M.tyre,5);
  m.box(.025,0,.299,.752,.53,.409,c);
  m.box(-.056,0,.513,.469,.4,.161,M.unit);
  m.disk(.504,0,.34,.163,.236,0xb48762,6);
  m.disk(.495,0,.537,.192,.136,c,6,.143);
  m.tube([.133,.165,.362],[kit===1?1.397:1.215,.134,.36],kit>1?.105:.059,M.iron,5);
  return m
 }
 for(const d of [-1,1])m.tube([d*(step?(pose===1?.34:-.34):.06),.115*d,.066],[0,.08*d,z-.26],.117,M.tyre,4);
 m.box(0,0,z-.22,.407,.56,.75,c);
 m.box(-.19,0,z-.15,.23,.51,.51,M.unit);
 m.disk(.078,0,z+.21,.182,.31,0xb48762,5);
 m.disk(.085,0,z+.37,.24,.23,c,6,.18);
 m.tube([-.21,.226,z+.01],[kit===1?1.3:1.03,.22,z-(step?.29:0)],kit>1?.105:.06,M.iron,5);
 return m
}
const rigs=[];
function actors(){
 for(const s of V.specs){
  // Four physical wheel/track positions. Only close-up actors use them.
  for(let k=0;k<4;k++)store('body'+s.id+(k?'_'+k:''),V.hull(s,k));
  store('small_body'+s.id,lowBase(s));
  if(s.turretIndex<0)continue;
  const [low,fn]=lowTop(s);store('small_gun'+s.id,low,fn);
  for(const gen of [0,1,2]){
   if(gen>0 && !(Era.variants.includes(s.id)||s.id===4&&gen===2))continue;
   const model=f=>gen===0?V.head(s,f):Era.turret(Era.spec(s.id,gen===1),f,gen===1);
   const m=model(0),back=model(2);
   if(m.v.length!==back.v.length)throw Error('gun structure');
   store('gun'+s.id+'_'+gen,m,id=>m.v[id][0]-back.v[id][0]>.002?8:0);
  }
 }
 for(let k=0;k<5;k++){
  for(let pose=0;pose<I.PHASES;pose++){
   const live=I.soldier(k,pose),rig=live.tags.rig;
   if(rig.length!==17||rig.some(p=>p.some(x=>!Number.isFinite(x))))throw Error('rig '+pose);
   for(const [x,y,z] of rig)rigs.push(x,z,y);
   store('man'+k+'_'+pose,live)
  }
  for(let n=0;n<5;n++)store('small_man'+k+'_'+n,lowMan(k,n))
 }
 for(let j=0;j<7;j++){
  if(j<3) for(let k=1;k<4;k++)store('aa'+j+'_'+k,Air.AA[j](k,false));
  const model=Air.AA[j](0,false),cycle=Air.AA[j](1,false);
  store('aa'+j,model,id=>j>=3 && cycle.v.length===model.v.length && Math.hypot(cycle.v[id][0]-model.v[id][0],cycle.v[id][1]-model.v[id][1])>.001?[32,40,40,48][j-3]:0)
 }
 for(let n=0;n<9;n++)store('jet'+n,Air.plane(Math.floor(n/3),n%3));
 const a=Air.hind(0),b=Air.hind(1);
 store('heli',a,i=>Math.hypot(...a.v[i].map((x,j)=>x-b.v[i][j]))<.0001?0:(Math.abs(a.v[i][1]+.361)<.03 && a.v[i][0]<-8.5?24:16));
}
actors();
fs.writeFileSync(path.join(dst,'geometry.rigs.bin'),array(36,rigs,3));
require('./remains.cjs')(store);
for(let v=0;v<6;v++)store('civil'+v,require('./roadside.cjs').vehicle(v));
if(fs.existsSync(path.join(__dirname,'props.cjs')))require('./props.cjs')(store);
fs.writeFileSync(path.join(dst,'geometry.bin'),Buffer.concat(parts));
fs.writeFileSync(path.join(dst,'geometry.json'),JSON.stringify(index));
console.log('3D assets',Object.keys(index).length,size,'bytes',Object.values(index).reduce((s,d)=>s+d[5],0),'triangles across all LODs and poses');
