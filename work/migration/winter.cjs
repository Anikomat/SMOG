// Standalone RandMap terrain -> the original Godot demo's terrain painter.
// Coordinates here are the skirmish file's local diamond coordinates, before height.
const fs=require('fs'),path=require('path');
const areas={
  basin:{size:16,box:[0,1.5,238,120],points:[[114,10],[142,31],[110,57],[131,77],[125,109.5],[46,34],[73,93.5],[193,26],[190,89]],entries:[[13.5,70.5,119],[18.5,72,121]]},
  west:{size:8,box:[9,25,106,53],points:[[67,32],[52,40],[63,51],[49,59],[58,71],[27,38],[25,63],[95,43],[90,66]]},
  lake:{size:8,box:[108,51,124,62],points:[[160,59],[174,69],[147,81],[181,93],[165,103],[132,67],[129,98],[206,63],[205,95]]}
};
function install({src,area}){
 const [left,top,w,h]=area.box;
 N=area.size*100; W=N*1.24;off=N*.12;S=N===800?2060:2480;Q=S/W;
 seed=190382;biome=3;classic=false;noBridge=true;
 const random=rng(seed);
 noiseData=Float32Array.from({length:65536},()=>random());
 zbuf=new Float32Array(S*S);land=new Uint8Array(S*S);street=new Uint8Array(S*S);
 roads=[];towns=[];trees=[];buildings=[];bridges=[];parcels=[];
 const coord=(u,v)=>[(u-left)*N/w,(v-top)*N/h];
 const xy=(a,b)=>coord(a-b+120,(a+b-134)/2);
 const kinds=new Uint16Array(256*256),levels=new Uint8Array(256*256).fill(4);
 const roadNodes=new Set(),lakeRows=new Map();
 for(const [a,b,u,v,t,s,z] of src.tiles){
   const id=b*256+a;
   levels[id]=z;kinds[id]=t;
   if((t===293||t===294||t===777)&&s===1||t===296&&[1,3,4,5,7].includes(s)||t>=768&&t<=770)roadNodes.add(id);
   if(t>=314&&t<=326){
    const row=lakeRows.get(v)||[Infinity,-Infinity];
    row[0]=Math.min(row[0],u-1);row[1]=Math.max(row[1],u+1);lakeRows.set(v,row);
   }
 }
 const lakeBounds=y=>{
    const v=top+y*h/N,f=Math.floor(2*v)/2;
    let lo=0,hi=0,sum=0;
    for(let k=-2;k<=3;k++){
      const j=f+k*.5,p=lakeRows.get(j),a=Math.max(0,1.35-Math.abs(j-v));
      if(p&&a){lo+=p[0]*a;hi+=p[1]*a;sum+=a}
    }
    if(!sum)return [0,0];
    const taper=Math.min(1,sum/2.8);
    return [((lo+hi)/sum*.5-left)*N/w,(hi-lo)/sum*.5*N/w*taper];
 };
 river=y=>lakeBounds(y)[0];waterWidth=y=>lakeBounds(y)[1];
 const near=(x,y)=>x>=-off*.7&&x<=N+off*.7&&y>=-off*.7&&y<=N+off*.7;
 // Trace the center subtiles of paved strips and join the 3 x 3 junctions.
 for(const stride of [1,256]){
  for(const id of roadNodes){
   if(roadNodes.has(id-stride))continue;
   let last=id;
   while(roadNodes.has(last+stride))last+=stride;
   if(last===id)continue;
   const pts=[];
   for(let j=id;j<=last;j+=stride){
    const p=xy(j%256,Math.floor(j/256));
    if(near(...p))pts.push(p);
   }
   if(pts.length>=2)road(stride===1?2:1,pts[0],pts.at(-1));
  }
 }
 for(let j=0,k=0;j<S;j++){
   const y=j/Q-off,v=top+y*h/N,[bank,span]=lakeBounds(y);
   for(let i=0;i<S;i++,k++){
    const x=i/Q-off,u=left+x*w/N;
    const a=Math.min(254,Math.max(1,v+7+u*.5)),b=Math.min(254,Math.max(1,v+127-u*.5));
    const ix=Math.floor(a),iy=Math.floor(b),n=ix+256*iy,fx=a-ix,fy=b-iy;
    const t=kinds[Math.round(a)+256*Math.round(b)];
    const z=lerp(lerp(levels[n],levels[n+1],fx),lerp(levels[n+256],levels[n+257],fx),fy);
    const shore=span?Math.abs(x-bank)-span:200;
    zbuf[k]=Math.max(0,z-3)*3.05*Math.min(1,Math.max(0,shore/20));
    if(shore<0)land[k]=5;
    else if((t>=293&&t<=300)||(t>=768&&t<=777)||(t>=385&&t<=433))land[k]=1;
    else if(t>=734&&t<=764)land[k]=3;
    else if(t>=45&&t<=127)land[k]=4;
   }
 }
 // Soften the block edges of the source heights before the slope limiter.
 // Simulation, depth, and all LODs share this same surface.
 const tmp=new Float32Array(S*S);
 for(const radius of [1,2]){
  const step=Math.max(1,Math.round(radius*Q));
  tmp.set(zbuf);
  for(let k=step*S;k<tmp.length-step*S;k++)
   zbuf[k]=tmp[k]*.5+(tmp[k-step]+tmp[k+step]+tmp[k-S*step]+tmp[k+S*step])*.125;
 }
 limitRelief();
 function patch(x,y,r,t){
  for(let j=Math.floor(-Q*r);j<=Q*r;j++)for(let i=Math.floor(-Q*r);i<=Q*r;i++){
   const k=I(x,y)+j*S+i;
   if(i*i+j*j<Q*Q*r*r&&land[k]!==5&&land[k]!==1)land[k]=t;
  }
 }
 for(const [u,v] of src.towns){
   const [x,y]=coord(u,v);
   if(!near(x,y))continue;
   patch(x,y,9,3);
   const count=1+Math.floor(random()*3);
   for(let k=0;k<count;k++){
    const X=x+(k%2)*8.2-3.5,Y=y+Math.floor(k/2)*7.8-2;
    if(land[I(X,Y)]===1||land[I(X,Y)]===5)continue;
    buildings.push({x:X,y:Y,w:4.5+random()*3,d:3.8+random()*2,z:3.6+random()*4.6,t:random()});
   }
 }
 for(const [u,v] of src.trees){
   const [x,y]=coord(u,v);
   if(!near(x,y))continue;
   patch(x,y,7,2);
   for(let k=0;k<6;k++){
    const X=x+(random()-.5)*14,Y=y+(random()-.5)*14;
    if(land[I(X,Y)]===2)trees.push({x:X,y:Y,h:5.1+random()*5.9,t:random()});
   }
 }
 const grid=[],elevation=[];
 for(let y=4;y<N;y+=8)for(let x=4;x<N;x+=8){
   grid.push(land[I(x,y)]);elevation.push(Math.round(isoZ*height(x,y)));
 }
 const points=area.points.map(([u,v],i)=>[...coord(u,v),i<5?-1:i<7?0:1]);
 const entries=[0,1].map(team=>(area.entries?area.entries[team].map(y=>coord(0,y)[1]):[.16*N,.49*N,.84*N]).map(y=>[team*N,Math.max(70,Math.min(N-70,y))]));
 const bases=entries.map((a,i)=>[i?N*.90:N*.10,a[1][1]]);
 return {extent:N,seed,grid,elevation,points,bases,entries,amphib:[false,false,false,false,false,false],
  scenery:{roads:roads.length,trees:trees.length,houses:buildings.length},sourceStarts:src.starts.map(p=>coord(...p)).filter(([x,y])=>x>=0&&y>=0&&x<=N&&y<=N)};
}
module.exports=async(page,region)=>{
 const area=areas[region];
 if(!area)throw Error('Unknown winter scenario: '+region);
 const src=JSON.parse(fs.readFileSync(path.join(__dirname,'snow_data.json'),'utf8'));
 const map=await page.evaluate(install,{src,area});
 // Keep the archival HTML and its summer palette unchanged.
 const read=f=>fs.readFileSync(path.join(__dirname,'../v46',f),'utf8');
 const original=read('materials.js').replace('/*PIXEL_TERRAIN*/',()=>read('scenery.txt'));
 const snow=original
  .replace('let colors=new Uint32Array',`for(const hex of '435363 52687a 62798b 71889b 8097a6 91a6b2 a1b6c5 aec3d0 b6ccd7 c1d5e2 cbdde8 d3e3ec dbeaf0 e3edf1 eaf4f7 f7faf8 213c46 31525a 476873 5c7780'.split(' '))pigments.push([0,2,4].map(i=>parseInt(hex.slice(i,i+2),16)));
let colors=new Uint32Array`)
  .replace('let pixel=(x,y,k,len',`pal=['#162934','#213c46','#31525a','#476873','#adc6d4','#e3edf1'];
let pixel=(x,y,k,len`)
  .replace('function terrain(', 'const paving=q=>q===3?32:q===1?41:q===2?40:0;\nfunction terrain(')
  .replace('pixels[k]=r+shade;',`if(d>=0){
   const slope=abs(dx)+abs(dy);
   const rock=sat((slope-.07)*2.1+(fog-.5)*.33);
   const coverId=n+floor((fog-.5)*11*Q)+S*floor((clump-.5)*6*Q);
   const pad=max(1,floor(3*Q)),vpad=pad*S;
   const dirt=(paving(land[coverId])*2+paving(land[coverId+pad])+paving(land[coverId-pad])+paving(land[coverId+vpad])+paving(land[coverId-vpad]))/6;
   const base=201-dirt-rock*64;
   const drift=noise(x*.071+y*.029,y*.31+fog*1.4);
   const ice=base+(clump-.5)*20+(fog-.5)*26+Math.min(11,z*.66);
   const cut=(dx*.78+dy*.46);
   shade=shade*.55+cut*77+(drift-.5)*16;
   shade+=rock*(31*(fine-.5)+11*sin(z*3+clump*6)+8*grains);
   if(d<4)shade+=Math.max(0,1-d*.25)*22;
   r=ice-9;gc=ice+10;b=ice+22;
  }else{r+=22;gc+=12;b-=8}
  pixels[k]=r+shade;`)
  .replace('groundCover(g,X,Y,L/scale,scale);','')
  .replace('verge(g,X,Y,L/scale,scale);','')
  .replace("stroke(m,d+1.5,'#54452d')","stroke(m,d+1.5,'#879ba4')")
  .replace("m?'#c9b58d'","m?'#c1d5e2'")
  .replace("if(t<.17){roof='#403e36';lit='#928972'}else if(t>.46){roof='#36475f';lit='#8b9ea4'}","if(t>.18){roof='#8196aa';lit='#e3edf1'}");
 await page.addScriptTag({content:'materialPainter = ('+snow.trim()+');'});
 return map;
};
