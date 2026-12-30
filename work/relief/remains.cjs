'use strict'
// Compact articulated pieces for grounded infantry. Axial parts have unit
// length along local Z. The viewer stretches only that axis between joints.
const {Mesh,M,tint}=require('../miniatures/mesh.cjs')
const dyed=c=>(c&0xffffff)+43*0x1000000
const trousers=c=>(c&0xffffff)+44*0x1000000
const patch=42*0x1000000+0x4b9498
const olive=dyed(0x868158),pants=trousers(0x6a704b),skin=0xc89061
function torso(m,civil){
 if(civil){
  m.lathe([[-.12,0,0,.14,.186],[.05,0,0,.159,.194],[.41,0,0,.15,.229],[.528,0,0,.117,.178],[.55,0,0,.097,.116]],olive,8)
  m.tube([.159,0,.015],[.125,0,.537],.016,0x3d3832,4)
  m.box(.145,.084,.352,.039,.112,.122,dyed(0xa39f7f))
  m.tube([0,0,.422],[.048,0,.658],.096,skin,6)
  m.lathe([[-.08,0,0,.135,.177],[.05,0,0,.167,.191]],pants,7)
  return
 }
 // Same webbing and pack dimensions as the living rifleman.
 m.lathe([[-.124,0,0,.149,.19],[.025,0,0,.17,.209],[.342,0,0,.185,.23],[.514,0,0,.159,.224],[.586,0,0,.123,.134]],olive,8)
 m.box(-.176,0,.282,.205,.397,.354,0x535741,.044)
 m.tube([-.212,-.202,.431],[-.212,.202,.431],.077,0x77724a,6)
 m.lathe([[.031,0,0,.18,.219],[.112,0,0,.187,.222]],M.leather,7)
 for(const k of [-1,1]){
  m.tube([.069,k*.154,.549],[.154,k*.087,.119],.037,0x474e34,4)
  m.box(.158,k*.091,.203,.116,.151,.185,0x6f7246)
  m.box(.164,k*.089,.279,.119,.158,.044,0x948b58)
 }
 m.tube([0,0,.425],[.061,0,.698],.093,M.cheek,6)
}
function head(m,civil){
 m.lathe([[-.153,.021,0,.084,.081],[-.082,.008,0,.124,.108],[.047,0,0,.126,.12],[.129,-.014,0,.075,.07]],skin,7)
 m.box(.126,0,-.04,.041,.067,.048,0xb67753)
 if(civil){
  m.lathe([[-.067,-.064,0,.08,.114],[.046,-.012,0,.148,.126],[.144,-.021,0,.099,.092]],0x41322b,7)
 }else{
  m.lathe([[-.023,-.038,0,.17,.159],[.043,-.025,0,.167,.161],[.129,-.043,0,.135,.118],[.17,-.04,0,.067,.06]],dyed(0x827f56),9)
  m.disk(-.036,0,.017,.174,.035,0x424736,8)
  m.box(-.198,0,.058,.033,.13,.051,patch)
 }
}
module.exports=store=>{
 const part=(name,build)=>{const m=new Mesh();build(m);store('fall_'+name,m)}
 for(const civil of [false,true]){
  const suffix=civil?'_civil':''
  part('torso'+suffix,m=>torso(m,civil))
  part('head'+suffix,m=>head(m,civil))
  part('sleeve'+suffix,m=>{
   m.lathe([[-.12,0,0,.071,.074],[.078,0,0,.119,.104],[.85,0,0,.093,.086],[1.127,0,0,.073,.068]],olive,6)
   if(!civil)m.disk(0,0,.42,.116,.222,patch,6,.11)
  })
 }
 part('arm',m=>{
  m.disk(0,0,.457,.087,.965,tint(olive,.91),6,.065)
  m.lathe([[.773,0,0,.074,.067],[1.026,.016,0,.083,.061],[1.205,.017,0,.043,.046]],skin,6)
 })
 part('thigh',m=>{
  m.lathe([[-.15,0,0,.095,.096],[.226,0,0,.126,.115],[.939,0,0,.094,.092],[1.122,0,0,.083,.081]],pants,7)
  m.box(.012,0,.535,.162,.232,.292,trousers(0x706f50))
 })
 part('shin',m=>{
  m.disk(0,0,.375,.109,.85,tint(pants,.925),6,.076)
  m.disk(0,0,.787,.092,.483,M.tyre,6,.072)
  m.disk(0,0,.597,.093,.084,M.rubber,6)
  m.box(.039,0,1.038,.219,.158,.247,M.black,.033)
  m.box(.039,0,1.142,.228,.155,.058,M.ink)
 })
 part('rifle',m=>{
  m.box(0,0,.192,.086,.072,.379,0x7b472e)
  m.box(0,0,.501,.109,.081,.394,0x303633)
  m.box(-.073,0,.494,.166,.063,.086,0x222825)
  m.box(.009,0,.739,.085,.079,.185,M.wood)
  m.disk(0,0,.876,.022,.318,M.black,5)
 })
 part('launcher',m=>{
  m.disk(0,0,.5,.077,1.,M.iron,6)
  m.disk(0,0,.059,.106,.133,M.ink,6,.071)
  m.disk(0,0,.358,.088,.321,M.wood,6)
  m.box(.089,0,.565,.129,.078,.094,M.black)
  m.disk(0,0,.927,.126,.192,0x605d3b,6,.049)
 })
}
