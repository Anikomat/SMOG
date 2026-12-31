'use strict'
// Two sides of the garden avenue. Shop fronts address the east-west street,
// while the public buildings sit around quieter, planted internal courts.
module.exports=function({x,y,house,row,plot,prop,tree,park}){
 const north=y===1200, east=x===1600
 const front=north?56:24, facing=north?0:180
 const curb=north?66:14, walk=north?62:18
 plot(40,40,56,56,1)
 // Continuous shop pavement and a planted strip facing the avenue.
 row(40,front,48,4,facing,8,12)
 plot(40,walk,54,3.5,2)
 park(40,curb,17,0,east?3:1)
 for(const u of [15,21,32,48,59,65]){
  plot(u,walk,1.7,1.7,4)
  tree(u,walk,east?11:9)
 }
 if(north&&!east){
  // Outpatient clinic and a small public garden.
  plot(27,28,27,18,0)
  house(27,28,23,10,5,5)
  park(26,39,9,0,2)
  plot(54,31,25,30,4)
  plot(54,31,2,27,2)
  plot(54,34,23,2,2)
  for(const u of [45,63])for(const v of [20,27,40])tree(u,v,11)
  for(const u of [48,60])prop(u,36,7)
  prop(38,44,3); prop(54,34,17); prop(40,25,11)
  plot(40,47,50,3,2)
 }else if(north&&east){
  // Bookshop and neighbourhood cinema share a paved entrance court.
  plot(24,28,18,19,2)
  house(24,28,14,9,5,7)
  plot(51,28,29,21,0)
  house(51,27,24,12,7,8)
  plot(40,41,52,9,2)
  for(const u of [17,24,56,63])prop(u,42,4)
  for(const u of [32,48])prop(u,43,7)
  park(39,48,12,0,4)
  prop(26,40,16); prop(29,40,16); prop(52,41,18); prop(39,43,10); prop(43,43,10)
  // Film posters stand beside the foyer doors, leaving the centre approach open.
  prop(45,35.4,21,0,-12); prop(57,35.4,21,0,12)
 }else if(!east){
  // Residential garden with a small neighbourhood shop on its edge.
  plot(40,47,52,35,4)
  plot(40,43,49,2.5,2)
  plot(39,52,2.5,29,2)
  house(25,56,15,9,9,9)
  house(55,55,17,10,10,10)
  house(24,36,13,7,5,6)
  plot(24,40,16,2,2)
  for(const u of [17,33,47,64])tree(u,48,12)
  for(const u of [18,34,46,63])tree(u,65,9)
  prop(36,53,7);prop(44,53,7)
  // A paved sitting place at the crossing of the garden paths.
  plot(39,56,4,4,2)
  prop(39,56,17)
  park(53,37,8,0,5)
 }else{
  // Library garden, with a separate parking court and a reading terrace.
  plot(40,51,52,27,4)
  plot(39,47,32,19,0)
  house(39,47,27,12,6,4,180)
  plot(39,57,32,5,2)
  plot(39,62,3,9,2)
  for(const u of [27,35,44,52])prop(u,57,7)
  for(const u of [17,63])for(const v of [42,51,61])tree(u,v,15)
  park(40,35,17,0,6)
  prop(19,36,16); prop(61,35,16); prop(40,60,18)
 }
}
