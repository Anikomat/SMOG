let N=1600,seed=74219,biome=0,classic=false,ortho=false;
let off,W,Q,S,zbuf,land,street,ground,board,miniGround,contourCache,heights;
let roads=[],towns=[],bridges=[],bases=[],hills=[],notes=[],trees=[],buildings=[],river,waterWidth;
let objectives=[],noBridge=false,head=0,mouth=0;
const keys=['A','B','C','D','E','F','G','H','I'],names=['松林桥','雾川镇','南岸渡'];
const I=(x,y)=>clamp(round((x+off)*Q),0,S-1)+clamp(round((y+off)*Q),0,S-1)*S;
const height=(x,y)=>zbuf[I(x,y)]||0;
const isoZ=1.28;
const project=p=>ortho?P(p.x,p.y):P(p.x-p.y,(p.x+p.y)*.5-isoZ*height(p.x,p.y));
const isBridge=(x,y)=>bridges.some(b=>abs(y-b.y)<5&&abs(x-b.x)<44);
const inRiver=(x,y)=>abs(x-river(y))<waterWidth(y)&&!isBridge(x,y);
function road(main,...a){roads.push({main,a})}
function generateLayout(){
 const random=rng(seed^0x6174),pick=(a,b)=>lerp(a,b,random()),jitter=v=>pick(-v,v);
 const cx=round(N/hx)*hx/2,cy=round(N/(2*hy))*hy;
 const span=round(N*pick(.235,.262)/hy)*hy,scale=Math.pow(N/1600,.46);
 const north=cy-span,south=cy+span,phase=pick(0,TAU);
 // Two open ends and a narrow waist. Keep the banks clear of the capture rings.
 const gap=Math.max(5,round(span*.26/hy))*hy;
 head=north+gap;mouth=south-gap;
 const length=cy-head;
 river=y=>{
  let t=(y-cy)/length;
  if(abs(t)>=1)return cx;
  return cx+clamp((abs(y-cy)-hy*2)/(length*.23))*sin(t*pi*2)*sin(t*pi)*(.014*N)*cos(t*6+phase)
 };
 waterWidth=y=>{
  let t=abs(y-cy)/length;
  if(t>=1)return 0;
  const shoulder=Math.exp(-(((t-.69)/.185)**2));
  const shore=1+.12*sin(y*.068+phase)+.07*cos(y*.135)+.045*sin(y*.29);
  let width=(12+N*.043*shoulder)*shore;
  if(noBridge)width*=sqrt(clamp((abs(y-cy)-hy*2)/(hy*2)));
  return width*sqrt(clamp((1-t)*9))
 };
 objectives=[north,cy,south].map((y,id)=>({id,x:cx,y,axis:cx,name:['松风隘',noBridge?'双湖镇':'石拱桥','禾谷原'][id]}));
 bridges=noBridge?[]:[{...objectives[1]}];
 let home=round(N*.39/hx)*hx;
 bases=[P(cx-home,cy),P(cx+home,cy)];
 const nearY=pick(.072,.093)*N,midX=N*pick(.19,.225),forkX=pick(.112,.137)*N;
 const ridgeY=pick(.115,.14)*N;
 // Plan the transport network once and reflect it about the central hex column.
 const corridors=[
  [2,[home+N*.2,cy],[home,cy],[midX*1.46,cy-16*scale],[midX,cy],[forkX,cy+13*scale],[70,cy],[0,cy]],
  [1,[home,cy],[home-N*.076,cy-nearY],[midX,north+nearY*.59],[forkX,north-14*scale],[60,north],[0,north]],
  [1,[home,cy],[home-N*.078,cy+nearY],[midX,south-nearY*.59],[forkX,south+18*scale],[64,south],[0,south]],
  [0,[home+N*.2,north-16],[home*.88,north-16],[midX,north+nearY*.59],[midX,cy],[midX,south-nearY*.59],[home*.84,south+N*.048],[home+N*.2,south]],
  [0,[home*.88,north-16],[home,cy],[home*.84,south+N*.048]],
  [0,[forkX,north-14*scale],[N*.09,north-N*.093],[N*.035,north-N*.104],[0,north-N*.088]],
  [0,[forkX,north-14*scale],[forkX*.92,head+hy],[forkX,cy+13*scale],[forkX*.94,mouth-hy],[forkX,south+18*scale]],
  [0,[forkX,south+18*scale],[N*.074,south+N*.094],[0,south+N*.09]],
  [0,[midX,south-nearY*.59],[N*.084,mouth+hy*2],[0,mouth+hy*2]],
  [0,[midX,north+nearY*.59],[N*.074,head-hy*2],[0,head-hy*2]],
  [0,[midX,cy],[N*.082,cy-40*scale],[48,cy-34*scale],[45,cy],[50,cy+36*scale],[N*.082,cy+42*scale],[midX,cy]]
 ];
 const villages=[[home,cy,31],[midX,cy,23],[62,cy,37],[forkX,north-14*scale,22],[midX,north+nearY*.59,17],[midX,south-nearY*.59,26],[forkX,south+18*scale,18],[N*.074,south+N*.094,14]];
 const ridges=[
  [.125,north-N*.052,.061,.043,33],[.275,cy-ridgeY,.066,.073,39],
  [.288,cy+ridgeY,.071,.058,29],[.073,cy-N*.072,.037,.042,15],
  [.24,north-N*.116,.094,.055,38],[.41,north,.063,.102,26],
  [.41,south,.072,.077,28],[.205,south+N*.142,.084,.046,18]
 ].map(([x,y,w,h,z])=>[(x+jitter(.009))*N,y+jitter(N*.013),w*N,h*N,z*pick(.84,1.15)*scale*(biome===2?.55:1)]);
 for(let side of [-1,1]){
  for(let [main,...a] of corridors)road(main,...a.map(([x,y])=>[cx+side*x,y]));
  for(let [x,y,r] of villages)towns.push([cx+side*x,y,r*scale]);
  for(let [x,y,w,h,z] of ridges)hills.push([cx+side*x,y,w,h,z])
 }
 towns.push([cx,north,17*scale],[cx,south,14*scale]);
 if(noBridge)towns.push([cx,cy,20*scale]);
}
function prepare(size,id,style,old,withoutBridge=false){
 noBridge=!old&&withoutBridge;
 classic=old;N=old?800:size*100;seed=old?3821:id;biome=old?0:style;
 off=N*.12;W=N+off*2;S=({800:2060,1600:2480,2400:2760,3200:3100,4000:3600})[N];Q=S/W;
 rand=rng(seed);noiseData=Float32Array.from({length:65536},()=>rand());
 roads=[];towns=[];hills=[];notes=[];trees=[];buildings=[];
 if(classic){originalLayout();objectives=bridges}else if(biome===3)plainsLayout();else generateLayout();
 const labels=['松  风  岭','北  岗','鹿鸣山','青石岭','白桦林','栖霞山','南屏山','石门岭'];
 for(let i=0;biome!==3&&i<Math.min(labels.length,hills.length);i++){
 let [x,y]=hills[classic?i:[0,1,2,4,8,9,10,12][i]];if(x>N*.05&&x<N*.95&&y>N*.05&&y<N*.95&&objectives.every(b=>D(b,P(x,y))>N*.13))notes.push([labels[i],x,y])
 }
 zbuf=new Float32Array(S*S);land=new Uint8Array(S*S);street=new Uint8Array(S*S);
 ground=surface(S,S);contourCache=board=heights=null;
 if(classic)alignBanks();
 landscape();initMesh();buildScenery();renderBoard()
}

