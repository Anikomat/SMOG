'use strict'
// Bake exactly the same construction and damage geometry into the classic
// field atlas. Keep depth, normal, weather and lamp masks separate.
const {norm,cross,sub}=require('../miniatures/mesh.cjs')
const {min,max,floor,ceil,abs}=Math
function render(m,set,{w=48,d=34,h=47,anchor=94,ss=2}={}){
 const width=128*ss
 const depth=new Float32Array(width*width).fill(-1000)
 const pixels=new Uint32Array(depth.length),surface=new Uint32Array(depth.length)
 const clamp=k=>max(0,min(255,Math.round(k)))
 const verts=m.v.map(([x,y,z])=>[x*w,y*d,z*h])
 const proj=verts.map(([x,y,z])=>[(64+x-y)*ss,(anchor+.5*(x+y)-z)*ss,x+y+z])
 for(const [a,b,c,paint] of m.tri){
  const [x0,y0,z0]=proj[a],[x1,y1,z1]=proj[b],[x2,y2,z2]=proj[c]
  const ux=x1-x0,uy=y1-y0,vx=x2-x0,vy=y2-y0
  const det=ux*vy-uy*vx
  if(abs(det)<1.e-5)continue
  let [nx,ny,nz]=norm(cross(sub(verts[b],verts[a]),sub(verts[c],verts[a])))
  if(nx+ny+nz<0){nx=-nx;ny=-ny;nz=-nz}
  const tag=paint>>>24
  const lamp=tag===36&&((paint>>>16)&255)>(paint&255)
  const snow=lamp?253:Math.round(8+max(0,nz)*193)
  const packed=clamp(128+nx*106)<<16|clamp(128+ny*106)<<8|snow
  const light=lamp?1:.795+.26*max(0,nz)+.155*ny-.048*nx
  const bx=max(1,floor(min(x0,x1,x2))),ex=min(width-2,ceil(max(x0,x1,x2)))
  const by=max(1,floor(min(y0,y1,y2))),ey=min(width-2,ceil(max(y0,y1,y2)))
  for(let j=by;j<=ey;j++)for(let i=bx;i<=ex;i++){
   const s=i+.5-x0,t=j+.5-y0
   const u=(s*vy-t*vx)/det,v=(t*ux-s*uy)/det
   if(u<-.00001||v<-.00001||u+v>1.00001)continue
   const z=z0*(1-u-v)+z1*u+z2*v,index=i+j*width
   if(z<depth[index])continue
   const point=axis=>verts[a][axis]*(1-u-v)+verts[b][axis]*u+verts[c][axis]*v
   const elevation=point(2)
   if(elevation<-.15)continue
   const grain=(Math.imul(floor(i/ss)+7*floor(j/ss),1597334677)>>>24)/255
   let k=light*(.935+grain*.127)*(.80+min(.20,elevation*.028))
   if(tag===34&&floor(point(1)*.66)%3===0)k*=.85
   if(tag===38&&floor(point(0)*.75)%3===0)k*=.85
   if((tag===39||tag===40)&&floor(elevation)%3===0)k*=.91
   depth[index]=z
   pixels[index]=clamp((paint>>16&255)*k)<<16|clamp((paint>>8&255)*k)<<8|clamp((paint&255)*k)
   surface[index]=packed
  }
 }
 for(let y=1;y<127;y++)for(let x=1;x<127;x++){
  let r=0,g=0,b=0,count=0,mat=0,near=-1000
  for(let j=0;j<ss;j++)for(let i=0;i<ss;i++){
   const index=(y*ss+j)*width+x*ss+i,z=depth[index]
   if(z<=-1000)continue
   let k=1
   if(depth[index+1]<-999||depth[index+width]<-999)k=.66
   else if(depth[index-width]>z+4||depth[index-1]>z+4)k=.74
   else if(depth[index-width]<z-7)k=1.14
   const c=pixels[index]
   r+=(c>>16)*k;g+=(c>>8&255)*k;b+=(c&255)*k
   if(z>near){near=z;mat=surface[index]}
   count++
  }
  if(!count)continue
  set(x,y,clamp(r/count)<<16|clamp(g/count)<<8|clamp(b/count),(mat>>16)-128,(mat>>8&255)-128,mat&255,clamp(255*count/(ss*ss)))
 }
}
module.exports={render}
