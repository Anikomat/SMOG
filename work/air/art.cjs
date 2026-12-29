'use strict';
// Original geometry for the aircraft, their cards and the two air defence
// attachments. x forward, y starboard, z up, roughly one metre per unit.
const path=require('path'), fs=require('fs');
const {Mesh,M,PI,TAU,sin,cos,paint,tint}=require('../miniatures/mesh.cjs');
const {render}=require('../miniatures/raster.cjs');
const {image,put,save,bounds}=require('../miniatures/io.cjs');
const V=require('../miniatures/vehicles.cjs');
const dest=path.resolve(__dirname,'../../godot/assets');
const sides=[-1,1], ice=paint(0x99b2b6), ash=paint(0x8a999d),sage=paint(0x737c54), sand=paint(0x969064);
const shadow=paint(0x435360), lip=paint(0xbcc6bf), radome=paint(0x49605f);
const matte=paint(0x586249),stripe=M.unit;
function beam(m,sections,c,y=0,n=12){
 m.loft(sections.map(([x,z,a,b])=>Array.from({length:n},(_,i)=>[x,y+cos(i*TAU/n)*a,z+sin(i*TAU/n)*b])),c)
}
function plank(m,plan,z,k,h,c,dihedral=0){
 m.loft([-1,1].map(i=>plan.map(([x,y])=>[x,y*k,z+y*dihedral+i*h*.5])),c)
}
function canopy(m,x,z,len,w,h,c){
 m.lathe([[z,x,0,len*.5,w],[z+h*.34,x-.06,0,len*.47,w*.94],[z+h*.87,x-.12*len,0,len*.29,w*.73],[z+h,x-.125*len,0,len*.16,w*.48]],M.glass,14);
 for(const xx of [-.265,.078]){
  const h1=xx>0?.91:1;
  m.tube([x+xx*len,-w*.70,z+h*h1*.79],[x+xx*len,w*.70,z+h*h1*.79],.035,c,6);
  for(const k of sides)m.tube([x+xx*len,k*w*.94,z+.06],[x+xx*len,k*w*.6,z+h*h1],.044,c,6)
 }
 m.tube([x-.18*len,-w*.29,z+h*1.015],[x+.04*len,-w*.29,z+h*.934],.044,M.glint,5);
}
function missile(m,x,y,z,l,r,c){
 const back=x-l*.5,head=x+l*.33;
 m.tube([back,y,z],[head,y,z],r,c,8);
 m.tube([head,y,z],[x+l*.5,y,z],r,M.band,8,.016);
 for(const a of [back+l*.105,head-.23]){
  m.box(a,y,z,.28,r*4.8,.044,c);m.box(a,y,z,.27,.04,r*4.3,c)
 }
 m.tube([back-.01,y,z],[back-.055,y,z],r*.76,M.ink);
 m.tube([head-.15,y,z],[head-.085,y,z],r*1.07,M.amber)
}
function pod(m,x,y,z){
 m.tube([x-1,y,z],[x+.9,y,z],.285,matte,12);
 m.tube([x+.88,y,z],[x+1.13,y,z],.30,M.rim,12,.238);
 m.tube([x+1.13,y,z],[x+1.15,y,z],.217,M.gun,12);
 for(let j=0;j<7;j++)m.tube([x+1.15,y+cos(j*TAU/7)*.146,z+sin(j*TAU/7)*.146],[x+1.171,y+cos(j*TAU/7)*.146,z+sin(j*TAU/7)*.146],.042,M.hole,6)
}
function nozzle(m,x,y,z,r){
 m.tube([x+1.,y,z],[x,y,z],r*1.17,M.metal,14,r);
 m.tube([x+.19,y,z],[x+.11,y,z],r*1.047,M.rim,14);
 m.tube([x-.04,y,z],[x-.06,y,z],r*.84,M.hole,14);
 m.tube([x-.064,y,z],[x-.074,y,z],r*.39,0x6d36d42,12)
}
function mig29(){
 const m=new Mesh();
 beam(m,[[-6.6,.05,.37,.19],[-4,.13,1.54,.56],[0,.11,1.7,.72],[3.39,.28,.86,.68],[5.36,.26,.71,.67],[6.78,.16,.51,.52]],ice);
 beam(m,[[6.76,.16,.52,.52],[7.52,.12,.39,.39],[8.8,.04,.095,.115]],radome);
 m.tube([8.6,0,.04],[9.6,0,.04],.055,M.nickel);
 for(const k of sides){
  beam(m,[[-6.69,-.28,.58,.57],[-5.,-.26,.77,.81],[-1.6,-.25,.89,.84],[1.35,-.36,.79,.7],[2.22,-.42,.64,.52]],ash,1.27*k);
  m.box(2.21,1.27*k,-.44,.17,1.13,.85,M.ink,.08);
  m.box(2.28,1.27*k,-.034,.3,1.31,.097,ice);
  nozzle(m,-7.37,k*1.27,-.27,.564);
  plank(m,[[4.82,.5],[.09,2.33],[-2.48,5.7],[-4.32,5.63],[-3.26,.55]],.27,k,.23,ice,-.024);
  plank(m,[[2.7,.68],[-.12,2.35],[-1.41,1.64],[-1.02,.72]],.405,k,.065,shadow);
  plank(m,[[-1.3,3.83],[-2.49,5.67],[-3.93,5.67],[-3.37,4.83]],.314,k,.079,paint(0x738f9c),-.024);
  plank(m,[[-2.48,5.26],[-2.84,5.66],[-4.27,5.6],[-4.17,5.22]],.32,k,.13,stripe,-.024);
  plank(m,[[-4.22,1.37],[-6.62,4.03],[-8.16,3.92],[-7.39,1.06]],.04,k,.16,ash,-.06);
  const rud=new Mesh();
  rud.profile([[-3.41,.4],[-5.7,3.28],[-6.87,3.3],[-6.84,.17]],0,.181,paint(0x748f97));
  rud.profile([[-5.51,3.0],[-5.7,3.34],[-6.87,3.36],[-6.87,3.02]],0,.195,stripe);
  rud.box(-6.37,0,1.8,.39,.19,.3,M.band);
  m.merge(rud,[0,1.26*k,0],0,0,-k*.102);
  for(const y of [2.55,3.74,4.88])missile(m,1.19-y*.735,y*k,-.14-y*.047,y<3?3.6:2.61,.122,M.nickel)
 }
 canopy(m,3.9,.71,3.4,.57,.72,shadow);
 beam(m,[[-4.8,.45,.2,.18],[-1.3,.69,.65,.47],[2.72,.74,.52,.57]],paint(0x7894a1));
 m.tube([3.42,.12,.05],[3.42,.12,1.],.047,M.gun);
 return m
}
function mig31(late=true){
 const m=new Mesh();
 beam(m,[[-8.81,0,1.62,.73],[-5.,.06,1.84,.92],[2.3,.11,1.69,1.07],[4.2,.17,1.,1.04],[7.41,.18,.86,.87]],ash);
 beam(m,[[7.31,.18,.88,.89],[8.53,.13,.72,.71],[10.48,.05,.118,.13]],shadow);
 m.tube([10.37,0,.04],[11.29,0,.05],.047,M.rim);
 for(const k of sides){
  m.profile([[-8,-.88],[-7,1.24],[3.99,1.2],[3.56,-.89]],1.34*k,1.67,ash);
  m.profile([[3.51,-.74],[3.99,1.12],[4.16,1.12],[3.67,-.74]],1.4*k,1.38,M.ink);
  m.box(3.96,k*1.42,1.20,.57,1.68,.107,lip);
  m.box(-1.,k*1.94,1.22,8.7,.105,.12,lip);
  nozzle(m,-9.35,k*1.08,0,.951);
  plank(m,[[1.95,1.56],[-3.62,6.71],[-5.51,6.79],[-4.99,1.74]],.81,k,.274,paint(0x9ba8ab),-.106);
  plank(m,[[-1.63,4.81],[-3.61,6.71],[-5.51,6.78],[-4.8,6.1]],.96,k,.054,shadow,-.106);
  plank(m,[[-5.58,1.49],[-8.41,4.27],[-10.32,4.22],[-9.18,1.46]],-.2,k,.19,ash,.018);
  m.profile([[-4.36,1.],[-7.26,3.89],[-8.76,3.97],[-8.39,.36]],k*1.67,.24,paint(0x7c8988));
  m.profile([[-6.94,3.61],[-7.26,3.98],[-8.76,4.04],[-8.79,3.64]],k*1.67,.29,stripe);
  m.box(-7.94,k*1.67,2.43,.78,.262,.56,M.band);
  m.box(-4.69,k*6.62,.296,1.87,.26,.14,stripe);
  for(const y of [3.,4.73])missile(m,1.2-y*.82,y*k,-.25,3.88,.17,M.band);
  if(late)for(const x of [1.62,-3.36])missile(m,x,k*.52,-1.16,4.53,.202,lip);
 }
 m.box(-1.,0,1.19,10.82,.82,.19,paint(0x798784),.17);
 canopy(m,late?4.94:5.66,.95,late?4.32:2.616,.72,.89,shadow);
 if(late)m.box(4.65,0,1.64,.244,1.3,.303,ash);
 m.box(7.04,0,.91,.35,1.21,.16,stripe);
 return m
}
function su25(){
 const m=new Mesh(), olive=paint(0x75774a),ochre=paint(0xb39f69);
 beam(m,[[-7.,.76,.16,.2],[-5.68,.45,.39,.54],[-1.64,.14,1.15,1.02],[2.5,.13,.99,1.06],[4.49,.02,.78,.94],[6.43,-.2,.61,.71],[7.33,-.28,.28,.273]],olive);
 beam(m,[[6.93,-.26,.511,.47],[7.46,-.32,.21,.235]],shadow);
 for(const k of sides){
  plank(m,[[2.12,.66],[.32,7.16],[-1.59,7.16],[-2.33,.66]],.86,k,.27,olive,-.085);
  plank(m,[[1.67,2.25],[.86,5.22],[-.26,4.97],[-1.81,3.98],[-1.44,2.6]],1.005,k,.037,ochre,-.085);
  plank(m,[[-.6,5.04],[-.29,6.88],[-1.48,6.75],[-1.59,5.46]],1.01,k,.044,matte,-.085);
  m.tube([-2.14,7.05*k,.235],[1.06,7.05*k,.235],.234,matte,10,.137);
  m.box(-.23,6.59*k,.496,1.49,.334,.052,stripe);
  beam(m,[[-4.77,.14,.47,.465],[-3.59,.23,.63,.7],[1.29,.17,.66,.735],[2.11,.12,.54,.63]],ochre,k*1.12);
  nozzle(m,-5.08,k*1.12,.17,.406);
  m.tube([2.13,k*1.12,.127],[2.18,k*1.12,.127],.494,M.ink);
  for(const y of [2.15,3.21,4.29,5.35,6.2]){
   m.box(.03,y*k,.052,1.31,.14,.7,matte);
   if(y<5)pod(m,.31,y*k,-.321);else missile(m,.14,y*k,-.34,2.53,.113,lip)
  }
  plank(m,[[-4.66,.19],[-6.25,3.6],[-7.54,3.55],[-6.96,.17]],.55,k,.16,olive,.018)
 }
 m.profile([[-3.6,.87],[-5.93,3.55],[-6.97,3.55],[-6.49,.62]],0,.244,matte);
 m.profile([[-5.7,3.31],[-5.93,3.62],[-6.97,3.62],[-6.93,3.35]],0,.26,stripe);
 canopy(m,4.31,.697,2.44,.59,.902,matte);
 m.tube([6.25,.331,-.3],[7.93,.37,-.3],.054,M.iron);
 return m
}

