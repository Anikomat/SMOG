'use strict';
// Hand-authored freight district for SMOG. All distances here are in source
// grid units. The same banks, pavement and structure footprints feed all views.
// Run node work/migration/art.cjs --freight godot/assets/freight --with-3d
function construct(){
 N=800;W=N*1.24;off=N*.12;S=2060;Q=S/W;
 seed=621891;biome=0;classic=false;noBridge=false;
 const random=rng(seed);
 noiseData=Float32Array.from({length:65536},()=>random());
 zbuf=new Float32Array(S*S);land=new Uint8Array(S*S);street=new Uint8Array(S*S);
 roads=[];towns=[];trees=[];buildings=[];bridges=[];parcels=[];
 // A reservoir supplies the plant upstream. The widest section has a small
 // container quay. Downstream the canal dwindles to a shallow floodplain.
 const knots=[[90,594,0],[114,595,8],[143,603,16],[196,605,13],[243,600,9],
  [282,594,15],[307,590,24],[332,583,19],[361,582,23],[378,568,12],
  [389,571,10],[402,576,19],[420,576,16],[442,572,15],[461,567,17],
  [479,561,8],[509,556,6],[552,571,11],[641,543,16],[670,546,9],[691,558,0]];
 const bank=y=>{
  let i=1;while(i<knots.length-1&&y>knots[i][0])i++;
  const [j,a,b]=knots[i-1],[k,c,d]=knots[i],t=clamp((y-j)/(k-j),0,1);
  const w=clamp((Math.abs(y-420)-13)/12,0,1),fade=clamp(Math.min(y-90,691-y)/17,0,1);
  return [lerp(a,c,t)+w*(1.4*Math.sin(y*.127)+1.1*Math.cos(y*.311)),
          Math.max(0,lerp(b,d,t)+w*fade*(1.1*Math.sin(y*.33)+.6*Math.sin(y*.94)))];
 };
 river=y=>bank(y)[0];waterWidth=y=>bank(y)[1];
 bridges=[{x:576,y:420}];
 const rect=(x,y,w,h,t)=>{
  let r=I(x+w,y+h),l=I(x,y);
  for(let j=Math.floor(l/S);j<=Math.floor(r/S);j++)land.fill(t,j*S+l%S,j*S+r%S+1)
 };
 const oval=(x,y,a,b,t)=>{
  for(let i=-b;i<=b;i+=.4){
   let width=a*Math.sqrt(Math.max(0,1-i*i/b/b))*(.94+random()*.09);
   rect(x-width,y+i,width*2,.45,t)
  }
 };
 const ridge=(x,y,cx,cy,w,h)=>Math.max(0,1-((x-cx)/w)**2-((y-cy)/h)**2)**2;
 for(let j=0,k=0;j<S;j++){
  let y=j/Q-off,[axis,span]=bank(y);
  for(let i=0;i<S;i++,k++){
   let x=i/Q-off;
   let coast=span?Math.abs(x-axis)-span:200;
   let plains=1.55+Math.sin(x*.023+y*.017)*.35+Math.sin(y*.039-x*.013)*.27;
   let high=12*ridge(x,y,236,101,194,98)+13*ridge(x,y,440,137,114,106)+14*ridge(x,y,698,119,112,76)
    +8*ridge(x,y,83,550,92,87)+15*ridge(x,y,255,653,174,99)+11*ridge(x,y,461,707,114,85)
    +9*ridge(x,y,700,568,81,101)+4.8*ridge(x,y,241,519,67,49)+3*ridge(x,y,469,286,67,49);
   let terrace=clamp(Math.abs(y-376)/160-.65,0,1);
   zbuf[k]=Math.max(0,(lerp(1.6,plains,terrace)+high)*clamp(coast/16,0,1));
   if(high>7)land[k]=4;
  }
 }
 limitRelief();
 // Evergreen belts and tree lines flank the paved central strip.
 for(const e of [[56,135,63,55],[142,206,106,37],[246,70,64,42],[260,164,66,27],
  [450,97,87,45],[505,199,53,23],[686,138,64,31],[769,101,38,61],
  [52,516,65,38],[145,487,37,41],[185,582,41,74],[279,575,64,29],
  [315,691,85,35],[528,555,21,51],[492,741,81,31],[671,537,75,31],
  [644,638,45,68],[765,681,39,45],[74,719,78,51],[428,487,45,21],
  [488,322,27,15],[379,172,44,19],[185,250,29,14]])oval(...e,2);
 for(let i=0;i<170;i++){
  let x=8+random()*784,y=8+random()*784;
  if(y<246||y>503)oval(x,y,4+random()*16,3+random()*11,2);
 }
 // Wind-blown and patchy wood margins. Warp the stand masks, never roads,
 // water or footprints. Break up the edges before placing individual trunks.
 const stands=land.slice();
 for(let j=1;j<S-1;j++){
  const y=j/Q-off,dy=Math.sin(y*.083)*5.7+Math.sin(y*.33)*1.4;
  for(let i=1,k=j*S+1;i<S-1;i++,k++){
   const x=i/Q-off;
   const ox=dy+Math.sin(y*.031+x*.119)*5+Math.sin(y*.45-x*.77)*1.7;
   const oy=Math.cos(x*.075)*7+Math.sin(x*.41)*2+Math.cos(x*.111-y*.093)*5;
   if(stands[I(x+ox,y+oy)]===2)land[k]=2;
   else if(stands[k]===2)land[k]=zbuf[k]>9?4:0
  }
 }
 for(const lot of [[25,294,116,90],[151,328,90,66],[249,276,34,92],[249,370,68,34],
  [319,343,55,72],[365,302,42,45],[375,381,40,31],[427,312,55,39],[463,343,44,66],
  [413,408,61,19],[522,312,31,36],[169,437,51,23],[345,462,49,17],
  [621,265,79,122],[701,251,73,128],[651,229,94,22],[353,516,48,45],
  [251,119,43,22],[458,613,54,33],[689,590,59,38]])rect(...lot,3);
 // The long public avenue and the single destructible east bridge.
 road(2,[-8,392],[49,398],[158,412],[270,423],[393,438],[499,451],[516,448],[528,428],[539,420],[614,420],[639,424],[662,423],[772,365],[812,344]);
 road(2,[-8,286],[30,288],[168,309],[251,317],[284,315],[301,306],[353,237],[402,174],[421,135],[423,57],[403,-10]);
 road(2,[599,421],[618,394],[620,321],[621,242],[637,214],[636,137],[632,73],[649,-5]);
 // Factory access, switchbacks and signed bypasses to the north and south.
 road(1,[0,200],[64,211],[167,184],[238,184],[279,170],[358,170],[402,174],[463,194],[526,175],[546,123],[563,78],[617,74],[677,87],[718,154],[747,210],[804,205]);
 road(1,[0,582],[69,592],[97,617],[118,669],[168,710],[223,720],[293,708],[376,742],[439,741],[505,705],[579,710],[642,716],[731,706],[785,645],[804,580]);
 road(1,[16,395],[24,306],[31,289],[112,300],[143,303],[140,378],[136,409]);
 road(1,[84,299],[81,345],[78,401]);road(1,[25,344],[79,345],[139,350]);
 road(1,[147,411],[150,354],[157,330],[168,309]);
 road(1,[214,418],[219,343],[243,319],[251,237],[279,170]);
 road(1,[255,421],[263,378],[274,319],[272,277],[253,239]);
 road(1,[284,315],[313,311],[320,328],[306,420],[270,468],[224,496],[197,533],[175,562],[147,599],[119,668]);
 road(1,[300,303],[326,298],[342,287],[350,266],[370,251],[388,253],[400,266],[407,292],[424,310],[462,308],[486,300],[490,326],[481,338],[454,345],[450,369],[463,379],[462,390],[438,400],[430,442]);
 road(1,[342,287],[343,327],[352,343],[364,348],[393,340],[411,321],[417,303],[432,270],[420,226],[402,174]);
 road(1,[381,252],[383,281],[390,293],[420,305],[370,321],[344,323]);road(0,[383,318],[388,339],[395,367],[366,383],[344,388]);
 road(1,[496,450],[509,412],[524,369],[528,313],[536,265],[561,268]);road(0,[517,361],[544,373],[550,377]);
 road(1,[645,422],[665,389],[695,389],[699,356],[702,287],[702,249],[724,235],[792,236],[803,220]);
 road(1,[621,268],[756,271],[770,282],[765,357],[705,389],[682,382],[648,372],[619,373]);
 road(1,[390,438],[383,514],[381,549],[357,584],[362,660],[376,742]);road(0,[349,518],[381,521],[407,536]);
 road(1,[486,743],[504,694],[490,651],[479,617],[480,569],[488,514],[497,449]);
 road(1,[80,402],[74,435],[47,465],[29,501],[24,577],[69,592]);road(0,[42,467],[57,480],[95,490],[133,523],[184,555]);
 road(1,[805,582],[748,572],[721,502],[697,451],[662,423]);road(0,[745,571],[684,625],[639,717]);
 road(0,[198,534],[237,553],[321,544],[357,584]);road(0,[364,659],[443,668],[490,651]);
 road(0,[622,241],[671,212],[747,210]);road(0,[632,73],[713,68],[783,140]);
 for(const r of roads){
  const rad=[1.55,2.45,3.75][r.main];
  for(let p=1;p<r.a.length;p++){
   const [x,y]=r.a[p-1],[xx,yy]=r.a[p],length=Math.ceil(Math.hypot(xx-x,yy-y)*2.2);
   for(let i=0;i<=length;i++){
    const a=lerp(x,xx,i/length),b=lerp(y,yy,i/length);
    rect(a-rad,b-rad,2*rad,2*rad,1)
   }
  }
 }
 // We place the real bridge ribbon exactly on a coarse routing cell row.
 for(let j=0;j<S;j++){
  const y=j/Q-off,[x,w]=bank(y);
  if(w>0)land.fill(5,I(x-w,y),I(x+w,y)+1)
 }
 rect(553,415.5,46,9,6);
 // Keeping larger sheds as separate wings leaves passable access yards.
 const shed=(x,y,w,d,z,t=.84)=>{
   buildings.push({x:x-w/2,y:y-d/2,w,d,z,t})
 };
 for(const spec of [
 [55,306,14,9,6],[112,320,25,11,7,.96],[110,365,12,25,7],[169,365,13,26,8],
 [201,339,27,16,9,.94],[179,392,13,8,5,.46],[233,379,10,8,5,.31],
 [265,293,11,18,7],[266,348,11,23,6,.96],[285,393,13,11,5,.55],
 [338,367,17,31,9,.94],[337,398,18,20,9,.94],[358,356,9,12,6,.6],
 [410,278,12,14,6,.38],[371,292,13,19,7,.49],[362,308,8,8,5,.32],
 [445,326,18,10,7,.82],[437,354,15,13,8,.82],[478,356,11,14,7,.94],
 [484,391,13,9,5,.37],[411,412,21,9,6,.86],[455,416,13,10,5,.22],
 [536,326,7,13,3,.72],[544,310,10,8,5,.65],
 [182,449,11,10,5,.22],[202,444,8,9,4,.32],[347,459,26,10,8,.87],
 [369,532,10,11,5,.29],[365,548,15,10,6,.38],[396,553,9,13,5,.52],[397,537,9,10,5,.32],
 [662,244,28,13,6,.96],[684,238,10,10,5,.84],[733,245,23,9,6,.95],
 [639,289,10,11,4,.36],[670,306,18,32,10,.93],[670,346,18,32,10,.93],
 [717,295,12,25,7,.95],[742,296,13,25,7,.78],[716,334,13,24,7,.95],[741,335,13,24,7,.78],
 [644,356,12,10,6,.34],[677,400,11,8,3,.52],
 [259,132,11,9,5,.31],[277,128,9,9,6,.49],[503,632,10,13,6,.53],
 [473,626,9,7,5,.27],[705,611,10,9,5,.34],[731,614,13,10,5,.51]
 ])shed(...spec);
 for(let i=0;i<26500;i++){
   const x=random()*N,y=random()*N;
   if(land[I(x,y)]!==2)continue;
   trees.push({x,y,h:4.4+random()*6.3,t:random()})
 }
 const grid=[],elevation=[];
 for(let y=4;y<N;y+=8)for(let x=4;x<N;x+=8){
   grid.push(land[I(x,y)]);
   elevation.push(Math.round(isoZ*height(x,y)))
 }
 const entries=[[0,200],[0,392],[0,582]].map(([x,y])=>[x,y]);
 const points=[[416,153,-1],[366,335,-1],[322,417,-1],[519,440,-1],[382,538,-1],
   [127,328,0],[193,514,0],[695,314,1],[671,467,1]];
 return {map_id:'freight',extent:N,seed,grid,elevation,points,bases:[[73,397],[736,389]],
  entries:[entries,[[800,205],[800,349],[800,582]]],amphib:[false,false,false,false,false,false],
  scenery:{roads:roads.length,trees:trees.length,houses:buildings.length,bridges:bridges.length}};
}

