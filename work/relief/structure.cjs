'use strict'
// Modules use plan coordinates (x, y) and a vertical z. The same faces
// supply the full mesh, the distant mesh and the orthographic sprite baker.
const {Mesh, tint, PI, TAU, cos, sin}=require('../miniatures/mesh.cjs')
const material=n=>c=>n*0x1000000+(c&0xffffff)
const tile=material(34),plaster=material(35),glass=material(36),steel=material(37)
const tin=material(38),brick=material(39),timber=material(40),felt=material(41)
const warm=0xe8d8b6,concrete=0x9c9382,stone=0x777066,iron=0x484b47,tar=0x342f2d
const pane=glass(0x2f4a53),sunny=glass(0xb78951),beam=0x674839
const dark=0x24252a,pair=[-1,1]
const rand=(key,j)=>((Math.imul((key+31)*37+j,73244475)>>>4)%193)/193
const seed=n=>{let s=(n+99)*387823;return ()=>((s=(Math.imul(s,1664525)+1013904223)>>>0)/4294967296)}
const trim=(v,z=1)=>tint(v,z)
// A single quad is enough for applied moulding or a glazed panel. All
// substantial projections have side faces and participate in shadowing.
function plane(m,a,b,c,d,paint){m.poly([a,b,c,d],paint)}
function stripe(m,x,y,z,w,h,c){
 plane(m,[x-w/2,y,z-h/2],[x+w/2,y,z-h/2],[x+w/2,y,z+h/2],[x-w/2,y,z+h/2],c)
}
function ground(m,x,y,z,w,d,c){
 plane(m,[x-w/2,y-d/2,z],[x+w/2,y-d/2,z],[x+w/2,y+d/2,z],[x-w/2,y+d/2,z],c)
}
function hardstand(m,x,y,w,d,z=.042,c=stone){
 m.box(x,y,z*.5-.065,w,d,z+.13,c)
}
// Most distant campuses retain their actual plan, roof breaks, major
// windows and chimneys. Individual frames are only useful in the near LOD.
function walls(m,low,id,x,y,w,d,z,c,style={}){
 const {floors=1,cols=4,ends=2,door=0,shutters=0,sashes=warm,
  band=false,base=.05,depth=.002,blind=false,store=false}=style
 m.box(x,y,(z-.13)*.5,w,d,z+.13,c)
 if(!low){
  m.box(x,y,base*.5-.03,w+.009,d+.009,base+.06,stone)
  m.box(x,y,z-.028,w+.016,d+.016,.036,trim(c,.64))
 }
 if(blind)return
 for(let side=0;side<4;side++){
  const face=new Mesh(),end=!!(side&1),back=side>1,l=end?d:w
  const count=end?ends:cols
  if(!count)continue
  const height=(z-base-.055)/floors
  if(low){
   if(floors>=2||band||store)
    stripe(face,0,.005,z*(store?.42:.68),l*.83,store?.22:.108,tint(pane,.96))
   else stripe(face,0,.005,z*.47,l*.30,z*.56,iron)
  }else{
   for(const dir of pair)stripe(face,dir*(l*.5-.023),depth,z*.47,.035,z*.89,trim(c,.8))
   for(let row=0;row<floors;row++){
    const level=base+height*row,zc=level+height*.55
    const spacing=(l-.074)/count
    for(let n=0;n<count;n++){
     const u=(n-(count-1)*.5)*spacing
     if(!row&&!end&&!back&&door&&n===Math.floor((count-1)/2)){
      const wd=Math.min(spacing*.76,.155),top=height*.85
      stripe(face,u,.006,top*.5+base,wd,top,tar)
      stripe(face,u,.009,top*.48+base,wd*.78,top*.92,door)
      stripe(face,u,.011,top*.74+base,wd*.57,top*.27,pane)
      face.box(u,.024,base*.5,wd*1.24,.08,base,concrete)
      face.box(u,.042,base+top+.013,wd*1.38,.115,.026,trim(door,1.16))
     }else{
      const wd=spacing*(band?.9:(store&&row===0?.84:.62))
      const high=height*(store&&row===0?.74:band?.48:.56)
      const bright=(id*7+n*11+row*5+side*3)%17===0
      const tone=(id+n*31+row*11+side*13)%5
      const color=bright?sunny:tint(pane,.73+tone*.116)
      stripe(face,u,.005,zc,wd,high,trim(c,.46))
      stripe(face,u,.008,zc-.006,wd*.84,high*.82,color)
      if(!bright)stripe(face,u,.011,zc+high*.216,wd*.8,high*.272,glass(0x557079))
      stripe(face,u,.013,zc,.009,high*.9,sashes)
      if(!band)stripe(face,u,.014,zc-high*.452,wd*1.11,.019,sashes)
      if(shutters){
       for(const s of pair)stripe(face,u+s*wd*.625,.01,zc,wd*.213,high,shutters)
      }
     }
    }
    if(row&&style.ledge)face.box(0,.008,level,l+.015,.028,.02,style.ledge)
   }
  }
  const angle=-side*PI*.5
  m.merge(face,[x+sin(-angle)*(end?w:d)*.5,y+cos(angle)*(end?w:d)*.5,0],angle)
 }
}
function chimney(m,low,x,y,z,h,c=brick(0x985937),r=.085){
 m.box(x,y,z+h*.5,r,r,h,c)
 if(!low){
  m.box(x,y,z+h-.027,r+.025,r+.025,.044,trim(c,.86))
  ground(m,x,y,z+h+.003,r*.63,r*.63,dark)
 }
}
function stack(m,low,x,y,h,r=.072){
 const steps=low?6:12
 m.disk(x,y,h*.39,r*1.16,h*.86,brick(0x96513b),steps,r*.81)
 const top=h*.77
 const n=low?2:4
 for(let i=0;i<n;i++)m.disk(x,y,top+(h-top)*(i+.5)/n,r*.84,(h-top)/n,i%2?0xb8492d:0xe1d5ae,steps)
 m.disk(x,y,h+.01,r*.92,.024,iron,steps)
 if(!low){
  m.disk(x,y,h+.024,r*.72,.006,dark,steps)
  for(const z of [.23,.39,.56,.72])m.disk(x,y,h*z,r*(1.21-z*.39),.018,iron,steps)
 }
}
// Roof cross-section, e.g. a gable, a gambrel, an asymmetrical shed or
// cylindrical vault. All flashings follow the very same ridge line.
function cap(m,low,x,y,w,d,z,points,c,ends,style={}){
 const {edge=tar,ridge=0,ribs=0,thick=.028,trimColor=0}=style
 const section=points.map(([v,h])=>[y+v*d,z+h])
 const halves=pair.map(s=>section.map(([v,h])=>[x+s*w*.5,v,h]))
 for(let i=1;i<section.length;i++){
  const [a,b]=[halves[0][i-1],halves[1][i-1]]
  const [e,f]=[halves[0][i],halves[1][i]]
  const color=Array.isArray(c)?c[(i-1)%c.length]:c
  plane(m,a,b,f,e,color)
  if(!low){
   for(const [p,q] of [[a,e],[b,f]]){
    plane(m,p,q,[q[0],q[1],q[2]-thick],[p[0],p[1],p[2]-thick],trimColor||edge)
   }
   if(ribs)for(let j=0;j<=ribs;j++){
    const u=x+w*(j/ribs-.5)*.972
    const [v,t]=section[i-1], [vv,tt]=section[i]
    plane(m,[u-.005,v,t+.006],[u+.005,v,t+.006],[u+.005,vv,tt+.006],[u-.005,vv,tt+.006],trimColor||trim(color,1.39))
   }
  }
  if(i<section.length-1&&ridge){
   if(!low||section.length===3)m.box(x,e[1],e[2]+.002,w+.014,.037,.032,ridge)
  }
 }
 for(let side=0;side<2;side++){
  const vertex=halves[side]
  const u=vertex[0][0]+(side?-1:1)*.018
  for(let i=1;i<section.length;i++){
   const [v,h]=section[i-1], [q,t]=section[i]
   if(h<=z&&t<=z)continue
   plane(m,[u,v,z-.014],[u,q,z-.014],[u,q,t-.006],[u,v,h-.006],ends)
  }
  if(!low){
   const [a,h]=section[side?section.length-1:0]
   m.box(x,a,h-.021,w,.019,.04,edge)
  }
 }
}
function gable(m,low,x,y,w,d,z,rise,c,ends,accents={}){
 cap(m,low,x,y,w,d,z,[[-.5,0],[0,rise],[.5,0]],c,ends,{ridge:trim(c,1.15),...accents})
}
function hip(m,low,x,y,w,d,z,rise,c,inset=.25){
 const half=w/2,stop=Math.max(.012,half-inset*w)
 for(const sign of pair){
  const v=y+sign*d*.5
  plane(m,[x-half,v,z],[x+half,v,z],[x+stop,y,z+rise],[x-stop,y,z+rise],c)
  m.poly([[x+sign*half,y-d*.5,z],[x+sign*half,y+d*.5,z],[x+sign*stop,y,z+rise]],tint(c,.92))
  if(!low){
   m.box(x,v,z-.014,w,.024,.036,tar)
   m.box(x+sign*half,y,z-.014,.024,d,.036,tar)
   for(const k of pair)m.tube([x+sign*half,y+k*d*.5,z],[x+sign*stop,y,z+rise],.012,trim(c,1.18),4)
  }
 }
 m.box(x,y,z+rise+.002,stop*2+.02,.044,.039,trim(c,1.22))
}
function flat(m,low,x,y,w,d,z,c,rim=0xd6c7ac){
 m.box(x,y,z,w,d,.044,trim(c,.76))
 ground(m,x,y,z+.023,w-.018,d-.018,c)
 if(low)return
 for(const s of pair){
  m.box(x+s*(w/2-.012),y,z+.032,.024,d,.063,rim)
  m.box(x,y+s*(d/2-.012),z+.032,w,.024,.063,rim)
 }
}
function canopy(m,low,x,y,w,d,z,c,posts=3){
 m.box(x,y,z,w,d,.034,c)
 if(low)return
 for(let k=0;k<posts;k++){
  const u=x+(k/(posts-1)-.5)*w*.91
  m.box(u,y+d*.38,z*.5,.031,.031,z,trim(c,.79))
  m.tube([u,y+d*.38,z*.68],[u,y-d*.39,z-.009],.014,trim(c,.87),4)
 }
 m.box(x,y+d*.5,z-.035,w,.016,.042,trim(c,.58))
}
function fan(m,low,x,y,z,w=.19,c=0xa6a28e){
 m.box(x,y,z+.043,w,w*.91,.086,steel(c))
 if(low)return
 m.disk(x,y,z+.088,w*.34,.014,steel(iron),9)
 for(let j=0;j<4;j++)m.box(x,y+(j-1.5)*w*.114,z+.099,w*(j%3?.66:.49),.012,.009,0x7c7d70)
}
function dormer(m,low,x,y,z,w=.162,paint=warm){
 const v=.145
 m.box(x,y,z,w,v,.139,paint)
 gable(m,low,x,y,w+.025,v+.001,z+.064,.051,tile(0x68473b),paint)
 if(!low)stripe(m,x,y+v*.5+.004,z+.019,w*.65,.086,pane)
}
function vault(m,low,x,y,w,d,z,h,c,ends,ribs){
 const steps=low?5:12
 const arc=Array.from({length:steps+1},(_,i)=>[-cos(i*PI/steps)*.5,sin(i*PI/steps)*h])
 cap(m,low,x,y,w,d,z,arc,c,ends,{ribs,trimColor:trim(c,1.23)})
}
module.exports={tile,plaster,glass,steel,tin,brick,timber,felt,Mesh,PI,TAU,sin,cos,tint,trim,rand,seed,warm,concrete,stone,iron,tar,pane,beam,dark,pair,plane,stripe,ground,hardstand,walls,chimney,stack,cap,gable,hip,flat,canopy,fan,dormer,vault}
