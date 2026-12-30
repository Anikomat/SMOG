// World data and art always come from the same generation pass. Coordinates
// are source-map metres/10. A building is stored at its footprint centre.
function landscape(winter) {
 const rows=[],clamp=(x,l,h)=>Math.max(l,Math.min(h,x));
 const f=x=>Math.round(x*100)/100;
 const layers=[0,0,0,0,0],occupied=new Set(),crowns=new Map();
 const coarse=(x,y)=>Math.floor(x/8)+Math.floor(y/8)*(N/8);
 let state=seed^0x27187521;
 const rand=()=>((state=(Math.imul(state,1664525)+1013904223)|0)>>>0)/4294967296;
 const add=(x,y,kind,style,w,d,h)=>{
  if(!(x>=0&&x<N&&y>=0&&y<N))return;
  rows.push([f(x),f(y),kind,style,f(w),f(d),f(h)]);layers[kind]++;
  if(kind===0)crowns.set(coarse(x,y),1+(crowns.get(coarse(x,y))||0));
  if(kind===1)occupied.add(coarse(x,y));
 };
 const thick=trees.length>0.026*N*N,spots=new Set();
 for(const t of trees){
  if(land[I(t.x,t.y)]===5)continue;
  if(thick){
   // Custom forest maps can contain a dozen overlapping crowns per square.
   // Preserve full trees first, one stem per 3.2-source-unit patch.
   const spot=Math.floor(t.x/3.2)+Math.floor(t.y/3.2)*2048;
   if(spots.has(spot)||(crowns.get(coarse(t.x,t.y))||0)>=5)continue;
   spots.add(spot);
  }
  add(t.x,t.y,0,Math.floor(t.t*28),t.h*.56,t.h*.56,t.h);
 }
 for(const b of buildings){
  const x=b.x+b.w*.5,y=b.y+b.d*.5;
  const v=b.t<.17?0:b.t<.32?1:b.t<.48?2:b.t<.585?3:b.t<.685?4:b.t<.75?5:b.t<.92?6:b.t<.966?7:8;
  add(x,y,1,3*v+Math.floor(rand()*3),b.w,b.d,b.z);
 }
 for(const b of bridges)add(b.x,b.y,2,0,48,9,3);
 // Saplings and shrubs break up the old hard tile edges. A forest cell
 // retains its forest floor even when the canopy has burned away.
 for(let y=4;y<N;y+=8)for(let x=4;x<N;x+=8){
  const k=coarse(x,y),t=land[I(x,y)];
  if(t===2){
   const n=2+Math.floor(rand()*4)-(crowns.get(k)||0);
   for(let i=0;i<n;i++){
    const a=x+6.5*(rand()-.5),b=y+6.5*(rand()-.5),h=3.6+rand()*4.9;
    if(land[I(a,b)]===2||i===0)add(a,b,0,Math.floor(rand()*28),h*.56,h*.56,h);
   }
  }else if(t===4&&rand()<.38){
   // Old hills consumed four draws. Keep the same tree and yard positions
   // for existing map seeds without creating any freestanding boulders.
   for(let i=0;i<4;i++)rand();
  }
 }
 // Service yards, storage tanks, garden walls and lineside power poles.
 // Keep a consistent gap from the carriageway and from houses.
 for(const b of buildings){
  let x=b.x+b.w+2.9,y=b.y+b.d*.55,key=coarse(x,y);
  if(occupied.has(key)||land[I(x,y)]===1||land[I(x,y)]===5||rand()<.23)continue;
  const v=b.t>.75?(rand()<.55?0:1):b.t<.17?2:(rand()<.36?3:4);
  add(x,y,3,v,3.3,3.3,[4.5,6.2,2.2,3.6,1.3][v]);occupied.add(key);
 }
 for(const r of roads){
  if(!r.main)continue;
  let next=13+rand()*16;
  for(let i=1;i<r.a.length;i++){
   const [x,y]=r.a[i-1],[a,b]=r.a[i];
   const l=Math.hypot(a-x,b-y);if(l<.001)continue;
   while(next<l){
    const u=x+(next*(a-x)-(b-y)*6.5)/l,v=y+(next*(b-y)+(a-x)*6.5)/l;
    const k=coarse(u,v);
    if(!occupied.has(k)&&(land[I(u,v)]===0||land[I(u,v)]===3)){
     add(u,v,3,5,1,1,4.9+rand()*.5);occupied.add(k);
    }
    next+=24+rand()*8;
   }
   next-=l;
  }
 }
 return {version:1,extent:N,seed,climate:winter?'continental':'temperate',counts:layers,objects:rows}
}

