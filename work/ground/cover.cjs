'use strict'
// Lightweight companion to groundChart. The same painter supplies both
// projections. Never infer paving or water from a palette colour in the fog.
// R: bridge cut-out, woods, open ground, hardstand. G: signed bank distance,
// 12 codes per terrain unit. The GPU stores only these two channels.
module.exports=function groundCoverMap(){
 const n=Math.min(3200,N*2),step=N/n
 const canvas=surface(n,n),ctx=canvas.getContext('2d'),out=ctx.createImageData(n,n)
 const lut=new Uint32Array(n)
 for(let i=0;i<n;i++)lut[i]=Math.round(((i+.5)*step+off)*Q)
 const pixels=out.data
 for(let j=0,k=0;j<n;j++){
  const y=(j+.5)*step,a=river(y),w=waterWidth(y),row=lut[j]*S
  const spans=bridges.filter(b=>Math.abs(b.y-y)<4.2)
  for(let i=0;i<n;i++,k+=4){
   const x=(i+.5)*step,t=land[row+lut[i]]
   const d=w>0?Math.abs(x-a)-w:32
   pixels[k]=t===3?255:t===2?48:128
   for(const b of spans)if(Math.abs(x-b.x)<20)pixels[k]=0
   pixels[k+1]=128+12*d
   pixels[k+3]=255
  }
 }
 ctx.putImageData(out,0,0)
 return canvas.toDataURL('image/png').split(',')[1]
}