// The painter and close-up ballast shader share these centre lines.
const rails=[
 [[-3,382],[98,396],[213,405],[323,415],[403,425],[487,437],[501,422],[506,399],[493,386]],
 [[-4,377],[98,391],[213,400],[323,410],[404,420],[475,430],[485,421]],
 [[126,395],[202,387],[250,389],[287,406]],
 [[237,402],[253,381],[283,371],[287,329],[284,307],[273,275]],
 [[795,326],[786,308],[778,270],[763,244],[759,210],[725,168],[693,153],[674,132],[674,90],[654,12]],
 [[782,290],[747,260],[731,256],[646,255]]
];

// Distinct concrete pads, steel tracks, yard markings, silty water and cool
// asphalt. Extend the game's own palette without changing the other maps.
async function install(page){
 const m=await page.evaluate(construct);
 let source=await page.evaluate(()=>materialPainter.toString());
 for(const [a,b] of [
  ['let colors=new Uint32Array',`for(const hex of '38404a 484e55 5c646c 73787a 919491 adb2b0 9b987f b1a58a 92c6cc 65a5b3 4c838d 346974 29525e'.split(' '))pigments.push([0,2,4].map(i=>parseInt(hex.slice(i,i+2),16)));
let colors=new Uint32Array`],
  ['pixels[k]=r+shade;',`if(d<0){
     const shoal=sat(1+d/17);
     r=32+shoal*41+fog*14;gc=87+shoal*71+clump*11;b=101+shoal*77+clump*12;
     shade+=detail*noise(x*.75,y*2.3)*9;
    }else if(t===3||t===1){
     const paving=t===3;
     const joint=min(abs(x%5),abs(y%4)),stripe=abs(x%5-1.2);
     const value=(paving?117:78)+clump*13+fog*12;
     r=value-5;gc=value-1;b=value+2;
     shade=.29*shade+(grain-1)*.44+(joint<.15&&paving?-19:0);
     if(paving&&(y%28<.46||(y%28<5&&stripe<.18)))shade+=detail*41;
    }else{
     r=r*.75+14;gc=gc*.64+14;b=b*.70+31
    }
    pixels[k]=r+shade;`],
  ["stroke(m,d+1.5,'#54452d')","stroke(m,d+1.5,'#505154')"],
  ["m?'#c9b58d'","m?'#aea99a'"],
  ["stroke(m,3.65,'#5c5f62')","stroke(m,3.65,'#53575d')"],
  ['groundCover(g,X,Y,L/scale,scale);',`groundCover(g,X,Y,L/scale,scale);
   // Twin rails and three sidings with sleepered beds in the freight yard.
   g.save();g.lineCap='butt';g.lineJoin='round';
   function track(seq){
    const p=new Path2D();p.moveTo(...point(...seq[0]));
    for(let i=1;i<seq.length;i++)p.lineTo(...point(...seq[i]));
    for(const [size,color,dash] of [[3.2,'#53483b',[]],[3,'#847869',[.33,.51]],[1.76,'#b6b6ae',[]],[1.28,'#403d39',[]]]){
     g.strokeStyle=color;g.lineWidth=size;g.setLineDash(dash);g.stroke(p)
    }
   }
   for(const line of ${JSON.stringify(rails)})track(line);
   g.restore();`]
 ]){
  if(!source.includes(a))throw Error('Unknown map material '+a);
  source=source.replace(a,b)
 }
 await page.addScriptTag({content:'materialPainter=('+source+');'});
 return m;
}
function props(t){
 const add=(x,y,style,w,d,h)=>t.objects.push([x,y,3,style,w,d,h]);
 // Replace the generic suburban service clutter with named plant features.
 t.objects=t.objects.filter(o=>o[2]!==3||(o[3]===5&&o[1]<285));
 for(const x of [43,66])for(const y of [329,355])add(x,y,0,14,14,8);
 for(const x of [97,113])add(x,344,0,8.5,8.5,6.5);
 for(const x of [121,130])for(const y of [357,365,373,381])add(x,y,2,3.8,5,4);
 for(const x of [181,197,213,229])add(x,375,4,6,3,3);
 for(const x of [324,351,354,428,457])add(x,403,1,4,4,7);
 for(const y of [292,302,312,322,332,342,352])add(655,y,3,5,6,4);
 for(const y of [320,337,353])add(553,y,4,7,3,2);
 for(const x of [543,548])add(x,331,1,4.5,4.5,9);
 for(const x of [88,107,151,222,273,327,387,438,475])add(x,404+x*.115,5,1.7,1.7,6.5);
 t.counts[3]=t.objects.filter(o=>o[2]===3).length;
}
module.exports={install,props,rails};
