'use strict';
const {PI,TAU,sin,cos,add,sub,mul,mix,tint,paint,cloth,M,Mesh}=require('./mesh.cjs');
// Measured envelopes. Geometry is authored locally in x-forward coordinates.
// id, length, beam, deck, wheels (negative = tyres), trunnion x,
// turret top, gun line (height), tip from pivot, tip rise, recoil, finish.
const rows=[
 [1,6.74,3.15,1.61,6,-.25,2.13,1.91,3.43,.06,.12,0x77835b],
 [2,6.86,3.60,1.47,6,-.09,2.25,1.85,6.19,.06,.36,0x777e52],
 [3,5.75,2.35,1.73,-2,.04,2.31,2.02,2.18,.08,.08,0x808661],
 [4,6.97,3.25,1.71,6,-1.35,2.91,2.31,5.51,1.01,.62,0x7c8056],
 [5,7.37,2.50,2.72,-3,0,0,1.6,0,0,0,0x788053],
 [8,7.65,2.90,1.82,-4,.69,2.35,2.09,2.23,.1,.08,0x6f8065],
 [9,7.14,3.20,1.6,6,.04,2.18,1.96,4.29,.1,.23,0x74845d],
 [10,6.63,3.30,1.46,5,.02,2.28,1.84,6.00,.07,.35,0x858459],
 [11,7.01,3.60,1.47,6,.03,2.22,1.85,6.01,.07,.37,0x687959],
 [12,6.76,2.94,1.54,6,-.87,2.04,1.85,2.50,.06,.16,0x6a7764],
 [13,6.91,3.14,1.55,6,1.08,2.26,1.92,3.1,.12,.28,0x748369],
 [14,7.26,2.85,1.52,7,-1.48,2.29,1.92,5.13,.97,.52,0x768155],
 [15,10.45,3.38,1.87,7,-2.45,2.97,2.61,10.34,1.93,.9,0x858653],
 [16,6.45,2.82,1.56,6,1.64,1.89,1.77,.98,0,0,0x6f8067],
 [17,7.04,2.5,2.48,-3,0,0,1.6,0,0,0,0x67795a],
];
const specs=rows.map(([id,l,w,h,n,x,roof,bore,tip,rise,kick,color],index)=>({
 id,l,w,h,n,x,roof,bore,tip,rise,kick,color:paint(color),index,
 turretIndex:[5,16,17].includes(id)?-1:index-Number(id>5),
 tank:[2,10,11].includes(id),art:[4,14,15].includes(id),truck:[5,17].includes(id),
 shift:id===15?3.7:0,camouflage:[2,8,11,9,12,14,15].includes(id)?id:0
}));
const find=id=>specs.find(s=>s.id===id);
const sides=[-1,1];
function wheelRadius(s){
 if(s.n<0)return s.id===3?.541:s.id===8?.556:s.id===5?.586:.531;
 return s.id===10?.408:s.tank?.37:s.id===15?.405:s.id===13?.33:.307
}
// The four sprites cover one repeat, not a whole revolution. Six tyre
// sectors and four road-wheel sectors determine the distance per repeat.
function repeatLength(s){return TAU*wheelRadius(s)/(s.n<0?6:4)}
function vent(m,x,y,z,length,width,num,c,along=false){
 m.box(x,y,z+.015,length,width,.055,M.hole);
 const pitch=(along?width:length)/num;
 for(let j=0;j<num;j++){
  const p=pitch*(j+.5-num/2);
  m.box(x+(along?0:p),y+(along?p:0),z+.052,along?length:pitch*.58,along?pitch*.58:width,.046,c)
 }
}
function hatch(m,x,y,z,r,c,scope=false){
 m.disk(x,y,z+.028,r,.08,M.edge,12);
 m.disk(x,y,z+.079,r*.94,.064,c,12,r*.88);
 m.box(x-r*.82,y,z+.12,.083,r*1.25,.075,tint(c,.75));
 m.tube([x+.04,y-.08,z+.156],[x+.04,y+.08,z+.156],.024,M.iron,5);
 if(scope){
  m.box(x+.17,y,z+.13,.145,.27,.117,tint(c,.8));
  m.box(x+.212,y,z+.184,.09,.22,.064,M.glass);
  m.box(x+.246,y,z+.212,.03,.15,.023,M.glint)
 }
}
function aerial(m,x,y,z,c,length=.99){
 m.tube([x,y,z],[x,y,z+.21],.066,c,7,.05);
 m.tube([x,y,z+.17],[x-.104,y,z+length],.039,M.black,5,.016);
 m.tube([x-.098,y,z+length-.05],[x-.11,y,z+length+.065],.023,M.rim,5)
}
function lamp(m,x,y,z,r=.107){
 m.tube([x-.10,y,z],[x+.035,y,z],r*1.17,M.ink);
 m.tube([x+.036,y,z],[x+.063,y,z],r,M.lamp,8,r*.86);
 m.tube([x+.063,y,z],[x+.07,y,z],r*.58,M.head);
}
function tyre(m,x,y,z,r,w,sign,c,phase,big,card){
 const a=y-sign*w*.5,b=y+sign*w*.5;
 function cyl(radius,lo,hi,mat,n=16){
  m.tube([x,b+sign*lo,z],[x,b+sign*hi,z],radius,mat,n)
 }
 cyl(r,-w,-.052,M.tyre);
 m.tube([x,b-sign*.1,z],[x,b,z],r,M.rubber,16,r*.87);
 cyl(.79*r,-.008,.014,M.tyre);
 cyl(.67*r,.014,.02,M.ink);
 cyl(.533*r,.015,.038,tint(c,.66));
 cyl(.37*r,.039,.054,c);
 cyl(.23*r,.055,.089,tint(c,.58));
 cyl(.125*r,.09,.099,M.rim);
 // Staggered lugs and six rotating hub bolts track the distance travelled.
 for(let j=0;j<6;j++){
  const t=(j-phase*.25)*TAU/6;
  m.tube([x+r*.417*cos(t),b+.026*sign,z+r*.417*sin(t)],[x+r*.417*cos(t),b+.058*sign,z+r*.417*sin(t)],card?.03:.044,M.rim,5)
 }
 for(let j=0;j<18;j++){
  const t=(j+.166-.75*phase)*TAU/18;
  const pt=(phi,k,h)=>[x+cos(phi)*r*k,y+sign*w*h,z+sin(phi)*r*k];
  m.poly([pt(t-.084,1.014,-.52),pt(t+.061,1.014,-.52),pt(t+.18,1.014,.46),pt(t+.045,1.014,.46)],j%3?M.rubber:M.tread);
  m.poly([pt(t+.045,1.014,.46),pt(t+.18,1.014,.46),pt(t+.16,.83,.52),pt(t+.077,.83,.52)],j%3?M.rubber:0x565550)
 }
}
function roadWheel(m,x,y,z,r,w,k,c,phase,card,drive=false){
 const yf=y+k*w*.46;
 function wheel(rad,offset,width,mat){
  m.tube([x,yf+k*(offset-width),z],[x,yf+k*offset,z],rad,mat,12);
 }
 wheel(r,-.03,w*.8,M.tyre);
 wheel(r*.85,0,.06,c);
 wheel(r*.68,.012,.02,tint(c,.68));
 wheel(r*.39,.027,.02,tint(c,1.35));
 wheel(r*.20,.060,.04,M.rim);
 wheel(r*.11,.071,.02,tint(c,1.35));
 let n=drive?10:(card?8:4);
 for(let j=0;j<n;j++){
  const a=(j-phase*.25)*TAU/n,ax=x+r*.565*cos(a),az=z+r*.565*sin(a);
  m.tube([ax,yf+k*.01,az],[ax,yf+k*.026,az],r*(drive?.115:.082),drive?M.ink:tint(c,1.45),5);
 }
}
function tracks(m,s,k,phase,card){
 const {l,w,n,tank,color:c,id}=s, width=tank?.57:(id===15?.62:.43);
 const y=k*(w*.5-width*.5-.052),end=l*.46;
 const r=wheelRadius(s);
 const z=r+.095,top=tank?1.074:(id===15?1.19:.956);
 let path=[[-end+.1,top-.08],[-end,.6],[-end+.64,.06],[end-.68,.06],[end,.64],[end-.11,top-.052]];
 m.profile(path,y,width*.58,M.ink);
 const side=y+k*.5*width;
 m.profile([[-end,.69],[-end+.68,.018],[end-.69,.018],[end,.69],[end-.67,.168],[-end+.69,.168]],y,.028,M.tyre);
 // Each repeat carries three links. On the ground run the shoe must
 // move toward -X as the chassis advances along +X.
 const run=end*2-1.14,period=repeatLength(s);
 const count=3*Math.round(run/period),step=run/count;
 for(let i=0;i<count;i++){
  let x=-end+.57+((i+.5-phase*.75+count)%count)*step;
  m.box(x,side,.083,step*.77,.095,.118,i%3===0?M.patina:M.tread)
 }
 for(let j=0;j<path.length;j++){
  let [ax,az]=path[j],[bx,bz]=path[(j+1)%path.length];
  if(j===2)continue;
  const dd=Math.hypot(bx-ax,bz-az),N=3*Math.max(1,Math.round(dd/period));
  const p=t=>[ax+(bx-ax)*t,az+(bz-az)*t];
  const u0=add([ax,y,az],[0,0,0]),u1=[bx,y,bz];
  m.tube(u0,u1,.05,M.tyre,5);
  for(let i=0;i<N;i++){
   const at=(i-.75*phase+N)%N;
   let [x,v]=p(at/N);
   let [X,V]=p(Math.min(1,(at+.66)/N));
   m.poly([[x,side,v],[X,side,V],[X,y-k*width/2,V],[x,y-k*width/2,v]],i%3?M.tread:M.patina);
  }
 }
 const span=end-.79;
 const gaps=id===10?[-1,-.535,-.073,.433,1]:Array.from({length:n},(_,j)=>2*j/(n-1)-1);
 for(let j=0;j<n;j++)roadWheel(m,span*gaps[j],y,z,r,width,k,tint(c,1.15),phase,card);
 for(let d of sides)roadWheel(m,d*(end-.264),y,.68,.269,width,k,tint(c,.77),phase,card,true);
}
function machineGun(m,x,y,z,c,fwd=0){
 m.disk(x,y,z+.082,.117,.16,M.black,8);
 m.box(x,y,z+.213,.47,.135,.165,M.iron);
 m.box(x-.09,y-.14,z+.20,.31,.205,.22,c);
 m.tube([x+.16,y,z+.263],[x+1.14,y,z+.335],.043,M.black,6);
 m.tube([x+.94,y,z+.321],[x+1.15,y,z+.335],.061,M.iron,7);
 m.box(x-.2,y,z+.341,.08,.1,.14,M.edge);
}
function crate(m,x,y,z,l,w,h,c){
 m.box(x,y,z+h*.5,l,w,h,c,.05);
 m.box(x,y,z+h*.935,l+.018,w+.018,h*.107,tint(c,1.16));
 for(let k of sides)m.box(x+k*l*.31,y,z+h*.5,.063,w+.022,h+.045,M.tread)
}
function teamBand(m,x,y,z,length,width){
 m.box(x,y,z,length,width,.032,M.unit);
 m.box(x+length*.31,y,z+.019,.045,width,.022,M.stripe)
}

