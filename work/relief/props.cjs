'use strict';
// Original modular scenery for the orthographic world. The local footprint
// spans one unit, ground is z=0. Each shape is instanced at its survey size.
const {Mesh,M,tint,PI,TAU,sin,cos}=require('../miniatures/mesh.cjs');
const tag=(n,c)=>n*0x1000000+(c&0xffffff);
const wood=0x594534,tar=0x322e2c,cream=0xe6d7ac,iron=0x555657;
let seed=1;
function random(){seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed/4294967296}
const sway=c=>tag(32,c),slate=c=>tag(34,c),wall=c=>tag(35,c),glass=c=>tag(36,c),metal=c=>tag(37,c);
const sides=[-1,1];
function rough(m,x,y,z,w,d,h,c,n=7,r=.20){
 const rings=[[-.78,.43],[-.21,.95],[.36,.92],[.91,.43]];
 m.loft(rings.map(([v,a])=>Array.from({length:n},(_,i)=>{
  const t=TAU*i/n+.12*v,k=a*(1+r*(random()-.5));
  return [x+w*k*cos(t),y+d*k*sin(t),z+(v+(random()-.5)*r)*h]
 })),()=>tint(c,.85+random()*.31))
}
function rock(m,v,b,low){
 const c=[0x8b8072,0x918476,0x716e6a,0x948b7f,0x9e9282,0x746b5a][v];
 if(low){m.lathe([[-.26,0,0,.55,.52],[.61,0,0,.39,.41],[.96,.07,.04,.22,.17]],c,5);return}
 rough(m,-.07,.03,.34,.47,.41,.67,c,7,.57);
 for(let k=0;k<8;k++){
  const a=k*2.4,rad=.07+random()*.16;
  rough(m,.43*cos(a),.42*sin(a),.03,rad,rad*.97,rad*1.61,tint(c,.84+random()*.34),5,.53)
 }
}
function tree(m,v,b,low){
 const pine=v<12,birch=v>=17&&v<21,thin=v>=12&&v<17;
 const c=b>1?0x503d2a:(b===1?0x6c6031:(pine?[0x235337,0x254a36,0x2a5d36,0x264732,0x376139,0x1d4e39][v%6]:
   (birch?[0x86923b,0x658942,0x709030,0x8e913c]:[0x52742c,0x385e26,0x4b7e36,0x527629])[v%4]));
 const trunk=b===2?0x372d20:birch?0xe1dbbb:0x644a34;
 const rad=thin?.294:pine?.425:.52;
 if(b===3){
  m.disk(0,0,.02,.063,.15,tar,5);
  m.tube([0,0,.042],[1.07,.40,.033],.045,trunk,5,.016);
  if(!low)for(let i=0;i<4;i++)m.tube([i*.15,i*.058,.04],[i*.18+.07,.125*i-.25,.015],.019,wood,4,.006);
  return
 }
 if(low&&b<2){
  m.lathe(pine?[[.16,0,0,rad,rad],[.98,0,0,.01,.01]]:[[.22,0,0,.085,.08],[.56,0,0,rad,rad],[.89,0,0,rad*.64,rad*.63],[1,0,0,.03,.03]],sway(c),5);
  return
 }
 m.tube([0,0,-.16],[.02,-.02,b===2?.68:.92],.067,trunk,6,.012);
 if(b===2){
  for(let j=0;j<(low?2:6);j++){
   const t=j*2.4;
   m.tube([0,0,.16+j*.069],[.33*cos(t),.33*sin(t),.27+j*.069],.024,trunk,4,.006)
  }
  return
 }
 if(pine){
  for(let tier=0;tier<5;tier++){
   const t=tier/5,w=(1-t*.68)*rad,h=.142+tier*.142,phase=tier*.7;
   const fan=Array.from({length:14},(_,j)=>{
    const a=phase+TAU*j/14,k=(j%2?.84:.43)+random()*.29;
    return [w*cos(a)*k,w*sin(a)*k,h+random()*.052+(j%2?0:.058)]
   });
   m.loft([fan,fan.map(q=>[q[0]*.53,q[1]*.53,h+.171+random()*.043]),fan.map(q=>[q[0]*.073,q[1]*.073,h+.293])],(n,j)=>sway(tint(c,(n<0?.58:.83+t*.22)+(j%3)*.094+random()*.12)),false)
  }
 }else{
  if(birch)for(let j=0;j<6;j++)m.disk(.002,0,j*.067+.04,.068-.005*j,.018,wood,6);
  for(let j=0;j<9;j++){
   const angle=j*2.4,top=j===8,extent=top?0:rad*(.43+random()*.15);
   const x=extent*cos(angle),y=extent*sin(angle),z=top?.843:(thin?.39:.49)+j*.038;
   m.tube([0,0,z-.3],[x,y,z],.029,trunk,5,.009);
   const w=rad*(.47+.125*random());
   rough(m,x,y,z,w,w*.93,thin?.205:.18,sway(tint(c,.81+j*.036)),5,.47)
  }
 }
}
function rubble(m,low){
 m.box(0,0,.008,1.05,1.02,.077,0x514438,.092);
 for(let j=0;j<(low?3:24);j++){
  const w=.11+random()*.181;
  m.box(random()-.5,random()-.5,.066+random()*.091,w,w*.63,w*.47,[0x6f6353,0x907966,0x423b39,0x4c4841,0x8a5c42][j%5],0,random()*3)
 }
 if(!low){
  m.box(-.34,.23,.155,.13,.64,.31,0x8c8372);
  m.box(.12,-.41,.124,.74,.1,.248,0xaa9078);
  for(let i=0;i<7;i++)m.tube([-.47+.12*i,.35,.05],[random()-.5,-.25,.07+random()*.26],.026,0x302927,4)
 }
}
function house(m,v,b,low){
 const style=Math.floor(v/3),hue=v%3,plant=style>=6,flat=plant||style===5;
 const facade=[0xab835b,0xdbbd8a,0xdad1b5,0xb8a37e,0xa3462c,0xbba891,0xc5ac88,0x9a7550,0xae9070][style];
 const base=tint(facade,1.+(hue-1)*.065),C=b===2?0x867363:b===1?tint(base,.85):base;
 const color=[0x594439,0x913d28,0x454958,0x654338,0x58483e,0x837773,0x665c56,0x614539,0x968775][style];
 const roof=slate(tint(color,b>.1?.58:.97+.045*hue)),z=flat?.95:(style===4?.63:.71);
 if(b===3){rubble(m,low);return}
 if(b===2){
  rubble(m,low);
  m.box(-.422,0,z*.35,.083,.94,z*.72,wall(C));
  m.box(-.093,-.439,z*.34,.75,.074,z*.71,wall(tint(C,.88)));
  m.box(.441,.195,z*.25,.075,.45,z*.52,wall(C));
  m.box(-.31,.45,z*.29,.344,.074,z*.58,wall(C));
  if(!low)for(let i=0;i<6;i++)m.tube([-.43,-.42+i*.15,z*.68],[.25,-.42+i*.12,.09],.028,wood,4);
  return
 }
 m.box(0,0,z*.42,.974,.966,z*1.16,wall(C));
 m.box(0,0,.036,.998,.986,.129,0x726a5a);
 if(flat){
  m.box(0,0,z,.995,1,.061,roof);
  m.box(0,0,z+.034,.91,.92,.03,slate(tint(color,.85)));
  if(!low){
   for(const k of sides){m.box(0,.486*k,z+.054,1,.028,.089,cream);m.box(.486*k,0,z+.054,.029,1,.089,cream)}
   for(let j=0;j<3;j++){
    m.box(-.206+j*.207,-.044,1.024,.133,.614,.064,0x695f56);
    m.box(-.206+j*.207,-.044,1.061,.108,.59,.012,metal(0x91a7ac))
   }
  }
 }else{
  const pitch=style===4?.256:.218;
  const x0=b===1?-.21:-.535,span=b===1?.753:1.07;
  for(const k of sides){
   const cap=new Mesh();
   cap.box(x0+span/2,.265*k,0,span,.605,.058,roof);
   if(!low){
    cap.box(0,.56*k,-.024,1.09,.024,.055,0x514741);
    for(let j=0;j<5;j++)cap.box(x0+span*.5,(.055+j*.104)*k,.034,span,.012,.014,tint(roof,.70))
   }
   m.merge(cap,[0,0,z+pitch],0,0,-k*Math.atan2(pitch,.53))
  }
  for(const k of sides)m.poly([[.486*k,-.49,z],[.486*k,.49,z],[.486*k,0,z+pitch]],wall(C));
  if(!low)m.box(0,0,z+pitch+.029,1.08,.071,.058,tint(roof,1.16));
 }
 if(b===1){
  m.box(-.32,0,z+.01,.35,.9,.041,tar);
  for(let j=0;j<3;j++)m.tube([-.46+.1*j,-.52,z],[-.46+.1*j,.063,z+.14],.023,wood,4);
  if(flat) m.box(-.18,.014,1.065,.47,.53,.04,tar)
 }
 if(low)return;
 const floors=style===4?1:style===5?4:plant?3:2,cols=plant||style===5?5:3;
 for(let axis=0;axis<2;axis++){
  const face=new Mesh();
  face.box(0,.491,z-.03,.998,.033,.05,tint(C,.74));
  for(let j=0;j<floors;j++){
   const h=(z-.1)/floors,top=.078+h*(j+.52),w=.53/cols;
   for(let i=0;i<cols;i++){
    const x=.898*((i+.5)/cols-.5),door=j===0&&i===(cols>>1);
    if(door){
     face.box(x,.491,h*.396,w*1.21,.027,h*.88,0x4b3c34);
     face.box(x,.518,h*.823,w*1.4,.128,.033,0x8c6845);
     face.box(x,.536,.045,w*1.6,.16,.086,0x9e927d)
    }else{
     face.box(x,.492,top,w,.021,h*.61,tint(C,1.18));
     face.box(x,.505,top+.006,w*.853,.022,h*.512,glass(random()<.16?0xc5a464:0x334853));
     face.box(x,.522,top-h*.25,w,.031,.033,0x918474);
     if(j>0)face.box(x,.52,top,.014,.014,h*.51,0x908c77)
    }
   }
  }
  for(const k of sides)m.merge(face,[0,0,0],axis*PI*.5+(k<0?PI:0))
 }
 if(style!==4){
  const chimney=style===8||style===7,tall=chimney?.66:.248;
  m.box(-.257,.189,.943,.127,.128,.194,wall(0x8b6449));
  if(chimney)for(let j=0;j<7;j++)m.disk(-.25,.19,1.03+j*tall/7,.061-.002*j,tall/7,j%2?cream:0xb9412b,9);
  else{m.box(-.25,.19,.946,.083,.089,tall,0xab724d);m.box(-.25,.19,1.077,.107,.111,.04,tar)}
 }
}

