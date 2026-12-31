'use strict'
// Southern Moscow. One arc-second Skadi HGT, SRTM data courtesy of the
// U.S. Geological Survey via Mapzen Terrain Tiles. Only the adapted mesh
// is shipped. Cache the original in the ignored developer directory.
const fs=require('node:fs'),path=require('node:path'),zlib=require('node:zlib')
const source='https://elevation-tiles-prod.s3.amazonaws.com/skadi/N55/N55E037.hgt.gz'
function dem(){
 const file=path.join(__dirname,'local/dem/N55E037.hgt.gz')
 fs.mkdirSync(path.dirname(file),{recursive:true})
 if(!fs.existsSync(file)){
  const bytes=require('node:child_process').execFileSync('curl',['--fail','--silent','--show-error','--location','--retry','2',source],{maxBuffer:16*1024*1024})
  fs.writeFileSync(file,bytes)
 }
 const raw=fs.readFileSync(file)
 if(require('node:crypto').createHash('sha256').update(raw).digest('hex')!=='63c6093906e5a4a40f113b1c31fb3d3acb7734abae0034f03f7e7d70d8688aba')throw Error('Unexpected DEM, verify N55E037 before rebuilding')
 const data=zlib.gunzipSync(raw)
 const read=(i,j)=>data.readInt16BE(2*(i+3601*j))
 return (x,y)=>{
  const a=3600*(.634+(x-2000)*2.5/62950),b=3600*(.340+(y-2000)*2.5/111340)
  const i=Math.floor(a),j=Math.floor(b),u=a-i,v=b-j
  return (1-v)*((1-u)*read(i,j)+u*read(i+1,j))+v*((1-u)*read(i,j+1)+u*read(i+1,j+1))
 }
}
const limit=(v,m)=>Math.min(m,Math.max(0,v))
const smooth=t=>(t=limit(t,1),t*t*(3-2*t))
module.exports=function relief(output,axis,half,crossings,buildings){
 const n=500,at=(i,j)=>limit(i,n-1)+limit(j,n-1)*n
 const sample=dem()
 let a=Float32Array.from(output,(_,k)=>sample(4+8*(k%n),4+8*Math.floor(k/n)))
 // Remove high-frequency rooftop and canopy echoes before grading roads.
 // Two separable 9-sample boxes give a triangular 340 m filter.
 function blur(step,r){
  const next=new Float32Array(a.length)
  for(let k=0;k<a.length;k++){
   let sum=0
   for(let d=-r;d<=r;d++)sum+=a[at(k%n+(step?0:d),Math.floor(k/n)+(step?d:0))]
   next[k]=sum/(2*r+1)
  }
  a=next
 }
 for(let t=0;t<2;t++){blur(0,4);blur(1,4)}
 let low=Infinity,high=-Infinity
 for(let j=0;j<n;j++)for(let i=0;i<n;i++){
  const k=at(i,j),x=i*8+4,y=j*8+4
  low=Math.min(low,a[k]);high=Math.max(high,a[k])
  const shore=Math.abs(x-axis(y))-half(y)
  const bridge=Math.min(...crossings.map(h=>Math.abs(y-h)))
  // Original five crossings stay playable. Ease into a fixed quay
  // at deck level on both banks, and a zero-height reflecting surface.
  const land=Math.max(3,(a[k]-115)/2.5)
  const cut=smooth((shore-20)/(100+85*(1-smooth(bridge/80))))
  const quay=smooth(shore/10)*2
  const plaza=smooth(Math.max(Math.abs(x-2000)-151,Math.abs(y-2000)-240)/90)
  a[k]=(quay+(land-quay)*cut)*plaza+(1-plaza)*19
 }
 // Level the footprint plus one bilinear support cell. Blend neighbouring
 // pads in a single accumulation so the result does not depend on lot order.
 const weights=new Float32Array(a.length),pads=new Float32Array(a.length)
 for(const [x,y,w,h,angle] of buildings){
  const c=Math.cos(angle),s=Math.sin(angle),r=Math.hypot(w,h)/2+24
  const z=Math.round(a[at(Math.floor(x/8),Math.floor(y/8))])
  for(let j=Math.max(0,Math.floor((y-r)/8));j<Math.min(n,(y+r)/8);j++)
   for(let i=Math.max(0,Math.floor((x-r)/8));i<Math.min(n,(x+r)/8);i++){
    const dx=i*8+4-x,dy=j*8+4-y
    const d=Math.max(Math.abs(dx*c+dy*s)-w/2,Math.abs(dy*c-dx*s)-h/2)
    const q=1-smooth((d-8)/13),k=at(i,j)
    pads[k]+=z*q;weights[k]+=q
   }
 }
 for(let k=0;k<a.length;k++){
  const t=weights[k]
  if(t)a[k]+=(pads[k]/t-a[k])*Math.min(1,t)
  output[k]=Math.round(a[k])
 }
 // Limit each gradient, including the classic inverse-projection path.
 for(let pass=0;pass<2;pass++)for(let k=0;k<a.length;k++){
  const p=pass?a.length-1-k:k,i=p%n,j=Math.floor(p/n),s=pass?1:-1
  output[p]=Math.min(output[p],2+output[at(i+s,j)],2+output[at(i,j+s)])
 }
 console.log('Skadi filtered metres',low.toFixed(1),high.toFixed(1),'adapted levels',new Set(output).size)
}