function hind(phase,card=false){
 const m=new Mesh(), khaki=paint(0x8a8b55),blue=paint(0x829a99);
 beam(m,[[-4.9,1.03,.49,.63],[-3.1,.39,1.12,1.14],[.75,.04,1.29,1.26],[2.26,.03,1.09,1.24],[4.69,-.21,.76,.77],[5.12,-.42,.48,.39]],khaki);
 beam(m,[[-10.22,1.42,.26,.31],[-8.26,1.4,.34,.37],[-4.62,1.02,.62,.73],[-2.68,.81,.83,.81]],matte);
 beam(m,[[-3.1,-.35,.59,.57],[.66,-.69,.94,.65],[3.7,-.48,.61,.55]],blue);
 for(const k of sides){
  beam(m,[[-2.34,1.35,.4,.35],[-1.08,1.34,.57,.59],[.94,1.35,.52,.56],[1.35,1.36,.418,.382]],sage,.53*k);
  m.tube([1.29,.53*k,1.32],[1.41,.53*k,1.32],.365,M.iron,10);
  m.ball([1.43,.53*k,1.32],.12,.219,.221,khaki);
  m.tube([-.79,.98*k,1.09],[-1.74,1.56*k,1.13],.36,M.metal,10,.312);
  m.tube([-1.74,1.56*k,1.13],[-1.79,1.58*k,1.13],.27,M.hole);
  for(const x of [-2.15,-1.41,-.67,.07,.81]){
   m.box(x,1.119*k,.414,.47,.211,.453,M.iron,.065);
   m.box(x,1.159*k,.422,.409,.212,.345,M.glass,.065)
  }
  m.box(-1.08,1.18*k,-.217,1.31,.096,.18,stripe);
  plank(m,[[.29,1.03],[-.56,3.31],[-1.61,3.25],[-1.33,.95]],1.08,k,.16,khaki,-.27);
  plank(m,[[-7.59,.18],[-8.08,1.95],[-8.87,1.951],[-8.31,.16]],1.39,k,.133,sage,-.085);
  for(const y of [1.78,2.63]){
   m.box(-.51,k*y,.71-y*.26,1.1,.131,.61,matte);
   pod(m,-.18,y*k,.28-y*.27)
  }
  for(const z of [-.18,.16])missile(m,-.61,3.27*k,z-.17,1.95,.126,M.gun);
  m.tube([-1.7,.67*k,-.413],[-2.1,1.13*k,-.94],.18,M.iron);
  m.tube([-2.1,1.08*k,-.93],[-2.1,1.25*k,-.93],.334,M.tyre);
  m.tube([-2.1,1.26*k,-.93],[-2.1,1.29*k,-.93],.148,sage);
 }
 canopy(m,3.83,.09,2.26,.731,.942,matte);
 canopy(m,2.27,.78,2.11,.74,.981,matte);
 m.ball([4.61,0,-.78],.43,.399,.355,M.iron);
 m.ball([4.822,0,-.758],.254,.263,.256,M.pane);
 m.tube([2.4,.98,-.26],[5.75,.83,-.36],.096,M.gun);
 m.tube([2.4,.98,-.57],[5.75,.83,-.67],.096,M.gun);
 m.profile([[-9.44,1.11],[-9.88,3.62],[-10.63,3.62],[-10.33,.62]],0,.226,sage);
 m.box(-10.24,0,3.27,.78,.29,.26,stripe);
 for(const x of [-5.9,-6.33])m.tube([x,0,1.224],[x+.201,0,1.224],.601,stripe,10);
 m.tube([-10.19,-.36,3.12],[-10.19,.28,3.12],.116,M.gun);
 for(let j=0;j<3;j++){
  const a=j*TAU/3+phase*TAU/8+.24;
  const blade=new Mesh();
  blade.box(.79,0,0,1.61,.042,.166,M.iron);
  blade.box(1.51,0,0,.188,.053,.162,M.amber);
  m.merge(blade,[-10.19,-.361,3.12],0,a)
 }
 m.disk(0,0,2.06,.209,.707,M.metal);
 m.disk(0,0,2.34,.566,.187,M.gun);
 m.disk(0,0,2.52,.26,.211,M.rim);
 for(let j=0;j<5;j++){
  const blade=new Mesh(),a=j*TAU/5-phase*TAU/40+.337;
  blade.tube([.1,0,0],[1.02,0,0],.089,M.rim);
  blade.box(4.79,0,0,7.49,.334,.057,M.iron);
  blade.box(8.373,0,0,.34,.35,.062,M.amber);
  m.merge(blade,[0,0,2.387],a,card?0:-.019)
 }
 return m
}