function tankBody(m,s){
 const {id,l,w,h,color:c}=s,F=l/2;
 const modern=id===11,old=id===10;
 m.hull([[.37,-.11,l-.95,w-1.08,.29],[1.03,.03,l-.06,w-1,.17],[h,-.54,l-1.24,w-1.02,.12]],c);
 // Distinct Soviet rear engine decks and asymmetric grilles.
 m.hull([[1.10,-F+.95,1.86,w-.54,.12],[h+.035,-F+.95,1.79,w-.62,.17]],tint(c,.9));
 for(const k of sides){
  let y=k*(w/2-.31);
  m.box(0,y,1.078,l-.07,.65,.114,tint(c,.78),.12);
  m.profile([[F-.54,1.06],[F-.05,1.026],[F-.105,.74],[F-.237,.74]],y,.605,M.rubber);
  const boxes=old?4:5;
  for(let j=0;j<boxes;j++){
   const x=-F+.71+j*1.11;
   m.box(x,y,1.265,1.09,.59,.32,tint(c,j%2?.96:.9),.056);
   m.box(x,y,1.446,.94,.52,.054,j%2?tint(c,1.08):c,.048);
   m.box(x+.32,y,1.48,.062,.45,.04,M.iron)
  }
  for(let j=0;j<7;j++){
   const x=(j-3)*.88-.04;
   const level=!old&&j>2?1.16:1.085;
   m.box(x,k*(w/2-.01),level-.194,.863,.095,.489,tint(c,(modern?.82:.7)+.045*(j%2)));
   m.box(x,k*(w/2+.02),level+.025,.865,.083,.069,tint(c,1.1));
   m.box(x+.32,k*(w/2+.047),level-.145,.054,.028,.15,M.rim);
   if(modern&&j>2)m.profile([[x-.37,1.31],[x+.37,1.31],[x+.36,.9],[x-.39,.82]],k*(w/2+.08),.14,tint(c,.87));
  }
  if(!old)for(let j=0;j<5;j++){
   const x=F-1.38+.241*j,z=h-.076-j*.09;
   m.hull([[z,x,k===1?.36:.34,1.14,.027,k*.67],[z+.114,x-.046,.257,1.113,.026,k*.67]],j%2?c:tint(c,1.13))
  }
  const lampX=F-.32;
  lamp(m,lampX,k*1.39,1.197);
  m.box(-F-.006,y,1.325,.089,.22,.088,M.stop);
  m.tube([-F-.02,k*.73,.95],[-F-.02,k*1.26,.95],.075,M.black,6);
  teamBand(m,-.91,y,1.514,.244,.54);
 }
 m.box(2.4,0,h-.10,.81,.48,.09,tint(c,.72),.06);
 hatch(m,1.96,0,h,.303,c,true);
 m.tube([F-.105,-.68,.92],[F-.105,.68,.92],.045,M.iron);
 if(modern){
  vent(m,-2.60,0,h+.046,1.01,2.44,9,tint(c,.75),true);
  m.box(-F,0,1.24,.19,2.03,.26,M.black);
  for(let i=0;i<8;i++)m.box(-F-.116,.221*(i-3.5),1.23,.063,.041,.24,M.tread)
 }else{
  vent(m,-F+.53,.38,h+.052,.65,1.43,6,tint(c,.63),false);
  vent(m,-F+1.1,-.64,h+.055,.62,1.01,6,c,true);
  for(let k of sides)m.tube([-F-.13,k*.26,1.36],[-F-.13,k*1.39,1.36],.212,tint(c,.88),10);
  if(old)m.tube([-F-.14,-1.52,.72],[-F-.13,1.54,.72],.115,M.wood,8)
 }
}
function tankHead(m,s){
 const {id,bore,roof, color:c}=s,modern=id===11,old=id===10,top=roof-s.h;
 m.lathe([[0,0,0,1.39,1.39],[.242,-.02,0,1.605,1.50],[top-.245,-.145,0,1.467,1.316],[top,-.155,0,1.04,1.005]],c,16);
 for(let k of sides){
  for(let j=0;j<3;j++)crate(m,-1.1+.41*j,k*1.34,.235,.38,.234,.302,tint(c,j%2?.86:1.02));
  hatch(m,-.216,k*.596,top,.392,tint(c,1.03),true);
  if(!old){
   const n=modern?5:7;
   for(let i=0;i<n;i++){
    let t=k*(.262+1.23*i/n),p=new Mesh();
    if(modern){
     p.profile([[-.27,.06],[.29,.23],[-.02,.59],[-.29,.63]],0,.375,i%2?c:tint(c,1.09));
     p.box(.15,0,.32,.172,.34,.069,tint(c,1.24));
    }else{
     p.profile([[-.18,.05],[.13,.098],[.198,.32],[-.18,.35]],0,.257,i%2?c:tint(c,.9));
     p.profile([[-.335,.362],[.16,.346],[-.045,.61],[-.395,.58]],0,.255,i%2?tint(c,1.16):c)
    }
    m.merge(p,[1.525*cos(t),1.452*sin(t),.073],t)
   }
  }else{
   for(let j=0;j<4;j++){
    const a=k*(.33+j*.30);
    m.box(1.448*cos(a),1.388*sin(a),.36,.39,.503,.415,tint(c,1.075),0,a)
   }
  }
 }
 m.box(-1.46,0,.445,.46,1.84,.405,tint(c,.85),.075);
 if(modern){
  crate(m,-1.63,0,.285,.5,1.057,.511,c);
  m.box(1.05,-.48,.708,.431,.523,.33,c);
  m.box(1.259,-.48,.742,.067,.453,.24,M.glass);
 }else{
  m.tube([.89,.471,.719],[1.242,.471,.719],.223,M.gun,10);
  m.tube([1.245,.471,.719],[1.279,.471,.719],.17,M.glass,10);
  m.box(1.282,.465,.79,.06,.134,.069,M.glint)
 }
 for(let i=0;i<(old?4:6);i++){
  let k=i%2?-1:1,x=-(i>>1)*.135;
  m.tube([x,1.39*k,.53],[x+.06,1.583*k,.82],.081,M.iron,7)
 }
 aerial(m,-1.19,-.727,.671,c,1.39);
 if(!old)machineGun(m,-.275,.62,top+.14,c);
 else m.box(-.11,-.14,top+.128,.433,.378,.26,M.iron,.07);
 teamBand(m,.364,-.035,top+.019,.245,1.485);
 m.box(-1.706,0,.435,.037,.395,.29,M.unit);
}
function mainBarrel(m,s,phase){
 const {tip,bore,h,rise,kick,id,color:c,tank,art}=s;
 const big=tank||art||id===9, r=id===15?.162:art?.143:tank?.117:big?.105:(id===12||id===13)?.091:.055;
 const back=kick*phase/2;
 const y=id===9?-.078:0;
 const point=(x,Y=y,Z=0)=>[x,Y,bore-h+rise*x/tip+Z];
 const rod=(from,to,R,mat,endR=R)=>m.tube(point(from-back),point(to-back),R,mat,9,endR);
 rod(.13,tip,r, M.gun,r*.83);
 rod(.29,tip-.13,r*.88,tint(c,1.12),r*.605);
 rod(.29,tip*.41,r*1.85,tint(c,.81),r*1.24);
 if(tank||art||id===9){
  rod(tip*.427,tip*.98,r*.978,c,r*.772);
  const mid=id===10?.72:.578;
  rod(tip*mid-.24,tip*mid+.235,r*1.54,tint(c,.89),r*1.3);
  for(let x of [.325,.372,.53,.934])rod(x*tip,x*tip+.067,r*1.142,M.rim);
  rod(tip*.343,tip*.343+.187,r*1.70,M.unit)
 }
 rod(tip-.23,tip,r*1.19,M.iron);
 if(id===14||id===4||id===13){
  const end=tip-.645;rod(end,tip,r*1.63,M.gun);
  for(let x of [end+.12,end+.38])rod(x,x+.114,r*1.79,M.ink)
 }
 rod(tip,tip+.017,r*.81,M.hole);
 const from=id===15?.24:(tank?1.12:art?1.02:.58);
 m.tube(point(from-.35),point(from+(id===15?2.7:.473)),r*2.13,c,10,r*1.64);
 if(id===9)m.tube(point(.56,.175,.107),point(3.18,.175,.175),.068,M.iron,8,.047)
}
module.exports={find,specs,repeatLength,mainBarrel,tankBody,tankHead,tracks};

