'use strict'
// Original late-1970s roadside silhouettes. Broken panes have actual openings,
// so a high camera can see seat frames, pillars, steering wheels and scorch.
const {Mesh,M,tint,PI,cos,sin}=require('../miniatures/mesh.cjs')
const {seed}=require('./structure.cjs')
const rust=0x884d2c,iron=0x525555,ash=0x302f30,char=0x201f21,glass=0x415861
const chrome=0x97958c,sun=0xd0bd97,tyre=0x24252a,clay=0xa36948
const both=[-1,1]
function wheel(m,x,y,z,r,s,flat=false){
 const k=flat?.75:1
 m.tube([x,y-.135,z*k],[x,y+.135,z*k],r*k,tyre,10)
 m.tube([x,y+.14*s,z*k],[x,y+.169*s,z*k],r*.65,flat?rust:iron,9)
 m.tube([x,y+.167*s,z*k],[x,y+.198*s,z*k],r*.32,flat?ash:chrome,7)
}
function wreckage(m,w,l,paint,id){
 const rnd=seed(id+822)
 for(let j=0;j<17;j++){
  const dir=rnd()<.5?-1:1
  const a=(rnd()-.5)*(l+.33),b=dir*(w*.51+rnd()*.45)
  const z=.018+rnd()*.046
  m.box(a,b,z,.044+rnd()*.192,.057+rnd()*.095,z*1.43,[iron,ash,paint,chrome,char,glass,rust][j%7],0,rnd()*PI)
 }
}
function body(m,l,w,h,nose,paint,burn,bus=false){
 const a=l/2,b=w/2,r=bus?.465:.315
 m.box(0,0,.34,l*.909,w*.91,.319,ash,.1)
 m.hull([[.31,0,l-.27,w-.24,.14],[h*.79,-.02,l,w,.135],[h,-.04,l-.086,w-.06,.087]],paint)
 m.box(0,0,h+.011,l-.211,w-.186,.04,char)
 for(const s of both){
  for(const e of both){
   const x=e*a*(bus?.625:.655)
   wheel(m,x,s*(b-.071),r,r,s,e>0&&s<0)
   m.box(x,s*b,h*.746,r*2.45,.105,.098,tint(paint,.89))
  }
  m.box(0,s*b,h*.85,l-.39,.036,.061,chrome)
  m.box(0,s*(b-.023),.331,l-.34,.069,.091,ash)
  m.box(-a,s*w*.31,h*.745,.071,.217,.194,s>0?0x8e3c25:char)
  m.box(a-.04,s*w*.331,h*.813,.135,.246,.172,s>0&&!burn?sun:char)
 }
 m.box(a,0,h*.684,.066,w*.557,h*.402,ash)
 for(let j=0;j<3;j++)m.box(a+.042,0,h*.586+j*.086,.031,w*.504,.022,iron)
 m.box(-a-.042,0,.382,.177,w+.015,.135,tint(chrome,.752),0,.047)
 m.box(a+.012,.1,.337,.188,w-.08,.123,tint(chrome,.8),0,-.134)
 if(bus)return
 // Scorched engine and asymmetric folded bonnet.
 const width=a-nose-.03
 m.box((a+nose)*.5,0,h+.078,width*.676,w*.46,.215,ash,.1)
 for(let j=0;j<4;j++)m.box(nose+width*(.28+j*.151),0,h+.191,.062,w*.38,.065,iron)
 for(const s of both)m.box(nose+width*.5,s*w*.406,h+.119,width,.309,.288,paint,.05)
 const hood=new Mesh()
 hood.box(width*.445,0,0,width*.944,w*.951,.081,burn?0x574237:paint,.056)
 hood.box(width*.392,-w*.28,.048,width*.628,w*.302,.016,burn?ash:tint(paint,.786),0,.085)
 m.merge(hood,[nose+.04,0,h+.262],-.057,burn?.276:-.091,burn?.073:-.045)
}
function cab(m,back,front,w,z,t,paint,style,rake=.48){
 const burnt=style===1||style===4
 const hatch=style===2||style===3
 const rear=back+(hatch?.051:.257),tip=front-rake
 const top=burnt?0x63574b:tint(paint,1.05),b=w*.447
 for(const s of both){
  const frame=burnt?ash:tint(paint,.81)
  m.tube([back,s*b,z],[rear,s*b*.913,t],.069,frame,5)
  m.tube([front,s*b,z],[tip,s*b*.898,t],.059,frame,5)
  if(style<3){
   const mid=front*.47+back*.53
   m.tube([mid,s*b,z],[mid,s*b*.906,t],.062,frame,5)
   m.tube([mid+.065,s*b,z],[mid+.044,s*b*.9,t],.024,iron,4)
  }
  m.box((front+back)*.5,s*b,z+.051,front-back,.118,.19,paint)
  m.box((tip+rear)*.5,s*b*.926,t+.05,tip-rear+.11,.058,.058,iron)
  m.box(front-.07,s*(b+.12),z+.205,.117,.225,.128,ash,.026)
  for(const x of (style<3?[front-.686,back+.296]:[front-.68])){
   m.box(x,s*.394,z+.181,.156,.52,.53,burnt?ash:0x614e39,.071)
   m.box(x,s*.399,z+.467,.102,.302,.176,burnt?0x39352d:0x786349,.034)
  }
 }
 m.box(front-.145,0,z+.154,.281,w*.833,.221,iron,.069)
 m.tube([front-.348,-.319,z+.126],[front-.431,-.319,z+.352],.051,char,5)
 m.tube([front-.439,-.319,z+.355],[front-.459,-.319,z+.375],.156,ash,8)
 if(!burnt){
  m.poly([[front,-b,z+.131],[tip,-b*.903,t],[tip,b*.902,t],[front,b,z+.131]],glass)
  m.poly([[front+.012,-b*.35,z+.14],[tip+.011,-b*.354,t],[tip+.011,-b*.14,t],[front+.012,-b*.19,z+.14]],0x60767a)
  const line=(k,h)=>[front+.014-k*rake,h*b,z+.12+(t-z-.11)*k]
  for(const [k,h] of [[.1,-.08],[.62,.14],[.86,.62],[.1,.43]])m.tube(line(.383,.299),line(k,h),.012,char,4)
 }
 const roof=new Mesh()
 const length=tip-rear
 roof.box(0,0,0,length+.202,w*.878,.112,top,.1)
 roof.box(-.049,-.057,.073,length*.811,w*.712,.058,tint(top,burnt?.56:1.04),.087)
 if(burnt)roof.box(.168,-.22,.114,length*.73,w*.351,.027,ash,0,-.3)
 m.merge(roof,[(tip+rear)*.5,0,t],-.017,burnt?.093:.01,burnt?.162:-.016)
}
function openDoor(m,x,y,z,height,paint,angle){
 const leaf=new Mesh()
 leaf.box(-.439,0,-.211,.903,.096,.622,paint,.032)
 leaf.box(-.443,.057,-.208,.694,.027,.426,tint(paint,.795))
 leaf.box(-.761,.084,-.074,.151,.065,.049,chrome)
 leaf.box(-.453,0,.048,.931,.113,.09,iron)
 leaf.box(-.87,0,height*.493,.063,.082,height,paint)
 leaf.box(-.453,0,height,.882,.08,.065,paint)
 leaf.tube([-.025,0,height],[-.03,0,.04],.038,iron,4)
 m.merge(leaf,[x,y,z],angle,.092,-.115)
}
function commuter(m){
 const w=2.371,l=8.374,red=0x984334,cream=0xc4b28a
 body(m,l,w,1.279,3.9,red,true,true)
 m.box(0,0,1.223,l-.184,w,.253,cream,.096)
 for(let j=0;j<7;j++)for(const s of both){
  if(j!==2||s<0)m.box(-3.4+1.047*j,s*.72,1.44,.146,.605,.556,ash,.083)
 }
 for(const s of both){
  m.box(0,s*1.176,.881,l-.313,.053,.108,cream)
  m.box(0,s*1.147,2.413,l-.12,.113,.282,cream)
  m.box(0,s*1.141,2.342,l-.125,.135,.075,red)
  for(let j=0;j<=8;j++){
   const x=-4.055+j*1.014
   m.box(x,s*1.117,1.872,.105,.116,1.119,j===4||j===5?iron:cream)
   if(j<8&&[1,3,7].includes(j))m.box(x+.51,s*1.107,1.801,.945,.039,.924,j===1?0x354346:glass)
   if(j>2&&j<6)m.box(x+.077,s*1.177,1.081,.859,.101,.52,j===4?ash:0x623c2d)
  }
 }
 m.box(4.068,0,1.836,.063,.093,1.02,iron)
 m.box(4.083,-.562,1.824,.043,1.03,.923,glass)
 m.box(4.118,0,2.391,.069,1.342,.257,char)
 m.box(4.159,.353,2.4,.03,.341,.095,sun)
 m.hull([[2.44,0,l-.118,w-.051,.14],[2.635,0,l-.324,w-.18,.15],[2.699,0,l-.548,w-.361,.11]],0xad9e83)
 for(const x of [-2.564,.052,2.136]){
  m.box(x,0,2.716,1.173,1.24,.085,iron)
  if(x!==.052)m.box(x,0,2.781,.976,1.041,.059,0x998e7b)
  else m.box(x,0,2.775,.914,1.075,.098,char)
 }
 m.box(-.105,.182,2.764,2.192,.844,.064,0x554940,0,-.166)
 for(let j=0;j<3;j++)m.box(1.99-j*.136,1.28+j*.149,1.078,.092,.305,1.776,iron,0,-.18)
}
// Crushed engine bays, blown rear panels, missing glass and abraded edges
// remain readable even when the sun catches the surviving paint.
function damage(m,id,l,w){
 const rnd=seed(317+id)
 const crumple=[.32,.52,.23,.36,.43,.22][id]
 const side=id%2?1:-1
 for(const p of m.v){
  const [x,y,z]=p
  const front=Math.max(0,x-l*.276)/(l*.224)
  const right=(y/w+.5)*side
  const deflect=crumple*front*front
  p[0]-=deflect*(.79+.51*right)
  p[1]+=deflect*side*(.28+z*.084)
  p[2]=Math.max(.012,z*(1.-front*.14)-deflect*.20+deflect*.17*Math.sin(y*7.)+.037*y)
  if(id===1&&z>1.25)p[2]-=.247*(1.-Math.min(1.,Math.abs(x)*.76))
 }
 const burns=[0x342f2a,0x5f4333,0x4f4942,0x2a2c28,0x855841]
 for(const t of m.tri){
  const [x,y,z]=m.v[t[0]]
  const bias=.25*Math.sin(x*2.73+id*1.7+z)+.2*Math.sin(y*3-x*.43)+rnd()*.39
  if(z>.332&&bias>(id===1||id===4?.325:.485))t[3]=burns[Math.floor(rnd()*5)]
  if(z<.45&&rnd()<.56)t[3]=tint(t[3],.71)
 }
 if(id===0||id===3){
  const x=id===0?-1.986:-2.32
  m.box(x,w*.283,.801,.084,.629,.129,ash,0,-.32)
  m.box(x-.551,-.218,.107,.19,1.64,.115,iron,0,.43)
  for(let j=0;j<4;j++)m.box(x-rnd()*.52,1.18-rnd()*.461,.082,.43,.172,.086,j%2?rust:ash,0,rnd()*3)
 }
 if(id===5){
  m.box(3.872,-.281,2.707,.963,1.103,.079,0x433c34,0,-.22)
  m.box(-3.91,1.376,.057,1.265,.422,.095,iron,0,.279)
 }
 if(id===4){
  m.disk(2.286,-1.043,.127,.351,.218,tyre,9)
  m.disk(2.286,-1.043,.241,.196,.04,rust,7)
 }
}
function vehicle(id){
 const m=new Mesh()
 const lengths=[4.375,4.149,4.581,5.006,5.373,8.374],l=lengths[id]
 const w=[1.795,1.69,1.727,1.95,2.015,2.371][id]
 const paint=[0x687e84,0x725042,0xb59556,0xb8ae94,0x756e57,0x984334][id]
 const z=id>=3?1.039:.823
 if(id===5)commuter(m)
 else if(id<3){
  const rear=id===2?-2.095:-1.38
  body(m,l,w,z,1.061,paint,id===1)
  cab(m,rear,1.061,w,z+.13,1.542,paint,id)
  if(id<2){
   m.box((-l*.5+rear)*.5,0,z+.075,rear+l*.5,w-.04,.163,id===1?ash:paint,.065)
   if(id===1)m.box(-1.53,.25,z+.206,.83,.891,.139,0x4f433e,0,.245)
  }
  if(id===0)openDoor(m,.743,w*.479,z+.07,.582,paint,-.947)
  if(id===2){
   for(const s of both)m.tube([-1.738,s*.541,1.69],[.44,s*.541,1.691],.037,iron,6)
   for(const x of [-1.44,-.38])m.box(x,0,1.748,.071,1.166,.052,chrome)
   m.box(-2.12,0,1.22,.057,1.404,.531,char)
  }
 }else{
  const nose=id===3?2.062:1.319
  body(m,l,w,z,nose,paint,id===4)
  cab(m,.016,nose,w,z+.117,2.045,paint,id,.261)
  if(id===3){
   m.box(-1.177,0,1.467,2.521,1.926,1.207,paint,.083)
   m.box(-1.213,0,2.091,2.437,1.873,.106,paint,.12)
   for(const s of both){
    m.box(-1.19,s*.968,1.513,2.153,.045,.663,tint(paint,.84))
    m.box(-.261,s*.999,1.482,.052,.047,.788,iron)
    m.box(-.096,s*.982,.931,4.397,.059,.132,0x3d696b)
    for(let i=0;i<4;i++)m.box(-1.969+.171*i,s*1.007,1.303,.048,.041,.163,ash)
   }
   m.box(-1.595,-.117,2.155,1.189,1.266,.042,0x776b5a,0,.254)
   m.box(-1.715,-.201,2.194,.884,.799,.044,ash,0,-.319)
  }else{
   for(let j=0;j<8;j++)m.box(-1.314,(j-3.5)*.216,1.061,2.462,.198,.092,0x543c2e)
   for(const s of both){
    for(let j=0;j<3;j++)m.box(-1.309,s*.964,1.14+.144*j,2.472,.08,.119,j===1?clay:0x6c4931)
    for(let j=0;j<4;j++)m.box(-.157-j*.756,s*1.031,1.213,.075,.064,.675,iron)
   }
   m.box(-2.6,.03,1.184,.096,1.953,.372,0x624435)
   m.disk(-1.319,.25,1.217,.383,.216,tyre,10)
   m.disk(-1.319,.25,1.339,.251,.045,rust,8)
   for(let j=0;j<3;j++)m.box(-.715,-.41,1.173+j*.075,.847,.13,.093,tint(iron,.823),0,j*.296)
  }
 }
 damage(m,id,l,w)
 if(id!==2){
  wreckage(m,w,l,paint,id)
  return m
 }
 // An estate on its side, with the underside exposed and a detached wheel.
 const out=new Mesh()
 m.box(0,0,.185,3.717,1.246,.216,iron)
 m.box(-.059,0,.063,3.83,.214,.159,rust)
 for(const x of [-1.476,1.476])m.box(x,0,.089,.29,1.731,.165,ash)
 out.merge(m,[0,.814,.908],0,.029,1.449)
 out.disk(1.917,1.029,.121,.327,.202,tyre,10)
 out.disk(1.917,1.029,.232,.192,.046,iron,9)
 wreckage(out,w,l,paint,id)
 return out
}
module.exports={vehicle}