function earlyJet(type){
 if(type===1){
  // The older interceptor has a single cockpit, a longer nose and no
  // belly weapons. Keep the box intakes and widely spaced twin fins.
  const m=mig31(false);
  return m
 }
 const m=new Mesh(), attack=type===2;
 const finish=attack?ochreGreen():ice;
 beam(m,[[-8.4,.13,.63,.69],[-6.,.11,.89,.951],[-1.8,0,1.08,1.09],[2.48,.05,1.06,1.12],[5.41,.08,.87,.884],[7.61,0,.658,.69]],finish);
 if(attack){
  m.tube([7.52,0,0],[7.74,0,0],.652,M.iron,12);
  m.tube([7.74,0,0],[8.28,0,0],.389,radome,12,.086);
  m.tube([7.,.55,.415],[9.07,.67,.521],.039,M.nickel);
 }else{
  beam(m,[[7.55,0,.658,.69],[8.32,.013,.545,.55],[9.43,-.085,.06,.064]],radome);
  m.tube([9.28,0,-.081],[10.12,0,-.1],.044,M.iron)
 }
 nozzle(m,-8.99,0,.13,.616);
 for(const k of sides){
  if(!attack){
   m.profile([[-4.21,.34],[3.3,.807],[2.88,-.792],[-3.96,-.71]],k*1.03,.693,ash);
   m.profile([[2.95,-.678],[3.34,.69],[3.49,.687],[3.09,-.666]],k*1.03,.623,M.ink)
  }
  plank(m,[[2.23,.88],[.04,3.21],[-3.,3.42],[-3.84,.49]],.61,k,.307,finish,-.01);
  const wing=attack?[[.04,3.01],[-1.96,6.63],[-3.87,6.56],[-2.92,2.22]]:[[.536,2.431],[-3.94,6.02],[-5.45,6.01],[-2.67,2.31]];
  plank(m,wing,.88,k,.127,finish,-.072);
  let end=wing[1];
  m.box(end[0]-.832,k*(end[1]-.23),.53,1.41,.34,.073,stripe);
  plank(m,[[-5.31,.48],[-7.48,3.42],[-8.81,3.27],[-8.24,.631]],.012,k,.16,finish,-.035);
  if(attack){pod(m,.83,1.64*k,-.021);pod(m,-.3,2.68*k,-.027)}
  else{missile(m,.992,k*1.82,-.33,3.122,.152,M.band);missile(m,.382,k*2.623,-.24,2.187,.107,lip)}
 }
 m.profile([[-3.61,.781],[-6.93,3.62],[-8.043,3.68],[-7.71,.43]],0,.225,attack?matte:ash);
 m.box(-7.3,0,3.38,1.293,.243,.215,stripe);
 canopy(m,4.83,.841,2.83,.658,.892,shadow);
 return m
}
function ochreGreen(){return paint(0x93975e)}
function plane(era,t){
 if(era===0)return earlyJet(t);
 const m=[mig29,mig31,su25][t]();
 if(era===2){
  for(let k of sides){
   if(t===0){
    m.box(-.5,k*2.26,.39,1.63,.21,.15,shadow);
    missile(m,.22,k*.787,-1.133,3.08,.116,M.band)
   }else if(t===1){
    m.tube([3.3,k*2.01,.974],[6.486,k*1.284,1.037],.059,M.metal);
    m.box(-7.115,1.664*k,2.512,.284,.33,.47,stripe)
   }else{
    m.tube([4.15,.763*k,-.453],[6.81,.673*k,-.44],.16,matte,10);
    m.box(-3.54,k*.91,.722,1.66,.34,.47,sand,.13)
   }
  }
  if(t===2)m.ball([7.045,0,-.294],.531,.486,.422,M.pane)
  else beam(m,[[-4.9,.76,.32,.218],[-1.57,1.031,.66,.465],[1.821,1.02,.57,.421]],paint(0x536c77))
 }
 return m
}
function flakBody(phase,card){
 const m=new Mesh(),s={...V.find(1),l:6.49,w:3.145};
 for(const k of sides)V.tracks(m,s,k,phase,card);
 m.hull([[.45,0,5.77,2.16,.27],[1.18,.181,6.29,2.67,.29],[1.57,.024,6.15,2.91,.43]],sage);
 for(const k of sides){
  m.box(0,k*1.343,1.13,6.31,.52,.199,matte,.068);
  for(let x=-2.43;x<2.75;x+=.83)m.box(x,1.435*k,1.29,.791,.334,.215,sage,.052);
  m.box(2.826,k*1.15,1.531,.384,.29,.183,M.iron);
  m.ball([3.05,k*1.145,1.54],.087,.137,.122,M.head);
  m.box(1.742,k*1.438,1.403,.437,.18,.16,stripe)
 }
 m.disk(2.08,.55,1.597,.427,.08,matte);
 m.box(2.43,.58,1.667,.147,.438,.164,M.glass);
 for(let j=0;j<8;j++)m.box(-2.146-j*.1,0,1.584,.049,1.78,.084,M.gun);
 return m
}
function dish(m,phase,x,y,z,r){
 const k=new Mesh();
 k.tube([0,0,0],[.18,0,0],r*.94,matte,14,r);
 k.tube([.18,0,0],[.204,0,0],r*.94,M.iron,14);
 for(const side of sides){
  k.tube([.206,side*r*.83,.042],[r*.61,0,0],.023,M.nickel);
  k.tube([.203,0,side*r*.821],[r*.61,0,0],.022,M.rim)
 }
 k.tube([r*.59,0,0],[r*.79,0,0],.059,M.band);
 m.merge(k,[x,y,z],phase*TAU/4+.69,.27);
}
function flakTop(phase){
 const m=new Mesh();
 m.disk(0,0,1.62,1.253,.253,matte);
 m.hull([[1.671,0,2.9,2.675,.316],[2.34,-.097,2.695,2.48,.265],[2.727,-.302,2.04,2.126,.319]],sage);
 for(const k of sides){
  m.box(1.142,.931*k,2.198,.706,.556,.69,matte,.045);
  m.box(.03,1.227*k,2.18,.71,.106,.297,stripe);
  m.disk(-.36,k*.62,2.792,.386,.141,matte);
  m.box(-.213,k*.62,2.916,.321,.414,.161,M.glass);
  for(const z of [2.038,2.399]){
   const y=.264*k;
   m.box(1.44,y,z,.84,.299,.244,M.gun,.032);
   m.tube([1.49,y,z],[3.86,y,z+.65],.077,M.iron);
   m.tube([1.683,y,z+.06],[2.81,y,z+.357],.112,M.metal);
   m.tube([3.74,y,z+.61],[4.,y,z+.681],.091,M.black);
   m.tube([3.76,y,z+.623],[3.835,y,z+.644],.098,M.rim)
  }
 }
 m.disk(-1.3,0,2.613,.179,1.286,M.metal);
 dish(m,phase,-1.27,0,3.359,.74);
 return m
}
function osaBody(phase,card){
 const m=new Mesh();
 m.hull([[.52,0,7.77,2.06,.35],[1.32,.07,9.09,2.693,.51],[1.934,-.086,8.91,2.786,.51]],sage);
 m.hull([[1.91,3.018,2.504,2.729,.27],[2.69,2.943,1.79,2.46,.138]],matte);
 for(const k of sides){
  const y=k*1.226;
  for(const x of [-2.95,0,2.95]){
   m.tube([x,y-.233,.628],[x,y+.233,.628],.614,M.tyre,16);
   m.tube([x,y,.626],[x,y+.26*k,.626],.397,matte,12);
   m.tube([x,y+.26*k,.626],[x,y+.311*k,.626],.188,sage,10);
   for(let j=0;j<22;j++){
    const angle=(j+.25*phase)*TAU/22;
    const tread=new Mesh();tread.box(.603,0,0,.057,.488,.107,M.rubber);
    m.merge(tread,[x,y,.628],0,angle)
   }
   m.box(x,y,1.38,1.66,.604,.112,matte,.09)
  }
  m.box(-.56,1.367*k,1.78,1.217,.113,.191,stripe);
  m.box(3.03,1.301*k,2.264,1.069,.145,.511,M.glass,.051);
  m.profile([[4.21,2.067],[3.956,2.563],[3.827,2.574],[4.097,2.045]],.545*k,.931,M.glass);
  m.box(4.47,.942*k,1.643,.124,.229,.131,M.head);
  m.box(-2.337,k*.983,2.126,2.853,.522,.32,matte,.07)
 }
 for(let j=0;j<13;j++)m.box(-3.894+.139*j,0,1.978,.078,1.06,.06,M.iron);
 return m
}
function osaTop(phase,early){
 const m=new Mesh();
 m.disk(0,0,2.17,1.07,.471,matte);
 m.box(-.08,0,2.622,1.853,1.62,.714,sage,.112);
 for(const k of sides){
  const pack=new Mesh();
  const count=early?2:3;
  for(let j=0;j<count;j++){
   const y=k*(.54+.429*j);
   if(early)missile(pack,0,y,.08,3.31,.177,lip);
   else{
    pack.box(0,y,0,3.563,.406,.442,sage,.039);
    pack.box(1.792,y,0,.061,.399,.419,M.iron,.021);
    pack.box(-1.795,y,0,.069,.383,.413,M.metal,.038);
    for(const xx of [-1.12,1.15])pack.box(xx,y,.018,.157,.423,.471,matte)
   }
  }
  m.merge(pack,[-.16,0,3.183],0,.203);
  m.ball([1.06,k*.57,2.843],.31,.272,.297,radome,10);
  m.box(-.071,.844*k,2.624,.6,.033,.197,stripe)
 }
 m.box(.071,0,3.19,.473,.306,1.68,matte);
 m.tube([.75,0,2.98],[1.33,0,3.022],.373,M.pane,10,.287);
 dish(m,phase,0,0,4.225,.734);
 return m
}
function torBody(phase,card){
 const m=new Mesh();
 const s={...V.find(1),l:7.59,w:3.25};
 for(const k of sides)V.tracks(m,s,k,phase,card);
 m.hull([[.493,0,6.74,2.461,.191],[1.396,0,7.51,3.07,.317],[2.11,-.138,6.981,3.109,.232]],matte);
 for(const k of sides){
  m.box(.132,1.448*k,1.246,7.457,.492,.219,sage,.071);
  m.box(2.833,.866*k,2.157,.644,.736,.167,sage,.1);
  m.box(3.182,.86*k,2.226,.123,.571,.14,M.glass);
  m.box(.147,k*1.55,1.821,1.208,.06,.222,stripe)
 }
 for(let i=0;i<11;i++)m.box(-3.391+.111*i,0,2.149,.049,1.844,.1,M.iron);
 return m
}
function torTop(phase){
 const m=new Mesh();
 m.hull([[2.1,0,4.325,2.945,.296],[3.265,0,3.882,2.608,.224]],sage);
 m.box(1.862,0,3.262,.771,2.472,1.672,matte,.186);
 m.box(2.266,0,3.242,.065,2.174,1.416,M.iron);
 for(let j=0;j<8;j++)m.box(2.31,0,2.641+.159*j,.04,2.004,.037,M.rim);
 for(const k of sides){
  for(let j=0;j<4;j++)m.box(1.072-j*.529,.737*k,3.362,.493,.525,.118,matte,.036);
  m.box(.164,k*1.361,3.06,.927,.077,.249,stripe)
 }
 m.disk(-1.612,0,3.912,.145,1.118,M.iron);
 const plate=new Mesh();
 plate.box(0,0,0,.367,2.244,1.13,matte,.107);
 plate.box(.192,0,0,.062,2.061,.941,M.rim,.082);
 m.merge(plate,[-1.57,0,4.637],phase*PI*.5+.29,.21);
 return m
}