function service(m,v,b,low){
 const c=b?0x7b6961:v===1?0x889197:0xbcb7a6;
 if(b===3){rubble(m,low);return}
 const n=low?7:14;
 if(v<2){
  if(v===1){
   for(const a of sides)for(const d of sides)m.box(a*.25,d*.25,.24,.063,.064,.78,iron);
   m.disk(0,0,.59,.457,.067,iron,n)
  }else m.disk(0,0,.02,.506,.145,0x6d6255,n);
  const bottom=v?.61:.068,top=b===2?.72:.95;
  m.disk(0,0,(bottom+top)*.5,.446,top-bottom,metal(c),n);
  m.disk(0,0,top-.105,.455,.074,0xb05232,n);
  m.disk(0,0,top,.467,.06,metal(0x9a9284),n,.22);
  m.disk(0,0,top+.055,.112,.064,iron,7);
  if(!low)for(let j=0;j<7;j++)m.box(.444,0,.104+j*.125,.079,.17,.013,iron)
 }else if(v===2){
  m.disk(0,0,.417,.46,.837,0xcca14d,9);
  m.disk(0,0,.873,.473,.277,0xa77b30,9,.053)
 }else if(v===3){
  m.box(0,0,.408,.82,.75,1.03,wall(c));m.box(0,0,.681,.836,.765,.256,0x23424b);
  m.box(0,0,.92,1,1,.123,slate(0x6b6147))
 }else if(v===4){
  m.box(0,0,.414,1.91,.159,.992,wall(c));m.box(0,0,.89,1.966,.19,.125,0x948d7a);
  for(const a of sides)m.box(.906*a,0,.456,.19,.285,1.11,iron)
 }else{
  m.tube([0,0,-.08],[0,0,1.],.087,wood,6,.065);
  m.box(0,0,.892,.071,1.68,.052,tar);
  if(!low)for(const d of [-.69,-.45,.45,.69])m.disk(0,d,.953,.071,.095,cream,5)
 }
}
function bridge(m,v,b,low){
 const color=b?0x494141:0x57585c;
 // Roads run along the X axis. Open the entire centre span at stage three.
 const gap=b===3?.138:0;
 const spans=b===3?[[-.5,-gap],[gap,.5]]:[[-.5,.5]];
 for(const [a,z] of spans){
  const l=z-a,x=(a+z)*.5;
  m.box(x,0,-.057,l,.87,.183,0x574f43);
  m.box(x,0,.042,l,.78,.036,color);
  for(const k of sides){
   m.box(x,k*.413,.076,l,.055,.086,0xaaa897);
   m.box(x,k*.346,.067,l,.016,.02,0xd4cfba);
   m.box(x,k*.413,.427,l,.025,.037,metal(0xb9b69e));
   m.box(x,k*.412,-.068,l,.024,.051,0x9a7255);
   for(let j=0;j<13;j++){
    const u=-.48+j*.08;
    if(u<a||u>z||(b>0&&Math.abs(u)<.108))continue;
    m.box(u,k*.414,.249,.0053,.027,.356,metal(0x777974));
    if(!low){m.box(u,k*.414,.47,.008,.047,.073,0xe7cf9b);
     if(u+.08<z)m.tube([u,k*.414,.136],[u+.079,k*.414,.41],.006,iron,4)}
   }
  }
  for(let j=0;j<13;j++){
   const u=-.456+j*.076;if(u-.02>a&&u+.02<z)m.box(u,0,.064,.042,.018,.01,0xe1b64e)
  }
 }
 for(const x of [-.41,-.157,.157,.41]){
  m.box(x,0,-.227,.091,.945,.203,0x948473);
  m.box(x,0,-.761,.061,.76,1.21,0x7a7365)
 }
 if(b>0){
  for(let k=0;k<17;k++){
   const x=(random()-.5)*.215,y=(random()-.5)*.72;
   if(b===3){
    const d=k%2?1:-1;
    m.box(d*(gap+.01+x*.24),y,.051,.032,.155,.13,iron,0,x*1.45)
   }else m.box(x,y,.069,.018+random()*.026,.11,.015,tar,0,x*3)
  }
  if(b===2)m.box(-.025,.178,.068,.132,.292,.033,0x292421)
 }
}
module.exports=store=>{
 const defs=[tree,house,bridge,service,rock],counts=[28,27,1,6,6];
 for(let type=0;type<5;type++)for(let b=0;b<4;b++){
  for(let v=0;v<counts[type];v++)for(const low of [false,true]){
   if(type===4&&b>0)continue;
   const m=new Mesh();seed=(v+101)*245897+type*87365;
   defs[type](m,v,b,low);
   store((low?'far':'near')+type+'_'+v+'_'+b,m)
  }
 }
};
