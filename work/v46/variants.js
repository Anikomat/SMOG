// Local dimensions intentionally exaggerate diagnostic features at map scale.
// Hull length, beam, road wheels per track (zero for wheeled), turret width, tube end.
const silhouettes=[
 null,[8.6,4.6,6,2.9,5.55,2.95],[10.5,5.75,6,4.84,8.12,3.32],
 [6.5,3.6,0,1.53,3.68,3.73],[10,5,6,5.55,7.25,8.15],[10.8,4.3,0],
 null,null,[10.5,4.35,0,2.05,3.9,3.25],[9.3,4.8,6,3.85,6.2,3.03],
 [10,5.32,5,4.2,7.7,3.13],[10.35,5.95,6,5.28,8.55,3.45],
 [8.75,4.4,6,3.6,3.45,3.1],[9.6,4.65,6,3.64,6.49,3.15],
 [10.2,4.25,7,4.45,6.85,6.4],[12.6,4.85,7,0,8.1,8.25],
 [8.75,4.12,6],[10.15,4.1,0]
];
const portraitCache=new Map();
function modelCard(m){
 if(portraitCache.has(m))return portraitCache.get(m);
 const old=c,projection=ortho,zoomBefore=sx,buf=surface(120,68),k=catalog[m].k;
 try{
  c=surface(160,160).getContext('2d',{willReadFrequently:true});ortho=false;sx=6;
  c.lineCap='square';c.lineJoin='miter';
  const angle=-.25;
  const u={m,k,g:{s:0},yaw:angle,aim:angle,fired:-1,travel:0,motion:0};
  // Find the silhouette once, then rasterize at native card resolution.
  c.translate(80,90);c.scale(5,5);
  if(k)vehicle(u,1);else footSquad(u,1,false);
  const pixels=c.getImageData(0,0,160,160).data;
  let x0=160,y0=160,x1=0,y1=0;
  for(let i=0;i<25600;i++)if(pixels[i*4+3]>36){
   const x=i%160,y=i/160|0;
   x0=Math.min(x0,x);x1=Math.max(x1,x+1);y0=Math.min(y0,y);y1=Math.max(y1,y+1)
  }
  const scale=5*Math.min(112/(x1-x0),60/(y1-y0));
  c=buf.getContext('2d');c.lineCap='square';c.lineJoin='miter';
  c.translate(60-(x0+x1-160)*scale/10,34-(y0+y1-180)*scale/10);c.scale(scale,scale);
  if(k)vehicle(u,1);else footSquad(u,1,false);
  harden(c,120,68)
 }finally{c=old;ortho=projection;sx=zoomBefore}
 const html='<img class="modelArt" alt="'+catalog[m].name+'" src="'+buf.toDataURL()+'">';
 portraitCache.set(m,html);return html
}
