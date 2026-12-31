'use strict'

// The northern commercial quarter. Shop fronts follow the east–west streets,
// with quieter courts and service passages behind the street walls.
module.exports = function north({x,y,house,row,park,mall,tree,prop,plot}) {
  const col = Math.round((x-1840)/80)
  const tier = Math.round((y-1200)/80)
  const plans = [
    [0,1,2,0], [3,0,4,1], [1,2,0,3], [0,4,5,2],
    [2,0,3,1], [4,1,0,5], [0,3,2,4]
  ]
  const plan = plans[tier][col]
  if (plan === 5 && col === 2 && tier === 3) {
    mall(40,40,1)
    return
  }

  const court = (u,v,w,d,green=false) => {
    plot(u,v,w,d,2)
    if (!green) return
    plot(u,v,w-3,d-3,4)
    for (const dx of [-1,1]) for (const dy of [-1,1])
      tree(u+dx*(w-6)/2,v+dy*(d-6)/2,9+(tier+col)%3)
    prop(u,v,7)
  }
  const frontage = () => {
    // A nearly unbroken line of shops on the south side of each parcel.
    plot(40,65,48,6,1)
    row(40,60,46,4,0,8,12)
    // Shop-side planting and a clear route between the doors and the kerb.
    for (const u of [19,32,48,61]) prop(u,65.5,4)
    if ((tier+col)%3===0) prop(25,66.4,20)
    else if ((tier+col)%3===1) prop(25,66.4,8)
    else prop(25,66.4,11)
    if ((tier+col)%2===0) {
      for (const u of [36,40,44]) prop(u,66.4,10)
    } else {
      for (const u of [37,43]) prop(u,66.4,10)
      prop(40,66.4,11)
    }
    prop(54,66.4,(tier+col)%3===1?20:11)
    // A second, orderly line at the curb, with gaps at the central approach.
    for (const u of [19,31,49,61]) prop(u,68.6,12)
    for (const u of [25,36,44,55]) prop(u,68.6,7)
  }
  if (plan === 0) {
    court(40,39,34,23,true)
    row(40,20,46,4,0,8,12)
    house(20,39,23,8,10,9,-90)
    house(60,39,23,8,12,10,90)
    frontage()
  } else if (plan === 1) {
    court(34,39,23,23,true)
    row(40,20,46,3,0,8,12)
    house(20,39,23,8,12,10,-90)
    row(59,39,24,2,90,10,10)
    frontage()
  } else if (plan === 2) {
    // Two smaller courts separated by a narrow residential wing.
    plot(40,39,44,28,2)
    row(40,20,46,4,0,8,10)
    house(40,39,23,8,10,9,90)
    plot(26,39,15,19,4); plot(54,39,15,19,4)
    for (const u of [23,29,51,57]) for (const v of [33,45]) tree(u,v,10)
    prop(26,39,7); prop(54,39,7)
    frontage()
  } else if (plan === 3) {
    // A cinema and paved forecourt occupy the western half of the block.
    plot(33,37,32,27,2)
    house(31,27,28,10,8,8,0)
    plot(31,40,27,13,1)
    for (const u of [20,25,37,42]) prop(u,44,4)
    prop(31,40,13); prop(25,40,7); prop(37,40,7)
    row(58,37,30,2,90,10,12)
    row(40,14,44,4,0,6,10)
    frontage()
  } else if (plan === 4) {
    // Public library or market with a planted square and short side wings.
    house(40,20,30,9,9,4,0)
    house(20,38,20,8,12,9,-90)
    house(60,38,20,8,10,10,90)
    court(40,39,25,22,true)
    frontage()
  } else {
    // Staggered courtyard with a clinic and a delivery lane on the east.
    row(32,20,30,2,0,8,10)
    house(57,22,13,10,7,5,0)
    house(20,39,23,8,12,10,-90)
    court(38,39,25,22,true)
    plot(60,41,7,24,3)
    park(60,40,4,90,tier)
    prop(60,49,3)
    frontage()
  }
}
