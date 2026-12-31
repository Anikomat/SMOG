'use strict'
// Walkable neighbourhoods along the two outer avenues. Source units are 2.5 m.
// Building local +Y faces the street or the shared garden.
module.exports=function arterial({building,plant,free,place,pave,roads}){
 const Q=Math.PI/2
 const put=(x,y,k,a=0)=>place(x,y,k,a,k===0?1.3:k===7?1:.86)
 const wards=[{x:1080,road:1040,sign:1},{x:3114,road:3200,sign:-1}]
 const junctions=[1200,2000,2800]
 // Garden walks run between the rows. The road and junction reservations
 // naturally divide these strips into separate public gardens.
 for(const {x,sign} of wards){
  for(let y=850;y<3160;y+=42){
   if(junctions.some(c=>Math.abs(y-c)<26))continue
   pave(x,y,13,38,4)
   pave(x,y,2.5,38,0)
   pave(x,y+9,12,2.1,0)
  }
  for(const y of junctions){
   // A small public square beside the cross street, with planted edges.
   for(const sy of [-1,1]){
    pave(x,y+sy*25,22,21,4)
    pave(x,y+sy*25,3,21,1)
    pave(x,y+sy*20,21,3,1)
   }
  }
 }
 // The public gardens open onto corner shops, with a clear walk
 // to the signal islands. Keep the trading frontage out of the garden.
 for(const {x,road,sign} of wards)for(const y of junctions)for(const sy of [-1,1]){
  const a=sy>0?Math.PI:0
  for(const side of [-1,1]){
   const bx=road+side*(side===sign?23:33)
   const by=y+sy*25
   for(const offset of [0,6,13]){
    const cx=bx+side*offset
    if(Math.abs(cx-x)<17)continue
    if(!building(cx,by,14,8,sy<0?9:7,side===sign?11:6,a))continue
    pave(cx,by-sy*7,15,5,1)
    for(const dx of [-5.4,5.4]){
     place(cx+dx,by-sy*5.6,35,a,.7)
     plant(cx+dx,by-sy*9,10,5.7)
    }
    break
   }
  }
  const end=x+sign*23
  if(building(end,y+sy*23,21,10,sy<0?10:8,11,a)){
   pave(end,y+sy*15,24,5,2)
   for(let k=-1;k<=1;k++)place(end+6*k,y+sy*15,k===0?7:35,a,.88)
  }
  pave(x,y+sy*13.5,3,5,1)
 }
 // Street walls. Breaks between blocks lead to the gardens and interior courts.
 for(const {x,road,sign} of wards){
  for(let y=860,i=0;y<3155;y+=46,i++){
   if(junctions.some(c=>Math.abs(y-c)<43))continue
   for(const side of [-1,1]){
    const bx=x+side*(side===-sign?24:25)
    const a=side>0?Q:-Q
    const mode=(i+(sign<0?2:0)+(side>0?1:0))%5
    const h=[10,13,8,15,11][mode]
    const style=[9,10,8,10,9][mode]
    if(mode===2){
     building(bx,y-9,15,11,6,6,a)
     building(bx,y+9,16,11,9,8,a)
    }else{
     building(bx,y,mode===3?32:29,12,h,style,a)
    }
    pave(bx+side*8,y,3,35,0)
    // Small wings leave a passage into the shared courtyard.
    if(mode===1||mode===4){
     building(x+side*40,y+13,15,9,7,mode===1?8:6,Math.PI)
    }
   }
  }
  // Corner shops, schools and civic buildings define the main crossings.
  // Their setbacks leave the pedestrian approaches visible from the street.
  for(const [j,y] of junctions.entries()){
   for(const sy of [-1,1]){
    const a=sy>0?Math.PI:0
    building(road-sign*39,y+sy*41,24,13,sy>0?8:6,j===2?7:5,a)
    building(x+sign*19,y+sy*43,27,13,10+j, j===1?10:9,a)
    building(x-sign*26,y+sy*42,20,12,8,8,a)
    pave(road-sign*39,y+sy*30,24,5,1)
    pave(x+sign*19,y+sy*32,27,5,1)
   }
  }
 }
 // Street furniture follows the completed buildings and paths.
 for(const {x,road,sign} of wards){
  for(let y=850,i=0;y<3170;y+=7.3,i++){
   if(junctions.some(c=>Math.abs(y-c)<12))continue
   for(const side of [-1,1]){
    plant(x+side*7.5,y,(i%4===0?10:18),5.4+i%3*.55)
    if(i%3===0)put(x+side*3.9,y,33,side>0?Q:-Q)
   }
   if(i%4===0)put(road-sign*12,y,31,Q)
   if(i%4===1)plant(road-sign*15,y,10,6.2)
  }
  for(const y of junctions)for(const sy of [-1,1]){
   for(const dx of [-9,9])for(const dy of [18,25,32])plant(x+dx,y+sy*dy,18,6.2)
   put(x-5,y+sy*24,33,Q)
   put(x+5,y+sy*24,33,-Q)
   put(road-sign*33,y+sy*29,0,sy>0?Math.PI:0)
   put(road-sign*45,y+sy*29,35,sy>0?Math.PI:0)
   put(x+sign*19,y+sy*30,7)
  }
  // Trees and benches at the smaller interior garden courts.
  for(let y=860,i=0;y<3155;y+=46,i++){
   if(junctions.some(c=>Math.abs(y-c)<43))continue
   for(const side of [-1,1]){
    for(const dy of [-13,-5,4,13])plant(x+side*15.5,y+dy, i%3===0?10:18,5.6)
    put(x+side*15.5,y,33,side>0?Q:-Q)
    if(i%3===0)put(x+side*34,y-16,35,Q)
   }
  }
 }
}
