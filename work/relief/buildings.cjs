'use strict'
// One shell per catalogue slot. Roofs, secondary wings and openings are
// physical geometry, so the same form survives zooms, snow and cast shadows.
const {tile,plaster,glass,steel,tin,brick,timber,felt,Mesh,PI,TAU,sin,cos,tint,
 warm,concrete,stone,iron,tar,pane,beam,dark,pair,plane,stripe,ground,
 hardstand,walls,chimney,stack,cap,gable,hip,flat,canopy,fan,dormer,vault}=require('./structure.cjs')
const green=0x436759,blue=0x486676,ochre=0xc7984c,brickred=0x914c39,red=0x973e2d
const lime=plaster(0xd9c69d),terra=tile(0xaa4832),slate=tile(0x485465),ash=felt(0x666461)

function cabin(m,low,id){
 if(id===0){
  // Log home with a small projecting entrance and white shutters.
  const c=timber(0xa67649)
  walls(m,low,id,0,-.058,.927,.795,.581,c,{cols:3,door:green,shutters:0xeee0be})
  gable(m,low,0,-.058,1.014,.886,.59,.34,tin(0x4e706b),c,{ribs:7})
  canopy(m,low,0,.409,.371,.193,.392,green,2)
  chimney(m,low,-.256,-.157,.69,.36)
  if(!low){
   for(const k of pair)for(let j=0;j<7;j++)m.box(.462*k,-.058,.079+j*.073,.036,.809,.031,beam)
   stripe(m,0,.511,.372,.373,.038,warm)
  }
 }else if(id===1){
  // Timber farmstead with a saltbox roof and a covered side gallery.
  const c=timber(0xd8ae74)
  walls(m,low,id,-.082,0,.763,.91,.625,c,{door:red,shutters:0x425968,cols:3})
  cap(m,low,-.082,0,.83,1.002,.624,[[-.5,0],[-.11,.333],[.5,0]],tile(0x754733),c,{ridge:tar})
  m.box(.385,.048,.185,.185,.767,.49,timber(0x97674c))
  cap(m,low,.395,.048,.232,.847,.434,[[-.5,.134],[.5,0]],tin(0x665d54),c)
  if(!low)for(const k of pair)stripe(m,.385,.441,.217,.064,.225,k<0?beam:dark)
  chimney(m,low,.126,-.094,.77,.308,0x9e765f,.108)
  dormer(m,low,-.186,.214,.753,.179,warm)
 }else{
  const c=timber(0x96613a)
  walls(m,low,id,-.12,-.025,.67,.835,.637,c,{ends:3,door:green})
  walls(m,low,id,.325,.072,.333,.796,.414,plaster(0xb19a70),{cols:1,ends:2,door:beam})
  hip(m,low,-.12,-.025,.736,.939,.641,.298,tile(0x654838),.37)
  gable(m,low,.338,.073,.386,.855,.417,.158,tin(0x6a6e6a),warm,{ribs:4})
  chimney(m,low,-.292,.042,.68,.39,0x98836d)
  canopy(m,low,-.126,.411,.684,.158,.377,0x644d39,4)
  if(!low)for(let j=0;j<3;j++)m.box(-.126,.48,.071+j*.038,.656,.017,.013,0x9c7951)
 }
}
function dwelling(m,low,id){
 if(id===3){
  // A stucco town house with a tiled hipped roof.
  walls(m,low,id,0,0,.916,.891,.69,lime,{floors:2,cols:4,ends:3,door:0x624934,shutters:green})
  hip(m,low,0,0,1.,.984,.69,.282,terra)
  chimney(m,low,.264,-.08,.71,.324)
  if(!low){
   for(const s of pair)m.box(0,.449*s,.354,.934,.018,.018,warm)
   canopy(m,low,-.099,.465,.334,.125,.302,tile(0x915340),2)
  }
 }else if(id===4){
  // A pair of joined houses with adjoining ridges running into the street.
  for(const s of pair){
   const g=new Mesh(),h=s<0?.665:.597
   const c=s<0?plaster(0xc98464):plaster(0xcdc6a7)
   walls(g,low,id,0,0,.898,.453,h,c,{floors:2,cols:4,ends:2,ledge:warm})
   gable(g,low,0,0,.979,.471,h,.287,s<0?slate:tile(0x68443b),c,{trimColor:warm})
   if(!low){
    g.box(.46,0,h+.103,.013,.074,.115,glass(0x293540))
    g.box(.457,s*.085,.145,.038,.114,.24,0x4d493d)
    g.box(.476,s*.085,.274,.11,.164,.028,green)
   }
   m.merge(g,[s*.243,.024*s,0],PI/2)
   chimney(m,low,.209*s,-.169,h+.128,.231,brickred,.072)
  }
 }else{
  // Projecting wing, recessed entrance, veranda and a separate ridge.
  const c=plaster(0xcbc9b2)
  walls(m,low,id,-.133,-.123,.673,.688,.65,c,{floors:2,cols:3,door:blue,shutters:0x705b4b})
  hip(m,low,-.135,-.115,.726,.781,.647,.261,tile(0x637584))
  const g=new Mesh()
  walls(g,low,id,0,0,.918,.365,.69,brick(0xab6042),{floors:2,ends:2,cols:4,sashes:warm})
  gable(g,low,0,0,.998,.442,.69,.294,slate,lime,{trimColor:warm})
  m.merge(g,[.295,0,0],PI/2)
  hardstand(m,-.17,.352,.618,.243,.071)
  canopy(m,low,-.183,.352,.626,.266,.327,blue)
  chimney(m,low,.22,-.206,.779,.245)
 }
}
function retail(m,low,id){
 if(id===6){
  // Striped canvas over the shop windows.
  const c=plaster(0xe2cfad)
  walls(m,low,id,0,-.067,.951,.77,.66,c,{cols:5,ends:3,door:green,store:true})
  gable(m,low,0,-.063,1.025,.831,.665,.281,tile(0x744b3e),c,{trimColor:green})
  chimney(m,low,-.311,-.121,.739,.271)
  const n=low?3:11
  for(let i=0;i<n;i++){
   const x=-.487+i*.974/n,to=x+.974/n,color=i%2?0xf0e2c0:red
   plane(m,[x,.319,.469],[to,.319,.469],[to,.506,.386],[x,.506,.386],color)
   stripe(m,(x+to)*.5,.506,.366,to-x,.042,color)
  }
  stripe(m,0,.329,.544,.944,.089,green)
  if(!low){
   stripe(m,0,.331,.547,.312,.053,tint(warm,.934))
   for(let j=0;j<5;j++)stripe(m,-.116+j*.058,.333,.547,.031,.028,red)
   hardstand(m,0,.409,.971,.185,.058,concrete)
  }
 }else if(id===7){
  const c=brick(0xb48261)
  walls(m,low,id,0,0,.893,.877,.763,c,{cols:5,ends:3,door:green,store:true,floors:2})
  flat(m,low,0,0,.939,.92,.779,ash)
  const kiosk=new Mesh()
  for(const r of [0,-PI/2]){
   const sign=new Mesh()
   sign.box(0,.454,.396,.964,.125,.1,0x35585a)
   sign.box(0,.49,.45,.985,.087,.026,0xd8b451)
   if(!low)for(let j=0;j<4;j++)stripe(sign,-.135+j*.09,.519,.394,.056,.043,warm)
   kiosk.merge(sign,[0,0,0],r)
  }
  m.merge(kiosk)
  walls(m,low,id,-.162,-.18,.448,.358,.937,plaster(0xae9471),{blind:true})
  flat(m,low,-.162,-.18,.475,.389,.937,tin(0x57726e))
  fan(m,low,.212,-.146,.81,.213)
  if(!low){
   m.box(-.121,.283,.835,.509,.035,.058,steel(0xb7b2a1))
   fan(m,low,.187,.239,.803,.166)
  }
 }else{
  // A barrel-vaulted covered market and its arcade.
  const c=plaster(0xc69767)
  walls(m,low,id,0,0,.91,.701,.549,c,{cols:5,ends:4,door:iron,band:true})
  vault(m,low,0,0,.98,.764,.547,.389,tin(0x497675),lime,6)
  for(const s of pair){
   const a=new Mesh()
   canopy(a,low,0,.422,.942,.168,.327,0x9d603c,6)
   if(!low)for(let k=0;k<5;k++)stripe(a,-.345+.172*k,.365,.213,.149,.236,k%2?0x624f3e:0x433f38)
   m.merge(a,[0,0,0],s<0?PI:0)
   m.box(s*.479,0,.245,.04,.299,.478,0x614537)
  }
  if(!low){
   for(const s of pair)for(let i=-2;i<=2;i++)m.box(.479*s,i*.091,.646,.018,.067,.101,pane)
   gable(m,low,0,0,.89,.194,.904,.074,steel(0x86563b),warm)
  }
 }
}
function civic(m,low,id){
 if(id===9){
  const c=brick(0xbc8767)
  walls(m,low,id,0,0,.967,.819,.771,c,{floors:3,cols:5,ends:3,door:iron,ledge:0xc1ab8e})
  hip(m,low,0,0,1.026,.923,.773,.21,tile(0x774436),.179)
  for(const s of pair){
   chimney(m,low,s*.297,-.068,.842,.208,c,.071)
   if(!low){
    dormer(m,low,s*.197,.226,.855,.129,0xc79365)
    for(const p of pair)for(const h of [.293,.519]){
     m.box(p*.265,s*.444,h,.237,.12,.026,concrete)
     m.box(p*.265,s*.496,h+.058,.242,.02,.091,0x536369)
    }
   }
  }
 }else if(id===10){
  const c=plaster(0xd2c6aa)
  walls(m,low,id,0,0,.946,.802,.875,c,{floors:4,cols:5,ends:3,door:green,ledge:0xaba288})
  flat(m,low,0,0,.983,.861,.887,felt(0x5f625f))
  for(const s of pair){
   const side=new Mesh()
   side.box(0,.427,.47,.133,.115,1.012,steel(0x4b7272))
   for(let j=0;j<(low?1:4);j++){
    const h=.076+j*.191
    side.box(0,.49,h+.074,.082,.014,.127,j?pane:dark)
    for(const k of pair){
     side.box(k*.291,.445,h,.284,.099,.027,0xe9e2c8)
     side.box(k*.291,.497,h+.047,.287,.019,.083,j%2?0x9d6246:0xae7555)
    }
   }
   m.merge(side,[0,0,0],s>0?0:PI)
  }
  chimney(m,low,-.224,-.139,.894,.134,plaster(0xada28b),.116)
  if(!low)for(const x of [-.33,-.104,.104,.33])fan(m,low,x,.127,.915,.117)
 }else{
  // Municipal hall. The narrow clock cupola is a district landmark.
  walls(m,low,id,0,-.032,.958,.819,.599,lime,{floors:2,cols:5,door:beam,ledge:warm})
  hip(m,low,0,-.034,1.016,.889,.602,.217,tin(0x4a6664))
  walls(m,low,id,0,.238,.302,.451,.998,brick(0xb2714e),{blind:true})
  m.box(0,.236,.997,.36,.496,.048,warm)
  hip(m,low,0,.234,.371,.509,1.015,.218,slate,.455)
  if(!low){
   m.box(0,.48,.21,.151,.047,.374,beam)
   m.box(0,.456,.419,.267,.134,.051,warm)
   for(const d of pair)m.box(d*.112,.485,.216,.033,.045,.397,warm)
   m.tube([0,.461,.813],[0,.476,.813],.115,tar,12)
   m.tube([0,.477,.813],[0,.489,.813],.097,0xeee2b0,12)
   m.tube([0,.491,.813],[.006,.491,.892],.009,iron,4)
   m.tube([0,.492,.813],[.061,.493,.781],.009,iron,4)
   m.disk(0,.234,1.244,.017,.085,iron,5)
  }
 }
}
function farm(m,low,id){
 if(id===12){
  const c=timber(0xa74d37)
  walls(m,low,id,0,0,.934,.873,.555,c,{cols:5,ends:0,base:.089,band:true})
  cap(m,low,0,0,1.009,.991,.551,[[-.5,0],[-.319,.297],[0,.436],[.319,.297],[.5,0]],tile(0x4e5358),c,{ridge:0x797870,trimColor:warm})
  for(const s of pair){
   m.box(s*.476,0,.241,.031,.501,.457,0x713b29)
   if(!low){
    for(const k of pair){
     m.box(s*.493,k*.245,.244,.031,.032,.465,warm)
     m.tube([s*.507,k*.217,.05],[s*.507,-k*.219,.421],.014,warm,4)
    }
    m.box(s*.497,0,.491,.036,.541,.044,warm)
    m.box(s*.493,0,.701,.012,.172,.138,tar)
   }
  }
 }else if(id===13){
  // Two silage bins paired with a lower feed store.
  const c=plaster(0xaaa086)
  walls(m,low,id,0,.187,.948,.521,.441,timber(0x805540),{cols:4,ends:1,door:iron})
  gable(m,low,0,.199,1.011,.585,.444,.195,tin(0x657876),c,{ribs:7})
  const n=low?6:12
  for(const s of pair){
   const x=s*.243,z=s<0?.837:.747
   m.disk(x,-.277,z*.5-.045,.205,z+.09,c,n)
   m.lathe([[z,x,-.277,.218,.218],[z+.073,x,-.277,.165,.165],[z+.113,x,-.277,.071,.071]],steel(0x818981),n)
   m.disk(x,-.277,z+.129,.048,.062,iron,n)
   if(!low){
    for(let j=0;j<5;j++)m.disk(x,-.277,z*(j+.77)/5,.211,.019,0x7f7464,n)
    for(const i of pair)m.box(x+i*.034,-.483,z*.5,.012,.018,z,iron)
   }
  }
 }else{
  // Open-sided machinery shed. Pull the front wall back behind roof posts.
  const c=timber(0x916743)
  m.box(0,-.443,.286,.966,.059,.789,c)
  m.box(0,0,.023,.975,.96,.112,stone)
  for(const k of pair)m.box(.455*k,0,.281,.054,.874,.733,c)
  cap(m,low,0,0,1.014,1,.651,[[-.5,.06],[.17,.302],[.5,0]],tin(0x7b4938),c,{ribs:8})
  for(let j=0;j<=4;j++){
   const x=-.456+j*.228
   m.box(x,.413,.283,.046,.062,.809,beam)
   if(!low){
    m.tube([x,.413,.465],[x,.226,.747],.025,timber(0xaf875b),4)
    if(j<3)for(let k=0;k<=2-j;k++)m.box(x+.109,.178,.125+.136*k,.184,.392,.133,0xb69242)
   }
  }
  m.box(0,.414,.629,.989,.075,.088,0x895f3c)
 }
}
function publicBuilding(m,low,id){
 if(id===15){
  // An enclosed farm with a low yard wall, tile-roof main house and a lean-to.
  hardstand(m,0,0,.97,.927,.043,0x90765a)
  const c=plaster(0xe0bf83)
  walls(m,low,id,0,-.176,.931,.56,.662,c,{door:green,cols:4,ends:2,shutters:0x65493a})
  gable(m,low,0,-.186,1.,.63,.666,.308,terra,c,{ribs:3})
  chimney(m,low,.228,-.177,.824,.263)
  const annex=new Mesh()
  walls(annex,low,id,0,0,.372,.266,.348,timber(0x975b3a),{cols:1,ends:0,door:beam})
  gable(annex,low,0,0,.448,.331,.352,.11,slate,c)
  m.merge(annex,[-.332,.281,0],-PI/2)
  m.box(.44,.278,.107,.036,.347,.224,lime)
  m.box(-.103,.441,.107,.29,.045,.228,c)
  m.box(.305,.441,.107,.307,.045,.228,c)
  if(!low)m.box(.093,.442,.096,.123,.026,.194,beam)
 }else if(id===16){
  const c=brick(0x945d43)
  walls(m,low,id,0,0,.965,.825,.682,c,{floors:2,cols:7,ends:3,band:true,ledge:warm})
  hip(m,low,0,0,1.011,.88,.692,.171,tin(0x4e6e6b),.158)
  const front=new Mesh()
  walls(front,low,id,0,0,.548,.321,.812,lime,{blind:true})
  gable(front,low,0,0,.598,.392,.816,.183,tin(0x517976),warm,{trimColor:warm})
  m.merge(front,[0,.208,0],PI/2)
  m.box(0,.487,.181,.194,.039,.331,blue)
  if(!low){
   stripe(m,0,.494,.581,.235,.209,pane)
   for(let k=-1;k<=1;k++)stripe(m,.061*k,.498,.581,.015,.231,warm)
   m.box(0,.469,.386,.371,.14,.038,warm)
   hardstand(m,0,.47,.376,.137,.062)
  }
 }else{
  // Station with a lower canopy and a central brick booking hall.
  const c=brick(0xc38658)
  walls(m,low,id,0,-.131,.968,.58,.551,c,{cols:6,ends:2,door:beam})
  gable(m,low,0,-.127,1.013,.651,.549,.213,tile(0x4e5355),c)
  walls(m,low,id,0,-.097,.339,.697,.806,lime,{floors:2,cols:2,ends:3,door:green})
  hip(m,low,0,-.095,.413,.776,.807,.202,tin(0x48666b))
  hardstand(m,0,.332,.995,.355,.071,0xa59c89)
  canopy(m,low,0,.352,1.018,.29,.37,0x577169,5)
  if(!low){
   m.box(0,.239,.522,.277,.05,.098,0x304c5c)
   for(let j=0;j<5;j++)stripe(m,(j-2)*.04,.267,.522,.018,.037,warm)
   for(const s of pair)chimney(m,low,.39*s,-.178,.652,.176,c,.061)
  }
 }
}
function silo(m,low,id){
 const n=low?6:14
 const c=plaster(0xbab59d)
 for(let j=0;j<3;j++)for(const side of pair){
  const x=(j-1)*.301,y=side*.239,z=.793+(side>0?0:.12)
  m.lathe([[-.122,x,y,.145,.214],[z,x,y,.145,.214],[z+.08,x,y,.055,.064]],c,n)
  if(!low){
   for(const h of [.15,z-.049])m.lathe([[h,x,y,.151,.218],[h+.037,x,y,.151,.218]],0x827c66,n)
   m.box(x,y,z+.085,.085,.075,.061,iron)
  }
 }
 m.box(0,.015,1.005,.883,.167,.115,0xa59476)
 m.box(-.262,0,.626,.225,.284,1.295,plaster(0xc3a87f))
 m.box(-.262,0,1.262,.255,.328,.048,tin(0x735449))
 if(!low){
  stripe(m,-.262,.148,1.14,.178,.094,pane)
  for(const side of pair)for(const j of [-1,0,1])
   m.tube([j*.296,side*.23,side>0?.877:.981],[j*.296,0,1.042],.028,steel(0x787264),5)
 }
}
function bay(m,low,x,y,z,w,h,c,lines=true){
 stripe(m,x,y,z+h*.5,w,h,dark)
 stripe(m,x,y+.005,z+h*.476,w*.916,h*.924,c)
 if(low)return
 for(const side of pair){
  m.box(x+w*.5*side,y+.011,z+h*.5,.019,.046,h,concrete)
  if(lines)stripe(m,x+w*.212*side,y+.012,z+h*.71,w*.331,h*.133,pane)
 }
 m.box(x,y+.021,z+h+.023,w+.043,.063,.036,concrete)
 stripe(m,x,y+.016,z+h*.47,.012,h*.91,iron)
 if(lines)for(let k=1;k<=4;k++)stripe(m,x,y+.017,z+k*h*.125,w*.895,.009,tint(c,.66))
}
function endGates(m,low,d,z,w,h,c){
 for(const sign of pair){
  const g=new Mesh()
  bay(g,low,0,d,z,w,h,c)
  m.merge(g,[0,0,0],sign*PI*.5)
 }
}
function loading(m,low,num,y,z,h,colour){
 for(const sign of pair){
  const g=new Mesh()
  for(let i=0;i<num;i++)bay(g,low,(i-(num-1)*.5)*.918/num,y,z,.744/num,h,i%2?colour:tint(colour,.81))
  m.merge(g,[0,0,0],sign<0?PI:0)
 }
}
function factory(m,low,id){
 const redBrick=brick(0xab6147),c=plaster(0xbdb49e)
 if(id===18){
  // Shipping hall, raised apron, covered docks, split roof skylights.
  walls(m,low,id,0,0,.957,.759,.574,c,{blind:true})
  loading(m,low,4,.386,.13,.34,0x5b6d6a)
  for(const s of pair){
   hardstand(m,0,s*.435,.993,.155,.136,0x83796a)
   m.box(0,s*.426,.472,1,.157,.036,0xb16a38)
  }
  gable(m,low,0,0,1,.872,.58,.296,tin(0x875447),c,{ribs:11})
  endGates(m,low,.484,.041,.393,.411,0x63483f)
  for(const v of pair){
   const u=v*.25
   const roof=new Mesh()
   roof.box(0,0,0,.286,.196,.029,0x4a4340)
   roof.box(0,0,.019,.244,.162,.018,glass(0x588799))
   if(!low)for(const i of [-1,0,1])roof.box(i*.061,0,.032,.011,.166,.008,0xc9c8b8)
   m.merge(roof,[u,.209,.742],0,0,-.595)
  }
 }else if(id===19){
  const tone=tin(0x6c848a)
  walls(m,low,id,0,0,.94,.896,.374,redBrick,{blind:true})
  vault(m,low,0,0,.981,.946,.374,.568,tone,c,9)
  endGates(m,low,.481,.015,.666,.516,blue)
  if(!low){
   for(const s of pair){
    for(let j=0;j<8;j++){
     stripe(m,-.399+j*.113,.454*s,.248,.085,.09,glass(0x466169))
     m.box(.487*s,(j-3.5)*.066,.676,.018,.051,.112,pane)
    }
    m.box(0,.466*s,.378,.984,.038,.045,0xc8b490)
   }
  }
 }else if(id===20){
  // Double span plant with separate longitudinal ridges.
  walls(m,low,id,0,0,.946,.924,.616,redBrick,{cols:7,floors:2,ends:0,band:true})
  for(const s of pair){
   gable(m,low,0,s*.244,.999,.493,.616,.277,s<0?tin(0x505d65):tin(0x576b74),redBrick,{ribs:7,trimColor:0xa8a59b})
   for(const sign of pair){
    const g=new Mesh()
    bay(g,low,s*.233,.48,.03,.315,.471,0x56706d)
    if(!low)stripe(g,s*.233,.488,.684,.193,.081,pane)
    m.merge(g,[0,0,0],sign*PI*.5)
   }
  }
  if(!low)for(let j=0;j<=7;j++)for(const s of pair)m.box((j-3.5)*.132,.464*s,.321,.021,.031,.618,0xcaab84)
 }else if(id===21){
  // Glazed north lights are visible at strategic scale.
  walls(m,low,id,0,0,.946,.917,.602,redBrick,{cols:6,floors:2,ends:4,band:true,door:iron,ledge:concrete})
  const teeth=new Mesh()
  for(let j=0;j<4;j++){
   const y=(j-1.5)*.244
   cap(teeth,low,0,y,.969,.244,.601,[[-.5,0],[.28,.279],[.5,0]],
    [tin(0x82745e),glass(0x688d94)],c,{ridge:0xede0c8,ribs:low?0:6,trimColor:0xb9a88f})
   if(!low)for(let i=0;i<=5;i++){
    const x=(i-2.5)*.191
    teeth.tube([x,y+.069,.886],[x,y+.124,.608],.009,iron,4)
   }
  }
  m.merge(teeth,[0,0,0],-PI*.5)
  if(!low)endGates(m,low,.481,.06,.344,.413,green)
 }else if(id===22){
  const c=brick(0x986348)
  walls(m,low,id,0,0,.942,.94,.503,c,{cols:7,ends:0,band:true})
  for(const s of pair){
   const strip=new Mesh()
   cap(strip,low,0,.34,.995,.315,.516,[[-.5,.202],[.5,0]],tin(0x627671),lime,{ribs:8})
   m.merge(strip,[0,0,0],s>0?0:PI)
  }
  m.box(0,0,.621,.939,.443,.469,plaster(0xac9a80))
  for(const s of pair){
   stripe(m,0,.225*s,.77,.891,.092,glass(0x396173))
   if(!low)for(let j=0;j<=11;j++)m.box((j-5.5)*.08,.228*s,.768,.015,.018,.106,warm)
  }
  gable(m,low,0,0,.997,.507,.851,.181,tin(0x4a5a58),c,{ribs:9})
  endGates(m,low,.481,.031,.389,.622,0x43655e)
  if(!low)for(const s of pair)m.box(.49*s,0,.675,.115,.454,.04,0xb68a48)
 }else if(id===23){
  walls(m,low,id,0,0,.949,.861,.725,plaster(0xc7b58f),{blind:true})
  loading(m,low,3,.436,.03,.552,0x8d4c36)
  flat(m,low,0,0,1,.934,.743,ash,0xbab49f)
  m.box(-.206,-.088,.85,.321,.486,.178,steel(0x859594))
  if(!low){
   for(const s of pair){
    m.box(.481*s,0,.512,.018,.676,.161,pane)
    m.box(.48*s,0,.256,.02,.849,.063,0xa95332)
    for(const i of [-1,0,1])m.box(.497*s,i*.163,.518,.02,.018,.212,concrete)
    fan(m,low,.239,s*.184,.768,.201)
   }
   for(let j=-2;j<=2;j++)m.box(-.203,j*.078-.086,.951,.261,.029,.019,0xb6b19e)
   m.box(.058,.219,.834,.328,.04,.091,steel(0xbaaa95))
  }else fan(m,low,.243,.093,.771,.234)
 }else if(id===24){
  walls(m,low,id,.094,.019,.788,.89,.597,redBrick,{floors:2,cols:4,ends:4,band:true})
  gable(m,low,.105,.012,.824,.935,.601,.243,tin(0x634b3f),redBrick,{ribs:6})
  hardstand(m,-.367,0,.246,.916,.118)
  stack(m,low,-.395,-.195,1.46,.098)
  stack(m,low,-.392,.178,1.18,.072)
  if(!low)for(const sign of pair){
   m.tube([-.395,sign*.198,.419],[-.256,sign*.198,.407],.039,iron,7)
   m.box(.492,sign*.326,.297,.022,.042,.549,concrete)
  }
 }else if(id===25){
  walls(m,low,id,0,-.084,.942,.683,.745,brick(0x8b5b44),{floors:2,cols:7,ends:2,band:true})
  flat(m,low,0,-.084,.968,.711,.771,steel(0x55716d))
  m.box(0,.344,.31,.971,.193,.655,plaster(0xafa586))
  for(const s of pair){
   fan(m,low,s*.149,-.074,.798,.216)
   m.disk(.361*s,-.251,.997,.045,.416,steel(0x9a744f),low?5:10)
   m.disk(.361*s,-.251,1.194,.052,.054,iron,low?5:10)
  }
  if(!low){
   for(let j=0;j<5;j++){
    const x=(j-2)*.18
    m.box(x,.461,.292,.133,.055,.443,steel(0x546465))
    for(let i=0;i<4;i++)stripe(m,x,.493,.156+i*.099,.133,.024,iron)
   }
   m.tube([-.393,.334,.69],[.393,.334,.69],.04,steel(0xbabdac),8)
  }
 }else silo(m,low,id)
}
function shell(id,low=false){
 const m=new Mesh()
 const type=[cabin,dwelling,retail,civic,farm,publicBuilding,factory,factory,factory][Math.floor(id/3)]
 type(m,low,id)
 return m
}
module.exports={shell}
