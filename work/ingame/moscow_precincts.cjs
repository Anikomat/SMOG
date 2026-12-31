'use strict'
// Small-scale city interventions. One source unit is 2.5 metres. The
// generator, the material lookup and the shop forecourts share this plan.
const round=x=>Math.round(x*100)/100
const rad=d=>d*Math.PI/180
module.exports=function precincts({g,house:solid,block,points,canopy,rect,line,box,hit}){
 const plots=[],retail=[],groups=[],built=[],wards={}
 function parcel(x,y,ward){
  const seed=(x*157+y*233)%8191
  const pad=(l,t,r,b)=>[l,t,r,b]
  const limits=pad(x===2000?16:10,y===2000?20:10,x===1920?64:70,y===1920?60:70)
  const inside=b=>b.x-b.rx>=limits[0]-.01&&b.x+b.rx<=limits[2]+.01&&b.y-b.ry>=limits[1]-.01&&b.y+b.ry<=limits[3]+.01
  const color=['#999590','#bbb5a8','#a47966','#616263','#738653','#626569']
  const lots=[]
  block(x+2,y+2,76,76,3,'#aaa79c')
  function plot(u,v,w,d,mat,angle=0){
   const a=rad(angle)
   plots.push([round(x+u),round(y+v),Math.cos(a),Math.sin(a),w/2,d/2,mat])
   g.save();g.translate(x+u,y+v);g.rotate(a)
   rect(-w/2,-d/2,w,d,color[mat])
   if(mat===4){
    g.strokeStyle='#c1bba0';g.lineWidth=.32;g.strokeRect(-w/2,-d/2,w,d)
   }else if(mat===5){
    for(let i=0;i<=Math.round(w/1.22);i++)rect(-w/2+i*1.22-.056,-d/2,.112,d,'#dbd4b9')
    rect(-w/2,-d/2,w,.14,'#e2d8b4')
   }
   g.restore()
  }
  function prop(u,v,kind,variant=0,angle=0){
   retail.push([round(x+u),round(y+v),kind,variant,rad(angle)])
  }
  function tree(u,v,species=9){canopy(x+u,y+v,species,5.2+((u+v)*13%19)/10)}
  function house(u,v,w,d,h,style,angle=0){
   const b=box(u,v,w,d,rad(angle))
   if(!inside(b)||lots.some(other=>hit(b,other,-.001)))throw Error('lot conflict '+JSON.stringify([ward,x,y,u,v,w,d,angle,limits,lots.filter(other=>hit(b,other,-.001))]))
   if(!solid(round(x+u),round(y+v),w,d,h,style,rad(angle)))return false
   lots.push(b);built.push([ward,x+u,y+v,style]);return true
  }
  function row(u,v,w,n,angle=0,d=8,h=10){
   const a=rad(angle),step=w/n
   const start=built.length
   for(let i=0;i<n;i++){
    const offset=(i+.5)*step-w*.5
    house(u+offset*Math.cos(a),v+offset*Math.sin(a),round(step-.04),d,h+((seed+i)%4===0?2:0),11,angle)
   }
   groups.push([x+u,y+v,built.length-start,a])
  }
  function park(u,v,n,angle=0,s=0){
   plot(u,v,n*1.22,2.7,5,angle)
   const a=rad(angle)
   for(let i=0;i<n;i++){
    const offset=(i+.5-n*.5)*1.22
    if((i*11+i*i+s+seed)%7<3)continue
    prop(u+Math.cos(a)*offset,v+Math.sin(a)*offset,0,(seed+i+2*s)%5,angle+((i+s)%3?0:180))
   }
  }
  function mall(u=40,v=40,variant=0){
   plot(u,v,48,52,3)
   plot(u,v-11,41,24,0)
   house(u,v-11,36,20,6,15)
   plot(u,v+1.65,40,5.3,1)
   plot(u,v+1.7,7,5.2,2)
   for(const dx of [-15,-10,10,15])prop(u+dx,v+2.8,4)
   for(const dx of [-3,-1.5,1.5,3])prop(u+dx,v+3.45,5)
   for(let j=0;j<3;j++){
    const dy=[7,13,20][j]
    park(u-10,v+dy,10,0,j+variant)
    park(u+10,v+dy,10,0,j+3+variant)
   }
   plot(u,v+15,2.8,21.4,2)
   for(const dy of [5,10,16.5,23]){
    for(let i=-3;i<=3;i++)plot(u,v+dy+i*.37,2.45,.19,1)
   }
   for(const sx of [-1,1]){
    plot(u+sx*17.4,v+13.3,1.7,16.5,4)
    for(const dy of [7,13,19])tree(u+sx*17.4,v+dy,11)
    prop(u+sx*2.8,v+13,1)
    prop(u+sx*21,v-19,3)
   }
   prop(u+15,v+24,2,variant%3)
   plot(u,v+25,27,1.45,4)
   for(let i=-5;i<=5;i++)prop(u+i*2.3,v+25,4)
  }
  plot(40,40,68,68,0)
  const ctx={x,y,house,row,park,mall,tree,prop,plot}
  ward(ctx)
 }
 function develop(x,y){
  let name=''
  if(x>=1840&&x<2160&&y<1760)name='north'
  if(x>=1840&&x<2160&&y>=2240)name='south'
  if(x>=2160&&x<2400&&y>=2000&&y<2400)name='east'
  if(x>=1520&&x<1680&&y<1360)name='west'
  if(!name)return false
  if(points.some(([a,b])=>a>=x-2&&a<=x+82&&b>=y-2&&b<=y+82))return false
  const draw=require('./wards/'+name+'.cjs')
  parcel(x,y,draw)
  wards[name]=(wards[name]||0)+1
  return true
 }
 return {develop,plots,retail,groups,built,wards}
}