function amphibious(m,s){
 const {l,w,h,color:c,id,x}=s,F=l/2;
 const scout=id===12,boat=id===13,transport=id===16,newer=id===9;
 const nose=boat?1.69:newer?.98:transport?1.012:1.4;
 const ledge=h-(boat?.416:.556);
 m.hull([[.35,-.085,l-.86,w-.98,.319],[ledge-.065,-.06,l-.22,w-.66,.2],[ledge+.107,.012,l-.031,w-.17,.182],[h,-nose/2,l-nose-.102,w-.246,.236]],c);
 for(const k of sides){
  const y=k*(w*.5-.226);
  m.box(-.082,y,.999,l-.254,.523,.127,tint(c,.854),.143);
  m.box(-.081,y,1.129,l-.377,.451,.219,c,.104);
  if(!transport&&!boat){
   for(let j=0;j<6;j++){
    const d=l*.948/6,side=k*(w*.5-.025),u=-.068+(j-2.5)*d;
    m.box(u,side,1.077,d-.046,.109,.358,j%2?tint(c,.915):c,.019);
    m.box(u,side+k*.06,1.025,.396,.035,.064,tint(c,.715))
   }
  }
  if(!boat)for(let j=0;j<3;j++){
   const px=-F+.535+j*.454;
   m.box(px,k*(w*.5-.102),h-.126,.271,.054,.157,M.edge);
   m.box(px,k*(w*.5-.063),h-.137,.19,.056,.111,M.iron)
  }
  m.box(-F+.017,k*.406,h-.387,.088,.729,.72,tint(c,.895),.026);
  m.box(-F-.04,k*.417,h-.37,.081,.40,.058,M.metal);
  m.box(-F+.021,k*(w/2-.312),1.25,.123,.164,.074,M.stop);
  lamp(m,F-.219,k*(w/2-.341),ledge+.217);
  m.tube([F-.236,k*(w/2-.338)-.128,ledge+.349],[F-.236,k*(w/2-.338)+.128,ledge+.349],.029,M.edge,5);
  // Wave deflector and white periscopes over the sharply sloped glacis.
  if(!boat)m.tube([F-.33,k*.94,ledge+.24],[F-.802,k*.87,ledge+.39],.038,tint(c,1.32));
  const big=boat?.78:.422;
  teamBand(m,boat?.334:-1.04,k*(w*.5-.384),h+.02,.22,big);
 }
 if(boat){
  vent(m,-2,0,h,.981,2.031,7,tint(c,.74));
  for(let k of sides){
   m.box(-1.05,k*.924,h+.05,.693,.471,.081,tint(c,1.12),.046);
   m.tube([-2.47,k*1.246,h+.067],[.142,k*1.246,h+.067],.075,tint(c,.716));
   m.tube([-F+.05,k*.76,.86],[-F-.107,k*.76,.86],.347,M.iron,12);
   m.tube([-F-.107,k*.76,.86],[-F-.161,k*.76,.86],.25,M.hole,10);
   m.box(F-.465,k*.83,h-.19,.216,.36,.089,c)
  }
  hatch(m,2.414,0,h-.07,.278,c,true)
 }else{
  for(let k of sides){
   hatch(m,-F+.542,k*.448,h,.342,c);
   if(newer)hatch(m,F-1.222,k*.693,h,.295,c,true)
  }
  if(transport){
   for(let k of sides){
    m.profile([[F-.69,h-.153],[F-.61,h-.269],[F-1.054,h-.032],[F-1.126,h+.03]],k*.514,.75,M.glass);
    m.box(1.991,k*.51,h+.05,.19,.78,.076,tint(c,.8),.046)
   }
   m.disk(1.441,-.63,h+.172,.433,.317,c,10,.29);
   m.tube([1.55,-.63,h+.185],[2.42,-.63,h+.226],.047,M.iron);
   vent(m,.21,.246,h+.012,1.163,1.15,8,tint(c,.86));
   crate(m,-1.44,-.06,h,.957,1.354,.318,cloth(0x787457));
   aerial(m,.125,-.954,h,c,1.24)
  }else if(newer){
   vent(m,-2.185,0,h,.742,1.68,7,tint(c,.816));
   hatch(m,1.81,0,h,.385,c,true);
   for(let k of sides)m.tube([2.355,k*.985,h+.021],[3.08,k*.985,h+.065],.052,M.iron)
  }else{
   vent(m,F-2.272,.54,h,1.104,1.145,8,tint(c,.89));
   hatch(m,F-1.947,-.659,h,.35,c,true);
   hatch(m,F-2.793,-.733,h,.276,c,true);
   for(let k of sides)crate(m,-F+1.125,k*.715,h,.51,.679,.114,tint(c,1.086));
   if(scout){
    aerial(m,-2.028,.89,h,c,1.164);
    aerial(m,1.079,-1.10,h,c,1.361)
   }
  }
 }
 m.box(F-.182,0,ledge+.116,.15,w*.762,.173,tint(c,.85));
 m.box(F-.169,0,ledge+.19,.113,w*.764,.027,tint(c,1.192))
}
function smallTurret(m,s){
 const {id,roof,h,color:c}=s,top=roof-h;
 if(id===3||id===8){
  m.lathe([[0,0,0,.629,.655],[top*.18,0,0,.696,.693],[top,.01,0,.406,.416]],c,12);
  hatch(m,0,0,top,.293,c,true);
  m.box(.422,0,.284,.436,.339,.344,M.iron,.05);
  m.tube([.49,.158,.282],[1.144,.158,.322],.044,M.black,7);
  m.box(-.26,0,top+.128,.162,.37,.059,M.unit);
  return
 }
 const d=id===13?1.238:id===9?1.137:id===1?1.062:1.085;
 m.lathe([[0,0,0,d*.92,d*.877],[top*.192,0,0,d,d*.967],[top,-.054,0,d*.755,d*.718]],c,14);
 m.box(.891,0,top*.511,.52,.441,.364,tint(c,.825),.098);
 for(let k of sides){
  hatch(m,-.146,k*.424,top,.291,tint(c,1.065),true);
  if(id===9||id===1)for(let j=0;j<3;j++){
   const a=1.012+j*.184;
   m.tube([.924*cos(a),k*.884*sin(a),.162],[1.148*cos(a),k*1.127*sin(a),.454],.075,M.gun)
  }
 }
 m.tube([.91,-.199,top*.55],[1.749,-.199,top*.55],.046,M.ink);
 teamBand(m,.256,0,top+.096,.228,.935);
 aerial(m,-.58,.36,top,c,id===12?1.363:.923);
 m.box(-d,.112,.267,.183,.89,.34,tint(c,.84),.047);
 if(id===1){
  m.box(.01,.08,top+.206,.19,.223,.427,M.iron);
  m.tube([-.354,.08,top+.363],[.8,.08,top+.363],.134,tint(c,.85),10);
  m.tube([.715,.08,top+.363],[.817,.08,top+.363],.143,M.iron,10);
  m.tube([.813,.08,top+.363],[.85,.08,top+.363],.107,M.hole,10)
 }else if(id===12){
  m.disk(-.377,0,top+.402,.099,.74,M.iron);
  m.box(-.387,0,top+.795,.263,1.334,.44,tint(c,.804),.10);
  m.box(-.25,0,top+.777,.05,1.198,.362,M.iron);
  for(let j=0;j<6;j++)m.box(-.218,.199*(j-2.5),top+.777,.047,.037,.337,M.metal)
 }else if(id===9){
  m.box(.294,-.434,top+.175,.239,.305,.354,c,.031);
  m.box(.416,-.434,top+.19,.048,.231,.132,M.glass);
  m.tube([-.778,-.663,.316],[-.778,.664,.316],.173,tint(c,.75))
 }else{
  m.box(.026,.938,.386,.371,.208,.379,M.iron,.06);
  m.box(-.176,-.841,.49,.73,.270,.228,tint(c,.803),.069)
 }
}
function scoutBody(m,s){
 const {l,w,n,h,id,color:c}=s,small=id===3,F=l/2;
 m.hull([[.38,-.083,l-1.36,w-1.14,.52],[1.074,0,l,w-.18,.344],[1.218,.018,l-.068,w,.19],[1.39,-.127,l-.35,w-.345,.228]],tint(c,.93));
 const cab=small?.123:.591,a=small?3.42:4.56;
 m.hull([[1.25,cab,a,w-.23,.27],[h,cab-.136,a-.71,w-.68,.27]],c);
 const x=cab+a/2;
 for(let k of sides){
  let y=k*(w/2-.14);
  m.profile([[x-.558,h-.076],[x-.521,h+.018],[x-.082,1.433],[x-.106,1.384]],k*.448,.778,M.glass);
  m.box(x-.483,k*.448,h-.031,.118,.812,.057,M.rim);
  m.box(x-.38,k*.44,h-.046,.15,.847,.036,tint(c,.926));
  m.tube([x-.536,k*.881,h-.054],[x-.123,k*.877,1.385],.035,M.iron);
  m.box(.042,y,1.163,l-.35,.264,.14,tint(c,.84),.081);
  if(!small){
   m.box(-.225,y,.964,1.057,.152,.994,tint(c,.824),.058);
   m.box(-.225,y+k*.087,1.19,.907,.076,.079,M.iron);
   for(let j=0;j<3;j++){
    m.box(.136-.61*j,k*(w/2-.26),1.51,.394,.114,.243,tint(c,.77),.052);
    m.disk(.131-.61*j,k*(w/2-.25),1.612,.067,.055,M.gun);
   }
   m.tube([-.746,y,1.636],[1.25,y,1.636],.033,M.rim);
  }else{
   m.box(-.34,y,1.332,.68,.238,.309,tint(c,.835),.029);
   m.box(-.29,y+k*.134,1.31,.513,.031,.117,M.unit)
  }
  hatch(m,x-1.046,k*.402,h,.258,c,true);
  if(!small)hatch(m,-.867,k*.669,h,.291,c);
  m.box(F-.299,k*.789,1.211,.309,.25,.236,tint(c,.801),.028);
  lamp(m,F-.134,k*.789,1.252);
  m.box(-F+.066,k*.767,1.241,.059,.227,.093,M.stop);
  m.box(-1.57,y,1.46,.943,.271,.319,tint(c,.8),.07);
  teamBand(m,small?-.91:-.36,k*(w*.5-.594),h+.042,.294,.394);
 }
 vent(m,-F+.764,0,1.402,1.021,w*.574,7,tint(c,.811),true);
 if(!small)for(let k of sides)m.tube([-F+.16,k*1.174,1.48],[-F+1.476,k*1.174,1.492],.104,M.iron,9);
 aerial(m,small?-.991:-1.442,.4,h,c,1.359);
 m.box(F-.185,0,1.102,.123,w*.69,.237,tint(c,.71));
 m.box(F-.145,0,1.239,.091,w*.74,.046,tint(c,1.284))
}
function axles(m,s,phase,card){
 const {l,w,n,h,id,color:c}=s,small=id===3;
 const r=wheelRadius(s);
 const centers=small?[-1.526,1.526]:id===8?[-2.381,-1.06,1.038,2.37]:
               id===5?[-2.525,-1.167,2.352]:[-2.311,-.964,2.356];
 for(let k of sides){
  for(let x of centers)tyre(m,x,k*(w*.5-.216),r,r,.389,k,c,phase,true,card);
  if(small)for(let x of [-.336,.336])tyre(m,x,k*.88,.55,.262,.189,k,c,0,false,card)
 }
}

