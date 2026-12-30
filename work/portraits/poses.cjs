'use strict';
// Render SMOG's own 3D geometry from a new camera for each unit.
// Use a clean edge guide and a separate paint guide with horizon and light.
const fs=require('fs'),path=require('path');
const V=require('../miniatures/vehicles.cjs');
const L=require('../air/vehicles.cjs');
const A=require('../air/art.cjs');
const {Mesh}=require('../miniatures/mesh.cjs');
const {dep,image,put,save,bounds}=require('../miniatures/io.cjs');
const {render}=require('../miniatures/raster.cjs');
const sharp=dep('sharp');
const dir=path.join(__dirname,'local','input');
fs.mkdirSync(dir,{recursive:true});
const width=1024,height=576;
const clip=x=>Math.max(0,Math.min(255,Math.round(x)));
const crew=[0,6,7];
function geometry(id,era){
 if(id<18){
  const s=era===1?V.find(id):L.spec(id,!era);
  const m=V.hull(s,0,true);
  const turn={1:-.23,2:-.39,3:-.28,4:-.17,9:-.15,10:-.1,11:-.33,12:-.23,13:-.21,14:-.29,15:-.04};
  if(s.turretIndex>=0){
   const head=era===1?V.head(s,0):L.turret(s,0,!era);
   m.merge(head,[s.x,0,s.h],(turn[id]||-.095)+(era-1)*.054);
  }
  return m;
 }
 if(id===18)return A.hind(era,true);
 if(id>=21){
  const m=new Mesh();
  m.merge(A.plane(era,id-21),[0,0,0],0,[-.112,.045,-.126][id-21]+.04*(era-1),[-.13,.085,-.05][id-21]);
  return m;
 }
 const v=A.AA[id===19?0:era===2?2:1](0,true);
 v.merge(A.AA[id===19?3:4+era](0),[0,0,0],id===19?-.26:-.12);
 return v;
}
const yaw=[0,.72,.78,.62,.44,.83,0,0,.466,.587,.48,.875,.37,.49,.57,.24,.680,.615,.412,.596,.578,.571,.514,.545];
const pitch=[0,.177,.106,.139,.113,.075,0,0,.12,.189,.145,.169,.133,.215,.09,.105,.207,.167,.244,.133,.172,.362,.4,.515];
function machine(id,era,width=1024,height=576,ss=2,pan=0,tilt=0){
 const m=geometry(id,era);
 const a=pan+yaw[id]+(era-1)*(id===15?.05:.085);
 const p=tilt+pitch[id]+(era-1)*.027;
 const ax=[],ay=[];
 for(const [x,y,z] of m.v){
  ax.push(x*Math.cos(a)-y*Math.sin(a));
  ay.push((x*Math.sin(a)+y*Math.cos(a))*p-z*Math.sqrt(1-p*p));
 }
 const mid=v=>(Math.min(...v)+Math.max(...v))*.5;
 const range=v=>Math.max(...v)-Math.min(...v);
 const sky=id===18||id>=21;
 const scale=Math.min(width*(sky?.924:.93)/range(ax),height*(sky?.86:.827)/range(ay));
 const cx=width*.5-mid(ax)*scale;
 const cy=(sky?height*.5-mid(ay)*scale:height*.90-Math.max(...ay)*scale);
 return render(m,{width,height,cx,cy,scale,yaw:a,pitch:p,ss,ground:false,card:true,camouflage:(id===21||id===22)?0:era*5+id});
}
async function human(id,era){
 const src=path.resolve(__dirname,'../miniatures/crew-reference.png');
 const zoom=[1.023,1.047,1.105][era];
 const w=Math.round(width*zoom);
 const h=Math.round(w/2);
 const raw=await sharp(src).extract({top:512*crew.indexOf(id),left:0,width:1024,height:510})
   .resize(w,h).blur(2.1).ensureAlpha().raw().toBuffer();
 const out=image(width,height);
 put(out,{width:w,height:h,data:raw},-Math.floor((w-width)*.20),height-h+7);
 return out;
}
function plates(pic,id,e){
 const flat=image(width,height,0xb7bac1ff), back=image(width,height);
 const sky=id===18||id>=21;
 const soldier=crew.includes(id);
 const skyTop=sky?[72,126,170]:[85,126,154];
 const skyMid=[225,219,192];
 const field=[[153,128,80],[111,115,70],[103,112,113]][e];
 const shade=[.96,.99,1.02][e];
 for(let y=0,o=0;y<height;y++)for(let x=0;x<width;x++,o+=4){
  const u=x/width,t=y/height;
  const hor=sky?1.:.466+.023*Math.sin(u*12+id)+.031*Math.sin(u*5);
  const blue=pic.data[o+2]-pic.data[o];
  if(blue>122 && pic.data[o+1]>144){
   pic.data[o]=105;pic.data[o+1]=122;pic.data[o+2]=99;
  }
  const above=t<=hor;
  const v=above?t/hor:(t-hor)/(1.-hor);
  const light=Math.max(0,1-Math.hypot((u-.18),t-.27)*1.35);
  const dust=Math.sin(x*.0071+2*y*.019)*3.2+Math.cos((x+e*500)*.009-y*.016)*3.7;
  const cast=!sky&&!soldier?Math.exp(-(((u-.49)/.44)**4+((t-.882)/.061)**2)):0;
  for(let k=0;k<3;k++){
    const c=sky||above?skyTop[k]+(skyMid[k]-skyTop[k])*v:field[k]*(.64+.32*v);
    back.data[o+k]=clip((c+[47,34,17][k]*light+dust)*(1-.74*cast)*shade);
  }
  back.data[o+3]=255;
 }
 put(flat,pic);put(back,pic);
 return [flat,back];
}
async function main(){
 const ids=process.argv.slice(2);
 if(!ids.length)for(let e=0;e<3;e++)for(let n=0;n<24;n++)ids.push(e+'_'+n);
 for(const name of ids){
  if(!/^[0-2]_([0-9]|1[0-9]|2[0-3])$/.test(name))throw Error(name);
  const [era,id]=name.split('_').map(Number);
  const pic=crew.includes(id)?await human(id,era):machine(id,era);
  const [x,y,X,Y]=bounds(pic,200);
  if(!crew.includes(id)&&(x<5||X>=width-5||y<6||Y>=height-6))throw Error('cropped '+name);
  const [flat,back]=plates(pic,id,era);
  save(path.join(dir,name+'_key.png'),pic);
  await sharp(flat.data,{raw:{width,height,channels:4}}).blur(crew.includes(id)?2.25:1.42).png().toFile(path.join(dir,name+'_edges.png'));
  await sharp(back.data,{raw:{width,height,channels:4}}).blur(1.15).png().toFile(path.join(dir,name+'_base.png'));
  console.log(name,X-x,Y-y);
 }
}
module.exports={machine,crew};
if(require.main===module)main().catch(e=>{ console.error(e);process.exitCode=1;});
