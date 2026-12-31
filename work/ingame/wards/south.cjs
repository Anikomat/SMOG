'use strict'

// The southern quarters alternate perimeter housing, garden courts and civic
// frontages. Coordinates are local to each street block.
module.exports = function south({x,y,house,row,park,mall,tree,prop,plot}) {
  if (x===1920 && y===2480) {
    mall(40,40,1)
    return
  }
  const c=x===1920?37:x===2000?43:40
  const ix=Math.round((x-1840)/80), iy=Math.round((y-2240)/80)
  const type=(ix*3+iy*5+Math.floor(iy/3))%7
  const v=(ix+iy*2)%4
  const north=(n=3)=>row(c,19,44,n,180,9,10)
  const southRow=(n=3)=>row(c,61,44,n,0,9,10)
  const west=(style=9)=>house(c-19,40,24,8,10,style,90)
  const east=(style=10)=>house(c+19,40,24,8,10,style,-90)
  const lawn=(u,v,w,d)=>plot(u,v,w,d,4)
  const walk=(u,v,w,d)=>plot(u,v,w,d,1)
  const bench=(u,v,a=0)=>prop(u,v,7,0,a)
  const planter=(u,v,a=0)=>prop(u,v,4,0,a)
  // Courtyard walks and their planted edges are laid out together.
  function garden(mode) {
    lawn(c,40,27,29)
    // Recess play courts into the larger grass plots. Leave the crossing
    // path, tree roots and the benches at the edge of each play area free.
    if(mode!==2){
      const dx=mode===0?5:2
      plot(c+dx,34,5.5,6,2)
      plot(c+dx,46,5.5,6,2)
      prop(c+dx,33.6,22)
      prop(c+dx,45.1,23)
      prop(c+dx+3.6,34,7,0,90)
      prop(c+dx+3.6,46,7,0,90)
    }
    if(mode===0) {
      walk(c,40,3.2,29); walk(c,40,27,2.6)
      prop(c,40,v%2?17:18)
      for(const s of [-1,1]) for(const dy of [-9,9]) {
        tree(c+s*9.7,40+dy,9+v)
        bench(c+s*5.5,40+dy,s===1?-90:90)
      }
      for(const s of [-1,1]) { planter(c+s*8,40-2.7); planter(c+s*8,40+2.7) }
    } else if(mode===1) {
      walk(c,40,27,3.2); walk(c-5,40,2.4,29)
      for(const dy of [-9,0,9]) {
        tree(c+8,40+dy,10+v%3)
        tree(c-10,40+dy,9+v%3)
      }
      for(const dy of [-5,5]) { bench(c-2.5,40+dy,90); planter(c-2.5,40+dy*.5,90) }
    } else {
      walk(c,40,4,29); walk(c,35,27,2.4); walk(c,45,27,2.4)
      for(const s of [-1,1]) {
        tree(c+s*9,30.5,11+v); tree(c+s*9,49.5,11+v)
        bench(c+s*6,38,0); bench(c+s*6,42,180)
        planter(c+s*11,40,90)
      }
    }
  }
  if(type===0 || type===4) {
    north(type===0?3:4); southRow(type===0?3:4)
    west(); east(); garden(type===0?0:2)
  } else if(type===1) {
    north(4); southRow(3); west(10)
    // An open east entrance and a row of resident parking.
    garden(1)
    park(c+19,31,7,90,v)
    prop(c+20,49,2,v,90)
  } else if(type===2) {
    north(3); southRow(4); east(9)
    // Clinic frontage on the western side of the court.
    house(c-19,40,22,8,7,5,90)
    lawn(c,40,25,28); walk(c,40,4,28); walk(c,43,25,3)
    for(const s of [-1,1]) {
      tree(c+s*8,30,9+v); tree(c+s*8,50,9+v)
      bench(c+s*5.5,43,0); planter(c+s*8,37,0)
    }
  } else if(type===3) {
    north(3); west(9); east(10)
    // A small market replaces the southern residential frontage.
    house(c-8,61,25,9,7,4,0)
    house(c+15,61,16,9,7,6,0)
    garden(2)
    for(const dx of [-17,-12,-7]) prop(c+dx,54,1,0)
    prop(c+19,54,9,v)
  } else if(type===5) {
    north(3); southRow(4); east(10)
    house(c-19,40,24,8,8,8,90)
    // Cinema court with a paved forecourt and short parking rows.
    walk(c,40,27,29); plot(c-7,40,10,24,2)
    for(const dy of [-9,9]) {
      lawn(c+7,40+dy,9,5); tree(c+7,40+dy,10+v)
      bench(c+2,40+dy,90)
    }
    for(const dy of [-4,4]) park(c+8,40+dy,6,0,v)
    prop(c-8,40,16); prop(c-5,36,18); planter(c-12,35,90); planter(c-12,45,90)
  } else {
    // Broken perimeter around a quieter planted residential square.
    row(c-11,19,22,2,180,9,10)
    house(c+12,19,19,9,9,10,180)
    southRow(3); west(9)
    garden(0)
    house(c+19,39,20,8,10,10,-90)
    park(c+19,53,6,0,v)
  }
  // Street furniture stays in the sidewalk strip beyond the buildings.
  for(const dx of [-17,17]) {
    planter(c+dx,25.2,0)
    if(type!==3) planter(c+dx,54.8,0)
  }
  // A hedge and bicycle racks along the shaded facade.
  for(const dx of [-13,13]) {
    lawn(c+dx,11.9,14,2.2)
    for(const off of [-4.7,0,4.7]) prop(c+dx+off,11.9,12)
    prop(c+dx,14,15)
  }
  prop(c-22,25.5,2,v,90)
  if(type===1 || type===4) prop(c+22,54,8,v,90)
  if(type===6) prop(c-22,54,3,v,90)
}
