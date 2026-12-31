'use strict'

// The stadium approach, retail streets and the delivery quarter.
module.exports = function east({x,y,house,row,park,mall,tree,prop,plot}) {
  const paving=(u,v,w,d)=>plot(u,v,w,d,1)
  const brick=(u,v,w,d)=>plot(u,v,w,d,2)
  const asphalt=(u,v,w,d)=>plot(u,v,w,d,3)
  const lawn=(u,v,w,d)=>plot(u,v,w,d,4)
  const seat=(u,v,a=0)=>prop(u,v,7,0,a)
  const planter=(u,v,a=0)=>prop(u,v,4,0,a)
  const bollard=(u,v)=>prop(u,v,5)
  function avenue(u,v,n,vertical=false) {
    for(let i=0;i<n;i++) {
      const a=(i-(n-1)/2)*4.3
      const xx=u+(vertical?0:a), yy=v+(vertical?a:0)
      lawn(xx,yy,vertical?1.8:3.1,vertical?3.1:1.8)
      tree(xx,yy,9+i%3)
    }
  }
  // Planted islands with seats facing the pedestrian route.
  function transitGarden(u,v,side) {
    lawn(u,v,3.2,17)
    for(const dy of [-5.8,0,5.8]) tree(u,v+dy,10)
    for(const dy of [-5.5,0,5.5]) {
      seat(u+side*2.6,v+dy,side>0?-90:90)
      planter(u-side*2.2,v+dy,90)
    }
  }
  const key=`${x},${y}`
  if(key==='2160,2000') {
    // Picture house and its broad entrance steps.
    brick(40,43,53,43)
    house(39,29,32,14,9,8)
    paving(39,42,35,11)
    for(let i=0;i<3;i++) paving(39,36.8+i*.8,25,.45)
    for(const u of [24,30,48,54]) planter(u,46)
    prop(39,43,8); seat(29,41); seat(49,41)
    row(40,61,44,3,0,8,11)
    avenue(40,54.5,7)
  } else if(key==='2240,2000') {
    // Metro square. A clear axial walk connects the entrance and shop fronts.
    row(40,25,48,4,180,8,10)
    brick(40,43,53,25); paving(40,43,15,26)
    transitGarden(24,43,1); transitGarden(56,43,-1)
    prop(40,41,13)
    prop(34,38,15); prop(46,38,15)
    prop(32,48,8,0,90); prop(48,48,19,0,90)
    prop(19,34,9,1); prop(61,34,9,1)
    for(const u of [34,37,43,46]) bollard(u,53.8)
    for(const u of [21,25,29,51,55,59]) planter(u,54)
    house(40,62,28,9,7,6)
    prop(20,60,8); prop(60,60,19)
  } else if(key==='2320,2000') {
    // Interchange: parking and bus stops face a planted pedestrian concourse.
    asphalt(40,32,53,18); paving(40,45,53,16)
    park(40,31,24,0,2)
    prop(40,41,13)
    for(const u of [22,58]) {
      lawn(u,41,4,8)
      for(const v of [38.5,43.5]) tree(u,v,10)
      seat(u+(u<40?3.2:-3.2),41,90)
    }
    for(const u of [26,54]) {
      prop(u,48,6); prop(u+(u<40?2.6:-2.6),48,14)
    }
    prop(33,42,15); prop(47,42,15)
    prop(31,47,8); prop(49,47,19)
    for(const u of [21,25,29,51,55,59]) planter(u,52)
    for(const u of [34,37,43,46]) bollard(u,52)
    row(40,59,48,4,0,9,12)
    prop(17,30,2); prop(63,30,14)
  } else if(key==='2160,2080') {
    // Large supermarket with a planted entrance and delivery apron.
    asphalt(40,39,55,57)
    house(40,27,36,20,6,15)
    paving(40,39,40,5); brick(40,39,8,5)
    for(const u of [23,29,51,57]) planter(u,40)
    for(const u of [36,38,42,44]) bollard(u,41)
    for(const v of [46,53,60]) { park(28,v,10,0,v); park(52,v,10,0,v+1) }
    for(const u of [36,44])prop(u,54,1)
    prop(61,64,2); prop(22,40,11)
    for(const v of [46,53,60]) { lawn(64,v,2,4); tree(64,v,10) }
    prop(19,23,3); prop(61,24,3)
  } else if(key==='2240,2080') {
    // Two shopping arcades facing a brick pedestrian passage.
    row(40,19,46,4,180,8,10)
    row(40,61,46,4,0,8,10)
    house(20,40,24,9,7,7,-90)
    house(60,40,24,9,7,6,90)
    brick(40,40,27,30); paving(40,40,5,30)
    for(const v of [30,39,48]) {
      prop(30,v,1); prop(50,v,1,1,180)
    }
    for(const v of [27,53]) { planter(35,v); planter(45,v); bollard(40,v) }
  } else if(key==='2320,2080') {
    // Delivery court behind a wholesale row, with marked loading bays.
    row(40,19,48,4,180,8,9)
    asphalt(40,41,53,31)
    house(27,40,22,11,6,7,90)
    house(53,40,22,11,6,6,-90)
    for(const v of [30,37,44,51]) {
      paving(40,v,5,.24); prop(40,v+2,3)
    }
    row(40,61,46,3,0,8,10)
    park(40,55,16,0,4); prop(17,53,2); prop(63,53,2)
  } else if(key==='2160,2160') {
    mall(40,40,2)
  } else if(key==='2240,2160') {
    // Leisure complex with a cinema, open terraces and a food street.
    house(38,21,32,13,9,8)
    brick(38,39,37,19); paving(38,39,9,19)
    for(const u of [23,29,47,53]) { prop(u,35,9); seat(u,45) }
    row(40,61,46,3,0,9,10)
    for(const u of [24,29,47,52])prop(u,40,10)
    avenue(40,52,7); prop(61,38,8); prop(17,38,8)
  } else if(key==='2320,2160') {
    // Logistics offices and a service yard with a separate public frontage.
    asphalt(40,37,51,39)
    house(40,25,38,13,7,4)
    paving(40,34,40,4)
    for(const u of [24,32,48,56]) park(u,42,5,90,u)
    for(const u of [24,32,48,56]) { paving(u,49,4,.3); prop(u,51,3) }
    row(40,61,46,4,0,8,10)
    prop(18,53,2); prop(62,53,2); planter(40,53)
  } else if(key==='2160,2240') {
    // Shopping centre and its landscaped pedestrian entrance.
    mall(40,40,1)
  } else if(key==='2160,2320') {
    // Long retail street framing a small planted square.
    row(40,19,48,4,180,9,12)
    house(20,40,25,9,10,10,-90)
    house(60,40,25,9,9,9,90)
    lawn(40,40,25,24); paving(40,40,4,24); paving(40,40,25,3)
    for(const u of [31,49]) for(const v of [32,48]) tree(u,v,10)
    for(const u of [35,45]) { seat(u,36); planter(u,44) }
    row(40,61,48,4,0,9,11)
    prop(17,53,8); prop(63,53,8)
  }
}
