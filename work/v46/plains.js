// Staggered salients and four rear junctions. The two sides rotate through 180 degrees.
function plainsLayout(){
 const cx=round(N/hx)*hx/2,cy=round(N/(2*hy))*hy;
 const gap=round(.195*N/hy)*hy,home=round(N*.395/hx)*hx;
 const random=rng(seed^91245),scale=Math.sqrt(N/1600);
 noBridge=true;bridges=[];head=cy-2*gap;mouth=cy+2*gap;
 bases=[P(cx-home,cy),P(cx+home,cy)];
 objectives=['北站','谷仓','十字镇','南岗','机场'].map((name,id)=>({id,name,axis:cx,x:cx+[-.104,.069,0,-.069,.104][id]*N,y:cy+(id-2)*gap}));
 const lakes=Array.from({length:4},(_,i)=>({y:cy+(i-1.5)*gap,w:N*(.037+random()*.02),h:gap*(.17+.08*random()),phase:random()*TAU}));
 river=()=>cx;
 waterWidth=y=>{
  const l=lakes[floor((y-head)/gap)];
  if(!l)return 0;
  const t=(y-l.y)/l.h;
  return abs(t)>=1?0:l.w*sqrt(1-t*t)*(1+.1*sin(t*6+l.phase)+.055*cos(t*11))
 };
 for(const b of objectives){
  const y=b.y,i=b.id;
  towns.push([b.x,y,(i===2?46:i%2?23:17)*scale]);
  const bend=(random()-.5)*gap*.32;
  for(const sign of [-1,1]){
   const pt=(d,v)=>[cx+sign*d*N,v];
   road(i%2?1:2,pt(.62,y+bend),pt(.395,y),pt(.255,y+bend),pt(.115,y),pt(.048,y),[cx,y]);
   towns.push([...pt(.255,y+bend),scale*(18+random()*15)],[...pt(.115,y),scale*(i%2?33:17)]);
   if(i!==2)road(1,pt(.395,y-Math.sign(i-2)*gap),pt(.255,y+bend));
   if(i<4){
    const mid=y+gap*.5;
    road(0,pt(.255,y+bend),pt(.17,mid),pt(.115,y+gap));
    road(0,pt(.115,y),pt(.10,mid),pt(.115,y+gap));
    road(0,pt(.395,y),pt(.42,mid),pt(.395,y+gap));
    const bypass=mid+(i%2?1:-1)*gap*.34;
    road(0,pt(.17,mid),pt(.085,bypass),[cx,bypass]);
    hills.push([...pt(.295,mid),.069*N,.043*N,(12+random()*10)*scale]);
    towns.push([...pt(.17,mid),16*scale])
   }
  }
 }
 for(const sign of [-1,1]){
  towns.push([cx+sign*home,cy,32*scale]);
  const owner=sign<0?0:1;
  for(const [index,depth,flank] of [[0,.265,1.38],[1,.214,-.73]]){
   const x=cx+sign*depth*N,y=cy+sign*flank*gap;
   const rear={id:objectives.length,axis:cx,x,y,home:owner,name:['北部货站','南部仓库','南部货站','北部仓库'][objectives.length-5]};
   objectives.push(rear);
   towns.push([x,y,(index?30:37)*scale]);
   const gate=[cx+sign*.17*N,cy+sign*(index?-.5:1.5)*gap];
   road(1,[cx+sign*home,cy],[cx+sign*.335*N,cy+sign*flank*gap*.72],[x,y],gate);
   road(0,[cx+sign*.255*N,cy+sign*(index?-1:2)*gap],[x,y],[cx+sign*.255*N,cy+sign*(index?0:1)*gap])
  }
  for(const v of [-1,1])road(0,[cx+sign*.255*N,cy+2*v*gap],[cx+sign*.15*N,cy+2.34*v*gap],[cx,cy+2.34*v*gap])
 }
 // Lakeside routes and a ring road around the central town on the 10 km field.
 if(N===4000){
  for(const sign of [-1,1]){
   const side=(d,v)=>[cx+sign*d*N,cy+v*gap];
   for(let k=-2;k<2;k++){
    const port=side(.081,k+.5);
    road(1,side(.048,k),port,side(.048,k+1));
    road(0,port,side(.10,k+.5),side(.17,k+.5));
    towns.push([...port,scale*(k===-1||k===0?18:13)]);
   }
   for(const v of [-1,1]){
    road(1,side(.048,0),side(.032,v*.15),side(0,v*.18));
    road(0,side(.032,v*.15),side(.081,v*.5));
   }
  }
 }
}
