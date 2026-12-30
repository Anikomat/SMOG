const [size,id,style,water,mask,revision]=window.settings;
amphib=amphib.map((_,k)=>!!(mask&(1<<k)));
prepare(size,id,style===4?0:style,style===4,!!water);
const grid=[],elevation=[],point=p=>[p.x,p.y];
for(let y=4;y<N;y+=8)for(let x=4;x<N;x+=8){grid.push(tileAt(P(x,y)));elevation.push(round(isoZ*height(x,y)))}
const map={extent:N,seed,grid,elevation,generator:{version:2,style,water,mask,size,id},bases:bases.map(point),amphib:amphib.map((_,i)=>canSwim(i)),entries:[0,1].map(s=>buildEntries(s).map(point)),points:objectives.map(o=>[o.x,o.y,o.home??-1]),landscape:buildingsForGame(false),battlefield:true};
streetPlan({district:map.landscape,points:map.points,entries:map.entries,bases:map.bases});
const tile=600,count=Math.min(16,Math.round(N/100)),scale=count*tile/N;
let sequence=0;
function send(data) {
 const request=new XMLHttpRequest();
 request.open('POST',String(sequence++),false);
 request.send(data);
 if(request.status!==200)throw new Error('Map output failed')
}
const putJson=data=>send(JSON.stringify(data));
const putImage=img=>{
 const encoded=img.substring(img.indexOf(',')+1);
 if(Uint8Array.fromBase64)return send(Uint8Array.fromBase64(encoded));
 const bytes=atob(encoded),array=new Uint8Array(bytes.length);
 for(let i=0;i<bytes.length;i++)array[i]=bytes.charCodeAt(i);
 send(array)
};
const putPixels=data=>{const canvas=surface(N+1,N+1);canvas.getContext('2d').putImageData(new ImageData(data,N+1,N+1),0,0);putImage(canvas.toDataURL())};
const profile=groundChart(roads,parcels,N);
profile.mask=groundCoverMap();
putJson(map);putJson({extent:N,scale,tile,surface_build:revision,ground:profile});putJson({extent:N,count,tile,scale,surface_build:revision});
const heightsRGBA=new Uint8ClampedArray(4*(N+1)*(N+1));
for(let y=0;y<=N;y++)for(let x=0;x<=N;x++){
 const a=(x+off)*Q,b=(y+off)*Q,i=Math.floor(a),j=Math.floor(b),k=j*S+i;
 const z=lerp(lerp(zbuf[k],zbuf[k+1],a-i),lerp(zbuf[k+S],zbuf[k+S+1],a-i),b-j);
 const h=Math.max(0,Math.round(z*isoZ*64)),p=4*(y*(N+1)+x);
 heightsRGBA[p]=h>>8;heightsRGBA[p+1]=h&255;heightsRGBA[p+3]=255;
}
putPixels(heightsRGBA);
for(const a of compute(heightsRGBA,N+1,map.grid))putPixels(a);
setupSoil(tile);
putImage(window.diskSoil(.625,0,0,true));
putImage(window.diskSoil(Math.min(2,3200/N),0,0,true));
for(let j=0;j<count;j++)for(let i=0;i<count;i++)putImage(window.diskSoil(scale,i,j,false));
document.body.textContent='';