function hull(s,phase=0,card=false){
 const m=new Mesh(),shell=new Mesh();
 if(s.n<0)axles(m,s,phase,card);else for(let k of sides)tracks(m,s,k,phase,card);
 if(s.tank)tankBody(shell,s);
 else if(s.truck)lorry(shell,s);
 else if(s.art)gunBody(shell,s);
 else if(s.n<0)scoutBody(shell,s);
 else amphibious(shell,s);
 // Body movement is a small suspension compression; tyres stay planted.
 const d=[0,-.010,-.018,-.008][phase],tilt=[0,-.002,.0005,.002][phase];
 if(s.turretIndex!==-1)shell.disk(s.x,0,s.h+.021,s.tank?1.36:s.art?1.074:.704,.054,M.edge,14);
 m.merge(shell,[0,0,d],0,tilt,0);
 return m
}
function head(s,phase=0){
 const m=new Mesh();
 if(s.turretIndex===-1)return m;
 // Artillery rows 3-6 depress the tube around the trunnion, without
 // shrinking it. The open 2S7 mount has to clear the raised front cab.
 if(s.art&&phase>=3){
  const rise=s.rise-(phase-2)*(s.id===15?.30:.225);
  const tip=Math.sqrt(s.tip*s.tip+s.rise*s.rise-rise*rise);
  s={...s,rise,tip};phase=0;
 }
 if(s.tank)tankHead(m,s);
 else if(s.art)gunShield(m,s);
 else smallTurret(m,s);
 mainBarrel(m,s,phase);
 return m
}
function complete(s,phase=0,card=false){
 const body=hull(s,phase,card);
 if(s.turretIndex!==-1)body.merge(head(s,0),[s.x,0,s.h]);
 return body
}
Object.assign(module.exports,{hull,head,complete});

