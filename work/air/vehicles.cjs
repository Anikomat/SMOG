'use strict';
// Replacement turrets share the legacy chassis pivots, gun elevations,
// recoil phases and muzzle coordinates. Only non-default variants are baked.
const {Mesh,M,PI,TAU,sin,cos,tint,paint}=require('../miniatures/mesh.cjs');
const {render}=require('../miniatures/raster.cjs');
const {image,put,save,bounds}=require('../miniatures/io.cjs');
const V=require('../miniatures/vehicles.cjs');
const path=require('path');
const dest=path.resolve(__dirname,'../../godot/assets');
const variants=[1,2,8,9,10,11,12], sides=[-1,1];
function hatch(m,x,y,z,r,c){
 m.disk(x,y,z+.071,r,.142,tint(c,.84),10);
 m.disk(x,y,z+.151,r*.909,.069,tint(c,1.16),10);
 m.box(x+.15,y,z+.229,.143,r*.94,.114,c,.044);
 m.box(x+.23,y,z+.239,.042,r*.68,.071,M.glass);
}
function searchlight(m,x,y,z,r,c){
 m.tube([x-.33,y,z],[x,y,z],r,c,10);
 m.tube([x,y,z],[x+.025,y,z],r*.78,M.pane,10);
 m.tube([x+.027,y,z+.012],[x+.035,y,z+.017],r*.46,M.glint,8)
}
function cupola(m,x,y,z,c){
 m.disk(x,y,z+.156,.249,.275,c,10);
 m.box(x+.068,y,z+.308,.61,.21,.171,M.iron,.043);
 m.tube([x+.315,y,z+.307],[x+1.312,y,z+.394],.046,M.black);
 m.box(x+.086,y-.222,z+.288,.264,.261,.247,c,.054)
}
function bare(s,phase){
 const m=new Mesh(),{id,color:c,h,roof}=s, top=roof-h;
 const r=id===10?1.42:1.495;
 m.lathe([[.011,-.1,0,r*.946,r*.97],[.196,-.082,0,r*1.047,r],[.438,-.024,0,r*.945,r*.981],[top-.122,-.141,0,r*.826,r*.821],[top,-.212,0,.893,.872]],c,18);
 for(const k of sides){
  hatch(m,-.242,k*.553,top,.365,c);
  m.box(-.617,1.339*k,.382,.921,.293,.29,tint(c,.873),.057);
  m.box(-.81,1.347*k,.536,.242,.273,.051,M.unit);
  m.box(.812,.782*k,.493,.38,.204,.22,M.iron,.048)
 }
 m.box(-1.563,0,.43,.437,1.491,.413,c,.086);
 m.box(.205,0,top+.044,.294,1.268,.082,M.unit);
 m.tube([-1.147,.761,.546],[-1.236,.801,1.867],.022,M.black,6);
 searchlight(m,1.379,id===10?-.526:.553,.708,.315,c);
 m.tube([-.712,-1.292,.304],[-1.081,-1.368,.49],.111,M.gun);
 if(id!==10)cupola(m,-.32,.574,top+.178,c);
 V.mainBarrel(m,s,phase);return m
}
function enhanced(s,phase){
 const m=V.head(s,phase),{id,color:c,h,roof}=s,top=roof-h;
 const face=paint(id===11?0x556c58:0x67734c);
 for(const k of sides){
  for(let i=0;i<6;i++){
   const angle=(.33+i*.22)*k,p=new Mesh();
   p.profile([[-.17,.04],[.285,.178],[.47,.39],[.051,.684],[-.21,.73]],0,.388,i%2?face:tint(face,1.16));
   p.box(.089,0,.672,.182,.361,.039,tint(c,1.21));
   m.merge(p,[1.566*cos(angle),1.412*sin(angle),.065],angle)
  }
  for(let j=0;j<3;j++){
   m.box(-.54-j*.339,k*1.438,.338,.299,.252,.54,face,.035);
   m.box(-.54-j*.339,k*1.438,.61,.253,.244,.05,c,.026)
  }
  m.box(1.32,k*.702,.788,.398,.51,.34,face,.068);
  m.box(1.532,k*.699,.767,.049,.428,.232,M.gun);
  if(id===2)m.box(1.57,k*.699,.765,.052,.278,.181,0x6cf4737);
  else m.box(1.546,k*.699,.776,.043,.27,.13,M.glint);
  m.box(-1.767,k*.681,.479,.512,1.283,.397,tint(c,.832),.083);
  m.box(-1.768,k*.682,.692,.061,1.196,.064,c)
 }
 m.disk(-.81,-.468,top+.24,.279,.477,face,10);
 m.box(-.79,-.468,top+.493,.586,.469,.391,c,.089);
 m.box(-.478,-.468,top+.51,.036,.375,.256,M.glass);
 m.box(-.464,-.473,top+.561,.041,.251,.056,M.glint);
 if(id===11){
  m.tube([-1.69,.694,.682],[-1.78,.742,2.498],.029,M.iron,6);
  m.box(-1.29,0,.814,.672,.641,.448,face,.1)
 }
 return m
}
function scout(s,phase,early){
 const {id,color:c,h,roof}=s,top=roof-h;
 if(early&&id===8)return V.head(s,phase);
 if(early){
  const m=new Mesh();
  m.lathe([[.016,-.038,0,.771,.797],[.159,0,0,.927,.865],[top-.032,-.091,0,.593,.658]],c,14);
  hatch(m,-.132,.148,top,.341,c);
  searchlight(m,.647,.4,top*.71,.149,c);
  m.box(.063,-.406,top+.022,.449,.219,.091,M.unit);
  if(id!==12){
   m.box(.708,0,top+.067,1.09,.227,.099,M.iron);
   m.tube([.036,0,top+.219],[1.42,0,top+.223],.093,paint(0x627045),8,.126);
   m.tube([1.42,0,top+.223],[1.627,0,top+.225],.126,M.band,8,.021);
   m.box(.269,0,top+.229,.219,.54,.046,paint(0x534f35))
  }
  V.mainBarrel(m,{...s,id:12},phase);
  return m
 }
 const m=id===8?new Mesh():V.head(s,phase);
 if(id===8){
  m.disk(0,0,.15,.637,.258,c,12);
  m.hull([[.272,0,1.29,1.16,.191],[.721,-.14,.911,.903,.165]],tint(c,1.11));
  m.box(.216,0,.666,1.18,.319,.278,M.iron,.051);
  m.box(-.133,0,.752,.253,1.052,.069,M.unit);
  V.mainBarrel(m,s,phase)
 }
 for(const k of sides){
  m.box(-.218,k*.904,.327,1.25,.379,.473,tint(c,.854),.089);
  for(let i=0;i<3;i++)m.box(-.63+.412*i,k*.991,.589,.364,.241,.054,tint(c,1.173));
  if(id===1||id===9){
   m.tube([-.928,.832*k,.782],[.941,.832*k,.862],.143,M.iron);
   m.tube([.917,.832*k,.862],[1.011,.832*k,.867],.151,M.band,9)
  }
 }
 m.box(-.43,-.182,top+.199,.511,.338,.391,tint(c,1.17),.061);
 m.box(-.16,-.182,top+.231,.044,.304,.162,M.pane);
 if(id===12){
  m.disk(-.766,.41,top+.45,.126,.89,M.iron);
  m.box(-.766,.41,top+.993,.419,.744,.486,c,.081);
  m.box(-.544,.41,top+1.04,.055,.616,.261,M.glass);
  m.box(-.511,.41,top+1.104,.042,.454,.059,M.glint)
 }
 return m
}
function howitzer(s,phase){
 const m=V.head(s,phase),c=s.color;
 m.hull([[.1,-.497,3.69,2.94,.107],[1.01,-.54,3.568,2.867,.114],[1.423,-.59,3.358,2.592,.213]],tint(c,.897));
 for(const k of sides){
  hatch(m,-.574,k*.795,1.423,.381,c);
  m.box(-1.13,k*1.438,.631,1.196,.16,.702,c,.061);
  m.box(-1.14,k*1.519,.742,.611,.056,.227,M.unit);
  for(let j=0;j<3;j++)m.box(-1.277+j*.33,k*1.536,.492,.187,.078,.151,M.rim)
 }
 cupola(m,-.74,.71,1.624,c);
 m.box(-2.417,0,.62,.332,2.061,.651,c,.106);
 return m
}
function turret(s,phase,early){
 if(s.id===4&&!early)return howitzer(s,phase);
 if(s.tank)return early?bare(s,phase):enhanced(s,phase);
 if(variants.includes(s.id))return scout(s,phase,early);
 return V.head(s,phase)
}
function spec(id,early){
 const s=V.find(id);
 return {...s,color:paint(early?(s.truck?0x96845c:0x908754):(s.tank?0x647659:s.truck?0x607166:0x697e65))}
}
function portrait(id,early,W,H){
 const s=spec(id,early),m=V.hull(s,0,true);
 m.merge(turret(s,0,early),[s.x,0,s.h]);
 const yaw=s.tank?.353:(s.art?.264:(s.truck?.577:.524)),pitch=s.art?.312:s.truck?.275:.349,zc=Math.sqrt(1-pitch*pitch);
 const xx=[],yy=[];
 for(const [x,y,z] of m.v){
  xx.push(x*cos(yaw)-y*sin(yaw));
  yy.push((x*sin(yaw)+y*cos(yaw))*pitch-z*zc);
 }
 const scale=Math.min((W-6)/(Math.max(...xx)-Math.min(...xx)),(H-4)/(Math.max(...yy)-Math.min(...yy)));
 const cx=W*.5-(Math.min(...xx)+Math.max(...xx))*.5*scale,cy=H*.51-(Math.min(...yy)+Math.max(...yy))*.5*scale;
 return render(m,{width:W,height:H,cx,cy,scale,yaw,pitch,ss:W<90?5:4,ground:false,card:true,camouflage:early?0:1+id})
}
function cards(){
 const show=image(900,3*94,0x0b2231ff);
 for(const [w,h,key] of [[144,82,'era_cards'],[72,36,'era_chips']]){
  const sheet=image(w*6,h*6);
  for(const e of [0,1])for(const s of V.specs){
   const id=s.id,idx=e*18+id;
   const model=portrait(id,!e,w,h);
   put(sheet,model,(idx%6)*w,Math.floor(idx/6)*h);
   let j=[2,11,1,8,12,4].indexOf(id);
   if(j>=0&&w===144){
    put(show,model,150*j+4,94*(e*2)+7);
    if(e===0){
     const {read}=require('../miniatures/io.cjs');
     const base=read(path.join(dest,'portraits.png'));
     const part=image(w,h);
     put(part,base,-(id%6)*w,-(4+Math.floor(id/6))*h);
     put(show,part,150*j+4,94+7)
    }
   }
  }
  save(path.join(__dirname,key+'.png'),sheet)
 }
 save(path.join(__dirname,'eras.png'),show)
}
function bake(){
 const sheet=image(3840,3920),errors=[];
 for(let n=0;n<49;n++){
  const id=n>=42?4:variants[Math.floor(n/3)%7],early=n<21;
  const s=spec(id,early);
  const model=turret(s,n>=42?n-42:n%3,early);
  for(let i=0;i<32;i++){
   const tile=render(model,{width:120,height:80,cx:60,cy:52,scale:8,yaw:(i+4)*TAU/32,ss:3,ground:false,camouflage:early?0:s.id});
   const [x,y,X,Y]=bounds(tile,160);
   if(x<1||X>=119||y<1||Y>=79||x>X)errors.push([id,i,n,x,y,X,Y]);
   put(sheet,tile,i*120,n*80)
  }
 }
 if(errors.length)throw Error('clipped '+errors.length+' '+JSON.stringify(errors.slice(0,3)));
 save(path.join(dest,'era_mounts.png'),sheet);
 console.log(sheet.width,sheet.height,'verified',49*32)
}
module.exports={turret,spec,variants};
if(require.main===module){
 if(process.argv.includes('--cards'))cards();
 else bake();
}
