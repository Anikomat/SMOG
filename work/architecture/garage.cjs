'use strict'
// Classic renderer. Quantize only the painted car's yaw, never its map position.
const path=require('node:path'),sharp=require('sharp')
const {Mesh,TAU}=require('../miniatures/mesh.cjs')
const {vehicle}=require('../relief/roadside.cjs')
const {render}=require('../battlefield/house_sprites.cjs')
const size=128,yaws=24,w=size*12,h=size*12
const pixels=Buffer.alloc(w*h*4)
for(let id=0;id<6;id++){
 const src=vehicle(id)
 for(let a=0;a<yaws;a++){
  const m=new Mesh(),angle=a*TAU/yaws
  m.merge(src,[0,0,0],angle)
  const ox=(a%12)*size,oy=(2*id+Math.floor(a/12))*size
  render(m,(x,y,c,nx,ny,snow,alpha)=>{
   const p=((x+ox)+(y+oy)*w)*4
   pixels[p]=c>>16;pixels[p+1]=(c>>8)&255;pixels[p+2]=c&255;pixels[p+3]=alpha
  },{w:11.1,d:11.1,h:11.1*Math.sqrt(1.5),anchor:73,ss:3})
 }
}
sharp(pixels,{raw:{width:w,height:h,channels:4}}).png().toFile(path.resolve(__dirname,'../../godot/assets/lod/roadside.png')).catch(e=>{console.error(e);process.exitCode=1})