// Sample every road between junctions and keep the same bank until an actual bridge span.
function alignBanks(){
 for(let r of roads){
 let first=r.a[0],start=r.a.find(v=>v[1]>=0&&v[1]<=N)||first,side=start[0]<river(start[1])?-1:1;
 function bankPoint(x,y){
 let rv=river(y),d=classic?0:Math.max(head-y,y-mouth,0);
 let safe=rv+side*Math.max(waterWidth(y)+11,side*(x-rv));
 return [lerp(safe,x,clamp((d-7)/19)),y]
 }
 let pts=[bankPoint(...first)];
 for(let j=1;j<r.a.length;j++){
 let [x,y]=r.a[j-1],[u,v]=r.a[j];
 let bridge=objectives.find(b=>y===v&&abs(y-b.y)<.1&&Math.min(x,u)<b.x-40&&Math.max(x,u)>b.x+40);
 if(bridge){pts.push([u,v]);side=u>bridge.x?1:-1;continue}
 let n=Math.ceil(Math.hypot(u-x,v-y)/7);
 for(let i=1;i<=n;i++){
 let X=lerp(x,u,i/n),Y=lerp(y,v,i/n),rv=river(Y);
 pts.push(bankPoint(X,Y))
 }}
 r.a=pts
 }}
function limitRelief(){
 // Keep terrain slopes below the projection fold, so clicks map to the visible cell.
 let dz=.33/Q;
 for(let i=S+1;i<zbuf.length;i++)zbuf[i]=Math.min(zbuf[i],zbuf[i-1]+dz,zbuf[i-S]+dz);
 for(let i=zbuf.length-S-2;i>=0;i--)zbuf[i]=Math.min(zbuf[i],zbuf[i+1]+dz,zbuf[i+S]+dz)
}


