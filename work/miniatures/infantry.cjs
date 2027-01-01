'use strict';
const {PI,TAU,sin,cos,add,sub,mul,norm,cross,mix,tint,cloth,M,Mesh}=require('./mesh.cjs');
// 0 AK-74, 1 RPK-74, 2 RPG-7, 3 9K111, 4 AKS-74.
// 0–3 ready/aim/kick/kneel. 4–15 low carry and 16–27 shouldered
// movement use the same footfall clock. 28–31 kneeling kick, shoulder
// transition, relaxed low guard and kneeling recovery.
const STRIDE=1.42;
const PHASES=40;
const signs=[-1,1];
function joint(start,end,l,r,bend){
 const n=norm(sub(end,start)),d=Math.min(l+r-.0001,Math.hypot(...sub(end,start)));
 const t=(l*l-r*r+d*d)/(2*d);
 const perp=norm(cross(n,cross(bend,n)));
 return add(start,add(mul(n,t),mul(perp,Math.sqrt(Math.max(0,l*l-t*t)))))
}
function bootPath(f){
 // Each shoe stays on the ground for 57% of a distance-driven step
 // cycle. Both soles carry weight through the transfer, with no flight.
 const plant=.57,far=plant*STRIDE*.5;
 if(f<plant)return [far-f*STRIDE,.102,0];
 const t=(f-plant)/(1-plant);
 const x=-far*cos(t*PI)-.034*sin(t*TAU);
 const z=.102+sin(PI*t)*(.102+.023*sin(t*TAU));
 return [x,z,sin(PI*t)*(-.09-.285*cos(t*PI))]
}
// Descent from a low step, trailing knee, planted hand, then elbows.
// Coordinates are metres in model space (X forward, Y across, Z up).
// Each row contains pelvis X/Z, trunk pitch and the two foot contacts.
const LOWER=[
 [-.066,.676,-.358,[.216,.153,.102,0],[-.186,.152,.108,-.03]],
 [-.114,.497,-.655,[.208,.187,.102,0],[-.367,.195,.207,-.68]],
 [-.105,.456,-.978,[-.098,.249,.222,-.75],[-.776,.211,.186,-.46]],
 [-.117,.347,-1.183,[-.729,.353,.215,-.55],[-.94,.267,.202,-.53]],
 [-.163,.264,-1.277,[-.975,.338,.188,-.48],[-.994,.315,.194,-.50]],
 [-.189,.228,-1.337,[-1.014,.346,.178,-.395],[-1.024,.304,.172,-.37]],
 [-.191,.231,-1.296,[-1.017,.346,.178,-.395],[-1.026,.304,.172,-.37]],
 [-.202,.232,-1.286,[-1.019,.346,.178,-.395],[-1.028,.304,.172,-.37]]
];
function rifle(kind,braced){
 const m=new Mesh(),rpk=kind===1,fold=kind===4;
 const length=rpk?1.098:(fold?.86:.94);
 if(fold){
  m.tube([0,0,-.08],[.297,0,-.103],.021,M.iron,6);
  m.tube([0,0,0],[.296,0,-.06],.023,M.gun);
  m.box(.02,0,-.041,.031,.059,.123,M.tyre)
 }else{
  m.profile([[.003,.02],[.306,-.008],[.332,-.068],[.161,-.077],[.006,-.142]],0,.065,M.wood);
  m.box(0,0,-.053,.026,.066,.163,M.black)
 }
 m.box(.399,0,-.025,.338,.075,.114,M.gun);
 m.box(.4,.031,-.057,.327,.026,.038,M.black);
 m.box(.398,0,.03,.291,.067,.027,M.metal);
 m.box(.46,0,.052,.105,.066,.038,M.ink);
 m.tube([.36,0,-.068],[.32,0,-.19],.043,M.wood,7,.035);
 const mag=rpk?.314:.218;
 m.profile([[.453,-.062],[.552,-.062],[.575,-mag*.72],[.627,-mag],[.557,-mag-.035],[.487,-mag*.73]],0,.07,rpk?M.gun:0x713717);
 m.tube([.527,0,-.02],[length,0,-.02],.034,M.black,8,.023);
 m.tube([.537,0,-.019],[.714,0,-.019],.057,M.woodLight,7,.053);
 m.tube([.535,0,.032],[.775,0,.02],.02,M.iron,7);
 m.box(length-.094,0,.029,.023,.042,.102,M.black);
 m.tube([length-.073,0,-.019],[length,0,-.019],.035,M.iron,7);
 if(rpk)for(let k of signs)m.tube([.973,k*.035,-.031],[braced?1.046:.704,k*(braced?.175:.046),braced?-.41:-.077],.019,M.gun,5);
 return m
}
function launcher(deployed){
 const m=new Mesh();
 if(!deployed){
  m.tube([-.47,0,.0],[.59,0,0],.065,M.iron);
  m.tube([-.531,0,0],[-.392,0,0],.101,M.ink,9,.065);
  m.tube([-.336,0,0],[.076,0,0],.076,M.wood);
  m.box(.163,0,.095,.134,.084,.113,M.black);
  m.box(.216,.046,-.083,.103,.108,.113,M.iron);
  m.tube([.576,0,0],[.76,0,0],.05,0x93935a,9,.109);
  m.tube([.76,0,0],[.983,0,0],.108,0x798349,8,.023)
 }else{
  m.tube([-.43,0,0],[.729,0,0],.123,0x697244,10);
  for(const x of [-.425,-.23,.428,.69])m.tube([x,0,0],[x+.068,0,0],.142,0xa5a36d,9);
  m.tube([.749,0,0],[.77,0,0],.109,M.ink,9);
  m.box(.075,0,-.185,.368,.24,.166,0x4a543a,.03);
  m.box(.211,.111,-.167,.225,.149,.14,M.metal);
  m.tube([.33,.135,-.134],[.37,.135,-.134],.053,M.glass);
  m.box(-.048,0,-.21,.178,.18,.129,M.gun)
 }
 return m
}
function soldier(kind,phase){
 const out=new Mesh(),f=((phase-4)%12)/12,walking=phase>=4&&phase<28;
 const descent=LOWER[phase-32],flat=phase>=36,contact=phase>=33;
 const kneel=!descent&&!walking&&(phase===3||kind===3||phase===28||phase===31);
 const aimedWalk=walking&&phase>=16,raise=phase===29,low=phase===30||phase===31;
 const fire=aimedWalk||[1,2,3,28,38,39].includes(phase),back=phase===2||phase===28||phase===39;
 const support=kind===1,heavy=kind===2||kind===3;
 const clothColor=cloth([0x868159,0x737949,0x758053,0x898356,0x80895c][kind]);
 const coat=tint(clothColor,1.06),fold=tint(clothColor,.76),web=cloth(0x515841),pouch=cloth(0x727248);
 const hip=walking?(aimedWalk?.842:.865)-.018*cos(TAU*(2*f-.07)):(kneel?.493:low?.873:.89);
 const pelvis=descent?[descent[0],0,descent[1]]:[kneel?-.103:0,walking?-.026*sin(f*TAU):0,hip];
 // Preserve exact joint locations for the falling pose, in model metres.
 const rig=out.tags.rig=[pelvis];
 for(const k of signs){
  const origin=add(pelvis,[0,.115*k,0]);
  let foot=walking?bootPath((f+(k===1?.5:0))%1):[k>0?-.177:.216,.095,0];
  if(kneel)foot=k>0?[-.312,.208,-.64]:[.267,.102,0];
  const side=k<0?0:1;
  const shoe=descent&&descent[3+side];
  const ankle=shoe?[shoe[0],shoe[1]*k,shoe[2]]:[foot[0],.143*k,foot[1]];
  const bent=contact&&(k>0||phase>33);
  const knee=kneel&&k>0?[.124,.198,.13]:joint(origin,ankle,.437,.433,
   bent?[.55,k*(flat?1.6:.5),-.78]:[1,k*.15,0]);
  if(bent)knee[2]=Math.max(.11,knee[2]);
  rig[3+side]=origin;rig[7+side]=knee;rig[9+side]=ankle;
  out.tube(origin,knee,.126,clothColor,9,.09);
  out.ball(knee,.106,.093,.105,fold);
  out.tube(knee,ankle,.092,fold,8,.064);
  const cuff=mix(knee,ankle,.59);
  out.tube(cuff,ankle,.085,M.tyre,7,.077);
  out.tube(mix(knee,ankle,.59),mix(knee,ankle,.665),.089,M.rubber,8);
  const boot=new Mesh();
  boot.box(.063,0,-.064,.281,.136,.061,M.ink,.042);
  boot.hull([[-.047,.066,.281,.129,.04],[.03,.049,.244,.128,.047],[.059,0,.129,.138,.026]],M.tyre);
  out.merge(boot,ankle,(flat?.91:.055)*k,shoe?shoe[3]:foot[2])
 }
 const torso=new Mesh(),twist=walking?(aimedWalk?.043:.098)*cos(f*TAU):descent?-.025:-.11;
 const tilt=descent?descent[2]:walking?(aimedWalk?-.141:-.105)+.012*cos(f*2*TAU):(back?.008:kneel?-.147:low?-.135:-.084);
 torso.lathe([[-.125,0,0,.146,.19],[.03,0,0,.176,.209],[.332,0,0,.18,.23],[.516,0,0,.159,.224],[.598,0,0,.123,.13]],coat);
 torso.lathe([[.032,0,0,.181,.209],[.11,0,0,.185,.215]],M.leather);
 torso.hull([[.085,-.211,.196,.38,.05],[.355,-.23,.215,.421,.054],[.48,-.205,.174,.371,.048]],web);
 torso.tube([-.234,-.216,.45],[-.234,.216,.45],.088,pouch,8);
 for(let k of signs){
  torso.box(-.233,k*.117,.262,.229,.042,.369,fold);
  torso.tube([.082,k*.154,.566],[.148,k*.085,.138],.037,web,6);
  torso.box(.153,k*.086,.21,.116,.153,.206,pouch,.025);
  torso.box(.162,k*.086,.293,.12,.153,.049,tint(pouch,1.32));
  torso.box(-.109,k*.198,.049,.166,.116,.191,web,.028)
 }
 torso.tube([0,0,.448],[.073,0,.678],.094,M.cheek);
 out.merge(torso,pelvis,twist,tilt);
 const shoulder=add(pelvis,[-sin(tilt)*.479,0,.474*cos(tilt)]);
 const face=add(shoulder,descent?[flat?.194:.168,fire?.025:0,flat?(fire?.125:.105):.168]:[.107+(fire?.04:0),fire?.028:0,.227-(fire?.046:0)]);
 rig[1]=shoulder;rig[2]=face;out.tags.torso=torso;
 out.ball(face,.125,.112,.153,0xf9af7a);
 out.box(face[0]+.119,face[1],face[2]-.033,.065,.064,.055,0xe79a69);
 out.box(face[0]+.102,face[1],face[2]+.022,.044,.158,.034,M.leather);
 const helmet=new Mesh();
 helmet.lathe([[-.029,-.022,0,.161,.154],[.03,-.011,0,.162,.161],[.123,-.022,0,.124,.118],[.16,-.025,0,.063,.061]],tint(coat,.95),12);
 helmet.lathe([[-.012,-.023,0,.163,.157],[.017,-.023,0,.169,.16]],tint(web,.86));
 helmet.box(-.169,0,.046,.035,.16,.056,M.unit,.01);
 if(support)for(let j=0;j<5;j++)helmet.box(.113*cos(j*2),.113*sin(j*2),.081,.062,.072,.117,pouch,.021);
 out.merge(helmet,add(face,[-.015,0,.014]),0,walking?-.058:fire?-.034:.045);
 let gunPitch=descent?(flat?(fire?.023:-.047):-.205):aimedWalk?.043+.01*cos(2*TAU*f):walking?-.2+.034*cos(TAU*f):fire?.044:raise?-.078:low?-.409:-.248;
 let hands=[];
 if(heavy){
  const aiming=kind===3&&(kneel||flat);
  let where=add(shoulder,[flat?(back?-.017:.026):aiming?.264:.043,flat?.226:.185,flat?.104:aiming?-.004:.088]);
  const angle=flat?(back?.067:.026):aiming?.067:(aimedWalk?.021:walking?.131+.041*sin(f*TAU):low?-.078:.04);
  rig[15]=add(where,[-.48*cos(angle),0,-.48*sin(angle)]);
  rig[16]=add(where,[.74*cos(angle),0,.74*sin(angle)]);
  out.merge(launcher(kind===3),where,0,angle);
  if(aiming){
   let pin=add(where,[.095,0,-.281]);
   for(const [x,y] of [[.39,0],[-.21,.37],[-.24,-.30]])out.tube(pin,[pin[0]+x,pin[1]+y,.03],.031,M.iron,6,.026)
  }
  hands=[add(where,[.187,.029,-.167]),add(where,[.401,-.058,-.092])];
 }else{
  const butt=add(shoulder,[back?-.044:.018,.149,flat?(support?.11:.037):fire?.019:raise?-.028:low?-.116:-.077]);
  if(back)gunPitch+=.06;
  rig[15]=butt;
  rig[16]=add(butt,[cos(gunPitch)*.93,-.079,sin(gunPitch)*.93]);
  out.merge(rifle(kind,kneel||flat),butt,-.084,gunPitch);
  hands=[add(butt,[.329,.015,.336*sin(gunPitch)-.106]),add(butt,[.56,-.095,.57*sin(gunPitch)-.058])]
 }
 // The supporting hand meets the ground before the trunk settles.
 if(phase===34||phase===35)hands[1]=add(shoulder,[phase===34?.123:.244,-.246,.086-shoulder[2]]);
 for(let k of signs){
  const start=add(shoulder,[(k>0?-.036:.076)-k*.207*sin(twist),k*.215,0]);
  const hand=hands[k>0?0:1];
  const elbow=joint(start,hand,.308,.335,[-.15,k*(flat?.31:.56),-1]);
  if(descent)elbow[2]=Math.max(.093,elbow[2]);
  const side=k<0?0:1;
  rig[5+side]=start;rig[11+side]=elbow;rig[13+side]=hand;
  out.ball(start,.119,.098,.111,coat);
  out.tube(start,elbow,.097,coat,8,.084);
  out.tube(mix(start,elbow,.37),mix(start,elbow,.576),.107,M.unit,8,.098);
  out.ball(elbow,.083,.08,.084,fold);
  out.tube(elbow,hand,.081,clothColor,8,.06);
  out.ball(hand,.079,.071,.079,M.skin)
 }
 return out
}
module.exports={soldier,STRIDE,PHASES,bootPath}