const AA=[flakBody,osaBody,torBody,flakTop,p=>osaTop(p,true),p=>osaTop(p,false),torTop];
function whole(t,e){
 if(t>=3)return plane(e,t-3);
 if(t===0)return hind(0,true);
 const hull=t===1?0:e===2?2:1;
 const m=AA[hull](0,true);
 m.merge(AA[t===1?3:4+e](0));
 return m
}
function card(m,w,h,t,e){
 const yaw=[.295,.524,.455,.61,.455,.687][t];
 const pitch=[.357,.311,.333,.553,.505,.58][t], zc=Math.sqrt(1-pitch*pitch);
 const x=[],y=[];
 for(const [X,Y,Z] of m.v){
  x.push(X*cos(yaw)-Y*sin(yaw));
  y.push((X*sin(yaw)+Y*cos(yaw))*pitch-Z*zc)
 }
 const scale=Math.min((w-6)/(Math.max(...x)-Math.min(...x)),(h-4)/(Math.max(...y)-Math.min(...y)));
 const cx=w*.5-(Math.min(...x)+Math.max(...x))*.5*scale;
 const cy=h*.51-(Math.min(...y)+Math.max(...y))*.5*scale;
 const pic=render(m,{width:w,height:h,cx,cy,yaw,pitch,scale,ss:w<90?6:4,ground:false,card:true,camouflage:t===3||t===4?0:1+e*1.5});
 for(let i=0;i<pic.data.length;i+=4){
  const d=pic.data;
  if(d[i+3]!==255)continue;
  const rim=d[i+1]<70?1.32:1.04;
  d[i]=Math.min(255,d[i]*rim+2);d[i+1]=Math.min(255,d[i+1]*rim+6);d[i+2]=Math.min(255,d[i+2]*rim+12)
 }
 return pic
}
function cards(){
 const contact=image(6*155,3*99,0x0b2231ff);
 for(const [w,h,title] of [[144,82,'air_cards'],[72,36,'air_chips']]){
  const sheet=image(w*6,h*3);
  for(let e=0;e<3;e++)for(let t=0;t<6;t++){
   const m=whole(t,e);
   const img=card(m,w,h,t,e);
   put(sheet,img,t*w,e*h);
   if(w>90)put(contact,img,t*155+6,e*99+10)
  }
  save(path.join(dest,title+'.png'),sheet)
 }
 save(path.join(__dirname,'profiles.png'),contact)
}
function atlas(sky){
 const h=sky?76:80,w=sky?128:112,n=sky?53:28,title=sky?'air_wings':'air_defence',across=32;
 const sheet=image(w*across,h*n);
 const preview=image(w*6,h*(sky?10:8),0x526340ff);
 let errors=[],count=0;
 for(let row=0;row<n;row++){
  const fixed=sky&&row>=8;
  const phase=sky?row%8:row%4;
  let part;
  let scale=sky?4.32:8,cy=sky?(fixed?41:48):51;
  if(fixed){
   const jet=Math.floor((row-8)/5);
   part=new Mesh();
   const bank=((row-8)%5-2)*.336;
   part.merge(plane(Math.floor(jet/3),jet%3),[0,0,0],0,0,-bank);
  }else if(sky)part=hind(phase);
  else{
   const idx=Math.floor(row/4);
   part=AA[idx](phase,false);
  }
  for(let i=0;i<32;i++){
   const pic=render(part,{width:w,height:h,cx:w/2,cy,scale,yaw:(i+4)*TAU/32,
    ss:3,ground:!sky&&row<12,camouflage:sky?(fixed&&Math.floor((row-8)/5)%3!==2?0:2):2.7});
   const [x0,y0,x1,y1]=bounds(pic,170);
   if(x0<1||x1>w-2||y0<1||y1>h-2||x1<x0)errors.push([row,i,x0,y0,x1,y1]);
   put(sheet,pic,i*w,row*h);count++;
   const sel=sky?(fixed?(row-8)%5===2:row===2):row%4===0;
   if(sel&&[0,3,9,12,17,29].includes(i))put(preview,pic,[0,3,9,12,17,29].indexOf(i)*w,(sky?(fixed?1+Math.floor((row-8)/5):0):row/4)*h)
  }
 }
 if(errors.length)throw Error(title+' clipped '+errors.length+' '+JSON.stringify(errors.slice(0,9)));
 save(path.join(dest,title+'.png'),sheet);
 save(path.join(__dirname,title+'_preview.png'),preview);
 console.log(title,sheet.width,sheet.height,count,'verified')
}
module.exports={AA,hind,plane};
if(require.main===module){
 const mode=process.argv[2];
 if(!mode||mode==='cards')cards();
 if(!mode||mode==='flak')atlas(false);
 if(!mode||mode==='wings')atlas(true);
}
