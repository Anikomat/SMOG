'use strict'
// Damage is cut from the actual house, including annexes and window frames.
// Positive half spaces bound the part that is missing from each triangle.
const {Mesh,TAU,cos,sin,seed,tint,iron}=require('./structure.cjs')
const {shell}=require('./buildings.cjs')
const {mix,sub,cross}=require('../miniatures/mesh.cjs')
const dot=([u,v,w,d],[x,y,z])=>x*u+y*v+z*w+d
const close=(p,q)=>Math.abs(p[0]-q[0])+Math.abs(p[1]-q[1])+Math.abs(p[2]-q[2])<1e-6
function emit(m,poly,c){
 for(let i=2;i<poly.length;i++){
  const a=poly[0],b=poly[i-1],d=poly[i]
  if(close(a,b)||close(a,d)||close(b,d)||Math.hypot(...cross(sub(b,a),sub(d,a)))<1e-7)continue
  m.poly([a,b,d],c)
 }
}
function cut(src,planes,k,center){
 const m=new Mesh()
 m.v=src.v.slice()
 for(const [a,b,c,color] of src.tri){
  const corners=[src.v[a],src.v[b],src.v[c]]
  const pane=(color>>>24)===36
  const [x,y,z]=corners[0]
  const r=Math.hypot(x-center[0],y-center[1])
  const value=pane?0x212428:tint(color,k*(r<.31&&z>.28?.7:1.))
  if(planes.some(p=>corners.every(v=>dot(p,v)<=0))){
   m.tri.push([a,b,c,value])
   continue
  }
  let poly=corners
  for(const p of planes){
   if(poly.length<3)break
   const kept=[],inside=[]
   let u=poly[poly.length-1],du=dot(p,u)
   for(const v of poly){
    const dv=dot(p,v)
    if((du>0)!==(dv>0)){
     const pt=mix(u,v,du/(du-dv))
     kept.push(pt)
     inside.push(pt)
    }
    if(dv>0)inside.push(v)
    else kept.push(v)
    u=v
    du=dv
   }
   emit(m,kept,pane?0x171819:tint(value,.68))
   poly=inside
  }
 }
 return m
}
// The support plinth is just below the visible heaps. One depth function
// anchors plaster, broken beams and roofing at either detail level.
function rubble(m,id,stage,low,primary,palette,wood,works){
 const rand=seed(id*37+657),detail=seed(id*13+405)
 const sign=rand()>.5?1:-1,side=rand()>.5?1:-1
 const phase=rand()*TAU,level=stage===2?1.31:1.
 function ground(x,y){
  const d=Math.max(Math.abs(x),Math.abs(y))
  const a=Math.max(0,1-Math.hypot(x+.155*sign,y-.109*side)*2.06)
  const b=Math.max(0,1-Math.hypot(x-.247*sign,y+.17*side)*3.56)
  const lump=.102*a+.091*b+.012*sin(phase+x*25)*cos(y*21)
  return .018+level*Math.max(0,(.52-d)*.058+lump)
 }
 m.box(0,0,-.042,.921,.923,.090,0x35322e,.076)
 const N=low?5:10
 const grid=Array.from({length:N+1},(_,i)=>Array.from({length:N+1},(_,j)=>{
  const x=(i/N-.5)*.944+(detail()-.5)*(i&&i<N?.58/N:.093)
  const y=(j/N-.5)*.944+(detail()-.5)*(j&&j<N?.58/N:.102)
  return [x,y,ground(x,y)+(detail()-.5)*.027]
 }))
 for(let i=0;i<N;i++)for(let j=0;j<N;j++){
  const p=grid[i][j],q=grid[i+1][j],s=grid[i+1][j+1],t=grid[i][j+1]
  const c=tint(detail()>.69?primary:0x65574e,.59+.34*detail())
  m.poly([p,q,s],c)
  m.poly([p,s,t],tint(c,.76+.48*detail()))
 }
 // Short runs of torn masonry on opposite sides of the footprint.
 for(const j of [-1,1]){
  const x=.428*j,y=.152*j*sign,w=.105,h=(stage===2?.17:.076)*(.71+.36*rand())
  const c=tint(primary,.81)
  for(let k=0;k<3;k++){
   const z=h*(.92-.282*k+rand()*.27),a=y+(k-1)*w*side
   m.box(x,a,z*.42,.043,w,z*1.1,c)
   if(!low){
    m.box(x+.003*side,a,z,.049,w*.85,.018,tint(c,1.31),0,.13*sign)
    if(!wood && k<2)m.tube([x,a,z],[x-.033*j,a+.025,z+.046],.0045,0x40312a,4)
   }
  }
 }
 // Aim a collapsed truss across a mound. Both rails break at the kink.
 const angle=phase+.73
 const on=(x,y,z)=>[x*cos(angle)-y*sin(angle),x*sin(angle)+y*cos(angle),z*level]
 const charred=wood?0x402c22:works?0x392f2a:0x544237
 const damaged=wood?0xa58057:works?0x8e644b:0xa38a73
 if(works){
  const node=(n,rail)=>{
   const x=(n-3)*.117
   const z=[.032,.089,.146,.20,.149,.112,.059][n]+rail*(.105-.008*n)
   return on(x,(.095+Math.max(0,n-3)*.035-rail*.064)*side,z)
  }
  for(let j=0;j<6;j+=low?3:1){
   for(let k=0;k<2;k++)if(j!==4||!k)m.tube(node(j,k),node(j+(low?3:1),k),.011,k?damaged:charred,4)
   if(!low&&j!==4)m.tube(node(j,j%2),node(j+1,1-j%2),.007,iron,4)
  }
  if(!low)m.tube(node(4,1),on(.202,.013,.24),.008,0x795343,4,.005)
 }else{
  for(let j=0;j<(low?2:5);j++){
   const x=(j-2)*.073
   m.tube(on(-.323,x,.039),on(.052,x+.035,.193-.016*j),.019,charred,4,.012)
   if(!low)m.tube(on(.052,x+.035,.193-.016*j),on(.083,x+.029,.202-.016*j),.014,damaged,4,.001)
  }
  m.tube(on(-.109,-.28,.069),on(.012,.33,.197),.019,0x493834,4)
 }
 if(low)return
 // Corrugated roofing, folded along the old ridges as it fell.
 if(!wood)for(let i=0;i<(works?3:1);i++){
  const x=[-.186,.173,.252][i],y=[-.206,-.172,.18][i]*side
  const c=works?[0x5f6966,0x91573f,0x717875][i]:0x764131
  const width=[.157,.11,.156][i],length=[.248,.214,.171][i]
  const edge=(k,v)=>{
   const t=k/8-.5,u=v*.5-.5
   const z=.122-.055*i*.31+.006*(k%2)+[.014,-.042,.031][v]+.061*t
   return on(x+width*t+u*.076,y+length*u+t*.022,Math.max(.031,z))
  }
  for(let k=0;k<8;k++)for(let v=0;v<2;v++)
   m.poly([edge(k,v),edge(k+1,v),edge(k+1,v+1),edge(k,v+1)],tint(c,k%2?1.15:.78))
 }
 // Scatter smaller chunks outside the old walls and leave a few upright
 // fragments of the lintels. Keep the clear road beyond the rubble free.
 for(let i=0;i<40;i++){
  const a=i%4*TAU*.25,off=detail()*.94-.47,d=.44+.10*detail()
  const x=d*cos(a)-off*sin(a),y=d*sin(a)+off*cos(a)
  const span=.012+.043*detail(),color=tint(palette[i%7],.49+.54*detail())
  const p=[[x-span,y-span*.17,.001],[x+span*.36,y-span*.55,.002],[x+span*.63,y+span*.83,0]]
  const tip=[x-span*.31,y,span*(.75+detail()*.66)]
  for(let j=0;j<3;j++)m.poly([tip,p[j],p[(j+1)%3]],tint(color,j==2?1.26:.82))
 }
 for(const j of [-1,1]){
  const x=j*(.141+rand()*.127),y=j*sign*.39
  const z=(.096+rand()*.087)*level
  m.tube([x,y,.02],[x+.03*j,y-.052*sign,z],.025,charred,4,.021)
  m.tube([x+.03*j,y-.052*sign,z],[x+.122*j,y-.132*sign,.047],.018,damaged,4,.014)
 }
 // Half-buried, uneven wedges with a freshly exposed fracture face.
 for(let i=0;i<99;i++){
  const x=(detail()-.5)*.906,y=(detail()-.5)*.896,z=ground(x,y)
  const size=(i<18?.064:.022)+detail()*.053
  const h=size*(.28+detail()*.39),theta=detail()*TAU,rate=.35+detail()*.56
  const v=(a,b,d)=>[x+size*(a*cos(theta)-rate*b*sin(theta)),y+size*(a*sin(theta)+rate*b*cos(theta)),z+h*d]
  const a=v(-.55,-.28,-.38),b=v(.58,-.61,-.31),c=v(.27,.56,-.21),d=v(-.34,.43,-.19)
  const e=v(-.46,-.21,.57),f=v(.48,-.39,.17),g=v(.14,.31,.47+detail()*.78)
  const material=tint(palette[i%7],.56+detail()*.48)
  m.poly([a,b,f,e],material)
  m.poly([b,c,g,f],tint(material,.69))
  m.poly([c,d,e,g],tint(material,.88))
  m.poly([d,a,e],material)
  m.poly([e,f,g],tint(material,1.21))
 }
}
function model(id,stage,low=false){
 if(!stage)return shell(id,low)
 const timber=id<3||(id>=12&&id<=15),works=id>=18
 const rand=seed(id+312)
 const a=TAU*rand(),u=cos(a),v=sin(a)
 const x=.19*u,y=.21*v
 const ash=0x2b2827,primary=timber?0x845438:works?0x837973:0xa1765a
 const materials=[primary,0x61554a,0x39383a,0x9b927e,0x403833,works?0x5b6969:0x854331,0x746254]
 if(stage===1){
  const cutAt=.27+rand()*.07
  const planes=Array.from({length:6},(_,n)=>{
   const dx=cos(a+n*TAU/6)*(1.54+rand()*.4),dy=sin(a+n*TAU/6)*(1.64+rand()*.58)
   return [-dx,-dy,1,dx*x+dy*y-cutAt]
  })
  const m=cut(shell(id,low),planes,.91,[x,y])
  m.box(x,y,cutAt-.029,.45,.45,.04,ash)
  if(!low){
   for(let i=-2;i<=2;i++){
    const q=x+i*.089,h=.452+rand()*.106
    m.tube([q,y-.19,h+.087],[q+.013,y+.191,h-.12],.014,0x453731,4)
   }
   for(let i=0;i<9;i++)m.box(x+rand()*.32-.16,y+rand()*.32-.16,cutAt+rand()*.08,.13,.072,.075,tint(materials[i%7],.7),0,rand()*2.9)
  }
  return m
 }
 const m=stage===2?cut(shell(id,low),[
  [u*.53,v*.53,1,-.283],[-v*.19,u*.19,1,-.125]
 ],.66,[0,0]):new Mesh()
 rubble(m,id,stage,low,primary,materials,timber,works)
 return m
}
module.exports={model}
