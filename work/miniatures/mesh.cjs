'use strict';
// Small-scale orthographic modelling. +x is forward, +y starboard, z up.
// All dimensions in metres. Faces carry a material as well as a palette colour.
const PI=Math.PI,TAU=2*PI, sin=Math.sin,cos=Math.cos;
const add=(a,b)=>[a[0]+b[0],a[1]+b[1],a[2]+b[2]];
const sub=(a,b)=>[a[0]-b[0],a[1]-b[1],a[2]-b[2]];
const mul=(a,s)=>[a[0]*s,a[1]*s,a[2]*s];
const norm=a=>mul(a,1/(Math.hypot(...a)||1));
const cross=(a,b)=>[a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]];
const mix=(a,b,k)=>add(a,mul(sub(b,a),k));
const tint=(c,k)=> (c&0xff000000) | (Math.min(255,((c>>16)&255)*k)<<16) | (Math.min(255,((c>>8)&255)*k)<<8) | Math.min(255,(c&255)*k);
const paint=c=>(c&0xffffff)|0x1000000, cloth=c=>(c&0xffffff)|0x5000000;
const M={
 edge:0x222927, ink:0x121a20, hole:0x0c1316, tyre:0x262a2c, rubber:0x363839, tread:0x474a45, patina:0x827155,
 iron:0x3414b50, metal:0x3596568, rim:0x3868f88, nickel:0x3b0b4a2, black:0x3222b2e, gun:0x33a4346, 
 glass:0x4254858, pane:0x4436974, glint:0x69bc6c1, mirror:0x67dc9e6,
 lamp:0x6ffdda0, stop:0x6ef5533, amber:0x6feb346, head:0x6fff2d4,
 unit:0x200beff, stripe:0x27fdfff, number:0xc9ccac, band:0xe1dec3, 
 wood:0x995630, woodLight:0xbc7741, skin:0xcb8f66, cheek:0xad6a4a, leather:0x563f2c, rope:0x898057,
};
class Mesh{
 constructor(){this.v=[];this.tri=[];this.tags={}}
 vertex(p){this.v.push(p);return this.v.length-1}
 poly(points,c){this.face(points.map(p=>this.vertex(p)),c)}
 face(ids,c){
  if(!Number.isFinite(c))throw Error("bad material");
  for(let k=2;k<ids.length;k++)this.tri.push([ids[0],ids[k-1],ids[k],c])
 }
 // Loft matching closed cross-sections. Caps must be convex.
 loft(rings,c,cap=true){
  let prev;
  for(let k=0;k<rings.length;k++){
   const ids=rings[k].map(p=>this.vertex(p)), n=ids.length;
   if(prev){
    if(n!==prev.length)throw Error("bad rings");
    for(let i=0;i<n;i++){
     let j=(i+1)%n;
     this.face([prev[i],prev[j],ids[j],ids[i]],typeof c==='function'?c(k-1,i):c)
    }
   }
   if(cap && (k===0||k===rings.length-1))this.face(ids,typeof c==='function'?c(k===0?-1:k,-1):c);
   prev=ids
  }
 }
 // Each horizontal section is [elevation, centre x, length, width, corner cut, y].
 hull(sections,c){
  this.loft(sections.map(([z,x,l,w,cut=.04,y=0])=>{
   const a=l/2,b=w/2,e=Math.max(.0001,Math.min(a,b,cut));
   return [[a,b-e],[a-e,b],[-a+e,b],[-a,b-e],[-a,-b+e],[-a+e,-b],[a-e,-b],[a,-b+e]].map(([u,v])=>[x+u,y+v,z])
  }),c)
 }
 box(x,y,z,l,w,h,c,cut=0,angle=0){
  if(cut>0&&!angle){this.hull([[z-h/2,x,l,w,cut,y],[z+h/2,x,l,w,cut,y]],c);return}
  let C=cos(angle),S=sin(angle);
  this.loft([-1,1].map(d=>[[1,1],[-1,1],[-1,-1],[1,-1]].map(([i,j])=>[x+(C*i*l-S*j*w)*.5,y+(S*i*l+C*j*w)*.5,z+d*h*.5])),c)
 }
 // A prism with a custom side profile. Split concave shapes into convex panels.
 profile(profile,y,w,c){this.loft([-1,1].map(k=>profile.map(([x,z])=>[x,y+k*w/2,z])),c)}
 tube(a,b,r,c,n=8,r2=r,angle=.0){
  const axis=norm(sub(b,a)),p=norm(cross(axis,Math.abs(axis[2])<.99?[0,0,1]:[0,1,0])),q=cross(axis,p);
  const rings=[[],[]];
  for(let i=0;i<n;i++){
   const phi=angle+TAU*i/n, u=add(mul(p,cos(phi)),mul(q,sin(phi)));
   rings[0].push(add(a,mul(u,r))); rings[1].push(add(b,mul(u,r2)));
  }
  this.loft(rings,c)
 }
 disk(x,y,z,r,h,c,n=12,top=r){this.tube([x,y,z-h*.5],[x,y,z+h*.5],r,c,n,top)}
 // Elliptical horizontal sections [z,x,y,x radius,y radius].
 lathe(sections,c,n=12,phase=PI/n){
  this.loft(sections.map(([z,x,y,a,b])=>Array.from({length:n},(_,j)=>{
   const t=phase+j*TAU/n;return [x+a*cos(t),y+b*sin(t),z]
  })),c)
 }
 ball(p,x,y,z,c,n=8){
  this.lathe([[-.98,.21],[-.6,.8],[0,1],[.6,.8],[.98,.21]].map(([dz,s])=>[p[2]+z*dz,p[0],p[1],x*s,y*s]),c,n)
 }
 merge(part,origin=[0,0,0],yaw=0,pitch=0,roll=0){
  const start=this.v.length,C=cos(yaw),S=sin(yaw),P=cos(pitch),Q=sin(pitch),A=cos(roll),B=sin(roll);
  for(const [x,y,z] of part.v){
   const v=y*A-z*B,t=y*B+z*A,u=x*P-t*Q,w=x*Q+t*P;
   this.v.push(add(origin,[u*C-v*S,v*C+u*S,w]));
  }
  for(let [i,j,k,c] of part.tri)this.tri.push([start+i,start+j,start+k,c]);
 }
}
module.exports={PI,TAU,sin,cos,add,sub,mul,norm,cross,mix,tint,paint,cloth,M,Mesh};
