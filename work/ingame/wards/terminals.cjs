'use strict'
// Rail-served manufacturing belts. The track centre strip and approaches
// are reserved by the survey, including space for railway signals and sheds.
module.exports=function terminals({building,plant,free,place,pave,roads,yards}){
 const Q=Math.PI/2
 const radii=[3.15,3.6,1.8,3.65,3.55,.95,.9,2.68,1.6,1.65]
 const put=(x,y,k,a=0)=>place(x,y,k,a,radii[k-48])
 // Each railhead backs onto an industrial zone. All truck circulation
 // stays outside the track fan. Only the apron touches the railway.
 for(const [axis,lo,hi,stop,side] of yards){
  // Maintenance bays and a service court beside the truck entrance.
  for(const dir of [-1,1]){
   const x=axis+dir*51
   for(let j=0;j<4;j++){
    const y=lo===0?hi-14-j*15:lo+14+j*15
    if(building(x,y,10,9,5,23,dir*Q))pave(x-dir*9,y,8,11,0)
   }
  }
  const inward=lo===0?-1:1
  const end=lo===0?hi:lo
  for(const dir of [-1,1]){
   const x=axis+dir*30
   for(let y=lo+3;y<hi-4;y+=65){
    const n=Math.min(65,hi-y)
    pave(axis+dir*26,y+n/2,27,n,0,0,true)
    pave(axis+dir*25.8,y+n/2,5,n,3,0,true)
    for(let i=4;i<n-1;i+=9)pave(axis+dir*25.8,y+i,.15,3,1,0,true)
   }
   for(let y=lo+36,j=0;y<hi-18;y+=62,j++){
    const mode=(j+(dir>0?1:0)+(axis===3036?1:0))%4
    if(Math.abs(y-stop)<40&&dir===side){
     pave(x,stop,12,42,1)
     for(const k of [-1,1]){
      put(x,stop+15*k,54)
      plant(x+dir*4,stop+k*10,10)
      place(x,stop+8*k,7,dir*Q,.95)
     }
     continue
    }
    const z=axis+dir*48
    if(building(z,y,36,14,mode===1?11:7,[18,22,19,23][mode],Q)){
     pave(z,y,19,42,0)
     for(let i=-2;i<=2;i++)put(z+dir*9.5,y+i*3.6,57,Q)
    }
    const q=x+dir*3
    if(mode===0){
     put(q,y,51,Q)
     for(const i of [-2,-1,1,2])put(q,y+i*8,48,Q)
    }else if(mode===1){
     for(const i of [-2,-1,0,1])put(q,y+i*8,52,Q)
     put(q,y+18,50)
    }else if(mode===2){
     for(let i=-2;i<=2;i++)put(q,y+i*8,i%2?49:55,Q)
    }else{
     put(q,y-11,56);put(q,y-4,49,Q);put(q,y+5,48,Q);put(q,y+14,48,Q)
    }
    put(q,y+25,54)
    for(let k=-2;k<=2;k++)plant(z+dir*12,y+k*8,18,6.4)
   }
  }
  // Truck loop across the buffer end, and gatehouse on the access road.
  const y=end-inward*8
  pave(axis,y,58,16,0,0,true)
  pave(axis,y,56,6,3,0,true)
  for(let k=-2;k<=2;k++)pave(axis+k*10,y,5,.16,1,0,true)
  put(axis+side*18,y-inward*6,56)
  put(axis-side*14,y-inward*6,53)
  put(axis+side*6,y-inward*6,49)
  for(let j=0;j<10;j++)put(axis-16+j*3.6,y-inward*10,57)
 }
 return function roadsides(){
 // Repeat only the service logic, not an identical yard, at collectors
 // outside the railway reserve. Keep forests and the river bend open.
 for(const [seq,w] of roads){
  if(w<11||seq.length>20)continue
  for(let i=1;i<seq.length;i++){
   const [x,y]=seq[i-1],[u,v]=seq[i]
   const a=Math.atan2(v-y,u-x),c=Math.cos(a),s=Math.sin(a)
   for(let t=20;t<Math.hypot(u-x,v-y)-10;t+=8.6)for(const side of [-1,1]){
    const at=(n,offset=0)=>[x+c*(t+offset)-side*s*(w/2+n),y+s*(t+offset)+side*c*(w/2+n)]
    const [px,py]=at(5.2)
    if(px<25||px>3975||py<25||py>3975||(px>1200&&px<2800&&py>1200&&py<2800))continue
    const j=Math.round(t/8.6)
    if(j%7===1)put(px,py,54,a)
    else if(j%5!==0)plant(px,py,j%6===2?9:18,5.2+j%3)
    if(j%10===4&&free(...at(13),5)){
     const q=at(13)
     if(put(...q,j%3===0?56:55,a+(side>0?Math.PI:0)))pave(...q,7,7,0,a)
    }
   }
  }
 }
 }
}