function lorry(m,s){
 const {id,l,w,h,color:c}=s,ural=id===5,F=l/2;
 const cab=ural?1.405:1.321, hood=ural?2.703:2.64;
 // Ladder frame, paired axles, fuel tank and spare tyre.
 m.box(-.01,0,.801,l-.13,1.809,.324,M.edge,.103);
 for(let x of [2.361,-1.097,-2.376])m.tube([x,-1.096,.573],[x,1.096,.573],.14,M.iron,8);
 for(let k of sides){
  m.box(.036,k*.956,.836,.883,.438,.571,tint(c,.761),.115);
  m.box(.919,k*1.071,.728,.561,.337,.105,M.tread);
  for(let j of [-.25,.316])m.box(j,k*1.144,.849,.081,.084,.53,M.iron);
 }
 m.tube([.288,.073,1.743],[.642,.073,1.743],.564,M.tyre,14);
 m.box(cab,0,1.393,1.35,2.343,.794,c,.103);
 m.hull([[1.735,cab,1.316,2.339,.153],[h-.119,cab-.114,1.019,2.154,.154]],M.glass);
 m.hull([[h-.135,cab-.079,1.371,2.384,.169],[h-.017,cab-.114,1.23,2.207,.223],[h+.056,cab-.135,1.046,1.952,.212]],c);
 m.box(cab-.616,0,2.062,.162,2.279,.796,c,.035);
 for(let k of sides){
  const y=1.098*k;
  m.tube([cab+.593,y,1.67],[cab+.387,y*.94,h-.078],.072,c,5);
  m.tube([cab-.48,y,1.726],[cab-.535,y,h-.055],.086,c,5);
  m.box(cab,y,1.776,1.097,.121,.064,tint(c,1.177));
  m.box(cab-.238,y*1.079,1.498,.186,.077,.067,M.metal);
  m.box(cab-.035,k*1.193,1.33,.516,.046,.158,M.unit);
  m.tube([cab+.191,y*1.037,1.851],[cab+.479,y*1.268,2.134],.035,M.iron);
  m.box(cab+.469,y*1.267,2.172,.116,.131,.275,M.metal,.027,.2*k);
  m.tube([cab+.616,k*.16,1.86],[cab+.491,k*.694,h-.301],.024,M.black);
  m.tube([cab+.448,k*.456,h-.169],[cab+.444,k*.929,h-.169],.041,M.glint);
 }
 m.tube([cab+.651,0,1.71],[cab+.377,0,h-.078],.053,c,6);
 const top=ural?1.931:1.833;
 m.hull([[.995,hood,1.617,1.674,.115],[top-.229,hood,1.607,1.601,.128],[top,hood-.039,1.512,1.363,ural?.106:.253]],tint(c,1.043));
 m.box(hood,.017,top+.021,1.422,.051,.052,tint(c,1.214));
 for(let k of sides){
  let y=k*.955;
  m.box(2.638,y,1.255,1.562,.526,.175,c,.106);
  m.box(3.31,y,1.115,.185,.516,.387,tint(c,.92),.057);
  lamp(m,3.434,y,1.227,.151);
  m.box(3.429,y,1.463,.136,.166,.106,M.amber);
  for(let j=0;j<5;j++)m.box(2.169+.121*j,k*.802,1.569,.052,.026,.271,M.iron);
 }
 const grill=hood+.814;
 m.box(grill,0,1.389,.065,1.182,.835,M.hole,.023);
 if(ural)for(let i=-5;i<=5;i++)m.box(grill+.044,i*.102,1.382,.076,.062,.754,tint(c,1.24));
 else for(let i=-3;i<=3;i++)m.box(grill+.041,0,1.378+i*.101,.057,1.152,.046,tint(c,1.28));
 m.box(F-.068,0,.859,.167,2.497,.243,M.iron,.052);
 m.box(F+.02,0,.939,.062,2.395,.043,M.rim);
 const length=F+.118,bed=-.5*F+.103;
 m.box(bed,0,1.256,length,w,.165,M.gun);
 m.box(bed,0,1.559,length,w-.026,.512,tint(c,.785));
 // Arched tarpaulin on the Ural, ribbed, solid-sided equipment van on the ZiL.
 if(ural){
  const clothColor=cloth(0x958461);
  m.hull([[1.736,bed,length,2.448,.071],[2.524,bed,length-.039,2.409,.045],
    [2.928,bed,length-.075,1.81,.066],[3.016,bed,length-.114,1.04,.06]],clothColor);
  for(let j=0;j<5;j++){
   const x=bed+(j-2)*length*.219;
   m.box(x,0,3.021,.082,1.112,.048,tint(clothColor,.79));
   for(const k of sides){
    m.tube([x,.534*k,3.026],[x,.921*k,2.928],.041,tint(clothColor,.71),6);
    m.tube([x,.92*k,2.939],[x,1.216*k,2.533],.042,tint(clothColor,.84));
    m.tube([x,1.219*k,2.539],[x,1.258*k,1.551],.044,tint(clothColor,.786));
    m.box(x,k*1.251,1.552,.072,.038,.542,M.iron)
   }
  }
  m.box(-F-.013,0,2.023,.032,1.625,.462,tint(clothColor,.749));
  m.box(-F-.012,0,2.593,.03,.666,.238,M.black);
  m.box(-F-.046,0,2.721,.051,.854,.091,tint(clothColor,1.22))
 }else{
  m.hull([[1.286,bed,length,2.472,.03],[2.666,bed,length,2.472,.04],[2.972,bed,length,1.934,.049]],tint(c,1.115));
  for(let k of sides){
   for(let i=0;i<3;i++){
    m.box(bed+1.113*(i-1),1.245*k,2.308,.681,.045,.382,M.iron);
    m.box(bed+1.113*(i-1),1.277*k,2.308,.566,.035,.294,M.glass);
    m.box(bed+1.113*(i-1),1.277*k,2.529,.677,.075,.057,M.rim)
   }
   m.box(-F-.017,.49*k,2.053,.067,.956,1.39,c);
   for(let i=0;i<5;i++)m.box(bed+.812*(i-2),1.189*k,2.083,.074,.14,1.391,tint(c,.79))
  }
  hatch(m,bed-.892,0,2.992,.443,c);
  crate(m,bed+.676,0,2.97,.83,1.22,.168,c)
 }
 teamBand(m,bed+.278,0,ural?3.041:3.012,.247,1.029);
 for(let k of sides){
  m.box(-F+.016,k*.906,1.062,.085,.3,.132,M.stop);
  m.box(-F+.344,k*1.053,.736,.071,.391,.667,M.rubber)
 }
}
function gunBody(m,s){
 const {id,l,w,h,color:c,x}=s,F=l/2,long=id===15;
 m.hull([[.35,-.1,l-1.079,w-1.039,.296],[h-.613,0,l-.083,w-.302,.254],[h,-.246,l-.692,w-.174,.207]],c);
 for(let k of sides){
  const y=(w/2-.202)*k;
  m.box(-.102,y,1.102,l-.341,.498,.191,tint(c,.84),.133);
  m.box(-.132,y,1.328,l-.556,.317,.307,c,.101);
  for(let j=0;j<5;j++)m.box((j-2)*l*.179,y+k*.155,1.262,l*.167,.143,.318,tint(c,j%2?.864:1.06));
  lamp(m,F-.235,k*(w/2-.44),h-.321);
  m.box(-F+.057,y,1.15,.096,.183,.113,M.stop);
  m.box(-F+.064,k*.453,1.083,.107,.867,.955,tint(c,.871),.047);
  m.box(-F+.036,k*.458,1.364,.104,.393,.102,M.iron);
  teamBand(m,long?.612:.884,k*(w/2-.382),h+.02,.216,.443)
 }
 if(long){
  // Forward overhanging cab, raised engine compartment, open rear carriage.
  m.hull([[1.489,3.946,2.505,3.05,.192],[2.012,3.987,2.421,3.159,.156],[2.672,3.834,2.021,2.921,.176]],c);
  for(let j=-1;j<=1;j++){
   m.profile([[5.063,2.171],[5.124,2.194],[4.911,2.529],[4.82,2.532]],j*.864,.693,M.glass);
   m.box(4.13,j*.837,2.717,.517,.681,.105,tint(c,1.102),.042)
  }
  for(let k of sides){
   m.box(4.126,k*1.503,2.308,1.05,.114,.345,M.glass);
   m.box(4.143,k*1.556,2.032,.826,.054,.108,M.unit);
   m.box(.65,k*.683,2.022,3.85,1.213,.541,tint(c,.967),.071);
   vent(m,.933,k*.758,2.292,2.138,1.061,14,tint(c,.744));
   m.tube([-4.971,k*1.467,1.168],[-3.817,k*1.418,1.921],.105,M.iron);
   for(let j=0;j<5;j++)m.tube([-4.79,k*1.013,.68+.268*j],[-4.79,k*1.281,.68+.268*j],.049,M.iron,6)
  }
  m.box(-F+.026,0,1.074,.279,3.319,1.402,tint(c,.795),.065);
  for(let j=-4;j<=4;j++)m.box(-F-.123,j*.354,1.067,.139,.104,1.391,c)
 }else{
  hatch(m,F-1.251,-.762,h,.34,c,true);
  vent(m,F-1.545,.519,h,1.338,1.111,10,tint(c,.771));
  m.box(.063,.031,h+.038,.742,1.034,.085,tint(c,.935),.08);
  if(id===4)vent(m,.135,-.796,h,.902,.792,6,tint(c,.818),true);
  for(let k of sides)m.tube([F-.29,k*.933,h-.157],[F-.71,k*.92,h+.075],.061,tint(c,1.117))
 }
}
function gunShield(m,s){
 const {id,roof,h,color:c}=s,T=roof-h;
 if(id===15){
  const drop=1.93-s.rise;
  for(let k of sides){
   m.profile([[-1.279,.03],[1.324,.046],[.15,.994],[-.73,1.016]],k*.363,.251,tint(c,.871));
   m.tube([.15,.355*k,.216],[2.644,.323*k,1.186-drop*.25],.106,M.iron);
   m.tube([-.43,.355*k,.883],[1.356,.397*k,1.294-drop*.13],.155,tint(c,1.033));
   m.box(-.423,.52*k,.702,.728,.228,.81,c,.14);
   m.box(-.476,.52*k,1.144,.758,.205,.106,M.unit)
  }
  m.box(-1.07,0,.586,1.158,.752,.722,M.gun,.08);
  m.tube([-.741,0,.862],[2.818,0,1.531-drop*.27],.24,tint(c,1.133));
  m.tube([-1.524,0,.477],[-.57,0,.687],.234,M.iron);
  return
 }
 const big=id===4,L=big?3.48:2.984,W=big?2.85:2.667;
 m.hull([[0,-.204,L-.213,W-.347,.302],[.255,-.263,L,W,.321],[T,-.342,L-.769,W-.601,.446]],c);
 for(const k of sides){
  crate(m,-1.147,k*(W/2-.103),.321,.798,.248,.342,tint(c,.902));
  m.box(-.132,k*(W/2-.139),.38,.503,.13,.336,M.unit);
  m.box(-.215,k*(W/2-.067),.391,.04,.052,.238,M.stripe);
  hatch(m,-.489,k*.583,T,.382,c,true);
  m.box(.773,k*.461,T*.541,.372,.569,T*.819,tint(c,.882),.09)
 }
 m.box(.766,0,T*.55,.918,.688,T*.931,M.gun,.1);
 m.box(-.219,0,T+.035,.248,1.442,.077,M.unit);
 m.box(-L/2-.224,0,.514,.29,1.526,.556,tint(c,.804),.116);
 aerial(m,-.988,-.376,T,c,1.278);
 if(big)machineGun(m,-.509,.466,T+.241,c)
}