// Keep the original sandbox painter intact. Remove only the free-standing
// props, their silhouettes and shadows. Ground scars and road cut-outs belong
// to the raster. The dynamic bridge mesh covers the missing deck.
function painter(source,cold){
 const expect=(a,b)=>{if(!source.includes(a))throw Error('Unknown map painter '+a);source=source.replace(a,b)};
 expect('scatter(g,X,Y,L/scale,scale);','');
 expect('let paths=[new Path2D()',`g.save();
 if(spans.length){
  g.beginPath();g.rect(x-5,y-5,w+10,w+10);
  for(let [u,v] of spans){
   if(abs(u-x-w/2)>w/2+48||abs(v-y-w/2)>w/2+48)continue;
   g.save();g.translate(u,v);g.rotate(ortho?0:Math.atan(.5));let half=ortho?20:21;
   g.rect(-half,-4.2,half*2,8.4);g.restore()
  }
  g.clip('evenodd')
 }
 let paths=[new Path2D()`);
 expect('for(let [u,v] of spans){\n if(abs(u-x-w/2)>w/2+50','g.restore();return;\n for(let [u,v] of spans){\n if(abs(u-x-w/2)>w/2+50');
 // More variety in the soil, broken rock faces, sandy silt in the shallows,
 // tufts between rows, mineral seams in the snow, and subtle road wear.
 expect('pixels[k]=r+shade;',`if(d<0){
   let silt=sat(1+d/19+fog*.24);
   r+=silt*4+7;gc-=silt*9;b-=silt*37+21;
   shade+=detail*(rippleNoise(x,y,clump)-.5)*9;
  }else{
   let strata=noise(x*.21+.61*y+z*.1,y*.77-z*.52);
   let stone=sat((abs(dx)+abs(dy)-.11)*3.3+max(0,z-10)*.13);
   let scree=sat((strata*1.6+fine*.48-.9)*2.6);
   let fracture=abs((abs(z*.31+x*.017+fine*.07+strata*.08)%1)-.44);
   shade+=stone*(scree*16-10+(fracture<.048?-21:fracture<.09?8:0)+grains*11);
   if(${!cold}){
    let dry=sat((fog*.67+clump*.3+fine*.21-.58)*2.6)*sat(d*.33);
    r+=dry*7;gc-=dry*10+3;b+=dry*4+3;
    if(t===2){
     const slash=noise(x*.91-y*.35,y*.84+x*.43);
     r+=10+9*slash;gc+=4;b-=1;
     if(detail>.1)shade+=detail*(slash<.23?-12:slash>.78&&grains>.08?17:0);
    }
   }else{
    shade+=detail*(noise(x*.73-y*.3,y*2.4)*8-4+(grains>.465&&fog>.51?17:0));
   }
  }
  pixels[k]=r+shade;`.replace('rippleNoise(x,y,clump)','noise(x*.93,y*2.9+clump)'));
 expect("if(m===2)stroke(m,.33",`if(scale>1.5){
   stroke(m,d-.95,m?'#d3c89412':'#49362224',[.55,1.13,1.75,2.4]);
   if(m===1)stroke(m,.13,'#27293069',[1.54,1.1,.82,3.4]);
  }
  if(m===2)stroke(m,.33`);
 return source
}
module.exports=async function(page,cold,save,map={},config={}){
 const raw=await page.evaluate(landscape,cold);
 const {parameters}=require('../architecture/bake.cjs');
 if(map.map_id==='freight')require('../ingame/freight.cjs').props(raw);
 const data=await page.evaluate(require('../architecture/plan.cjs'),{district:raw,...parameters(map,config)});
 save(data);
 const src=painter(await page.evaluate(()=>materialPainter.toString()),cold);
 await page.addScriptTag({content:'materialPainter=('+src+');'});
};
module.exports.raw=landscape;
