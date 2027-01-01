// Render battlefield data for the deployment preview.
function traceMap(m){
 const el=document.getElementById('plot')
 if(!el)return
 const ctx=el.getContext('2d'),side=el.width,mid=side/2
 const t=atob(m.terrain),h=atob(m.height),n=Math.sqrt(t.length)
 const paper=document.createElement('canvas')
 paper.width=paper.height=n
 const ink=paper.getContext('2d'),raw=ink.createImageData(n,n)
 let seed=577
 const random=()=>((seed=seed*16807%2147483647)/2147483647)
 for(let i=0;i<t.length;i++){
  const x=i%n,y=Math.floor(i/n),kind=t.charCodeAt(i)
  const prev=i-Math.sign(x),above=i-n*Math.sign(y)
  const height=h.charCodeAt(i),contour=height>>2
  const outline=(h.charCodeAt(prev)>>2)!==contour||(h.charCodeAt(above)>>2)!==contour
  const border=t[prev]!==t[i]||t[above]!==t[i]
  let v=[13,112,25,43,34,0,170][kind]
  if(kind===2)v+=random()>.7?38:0
  if(kind===3)v+=random()>.66?26:-14
  if(kind===5)v=border?110:0
  else if(kind===0||kind===4)v+=outline?20:0
  if(border&&kind===3)v+=17
  v=(v+random()*8)*1.22
  const rgb=kind===1?[125,161,165]:kind===2?[173-v*.5,182-v*.38,135-v*.42]:kind===3?[215-v*.68,200-v*.78,172-v*.85]:kind===5?[115,98,74]:[237-v*.69,224-v*.74,190-v*.65]
  raw.data.set([...rgb,255],i*4)
 }
 ink.putImageData(raw,0,0)
 ctx.save()
 ctx.translate(mid,mid)
 const w=side
 ctx.imageSmoothingEnabled=n>240
 ctx.drawImage(paper,-w/2,-w/2,w,w)
 ctx.lineWidth=1
 for(let j=-4;j<=4;j++){
  let a=Math.round(j*w/10)+.5
  ctx.strokeStyle='rgba(66,68,58,.25)'
  ctx.beginPath();ctx.moveTo(-w/2,a);ctx.lineTo(w/2,a);ctx.moveTo(a,-w/2);ctx.lineTo(a,w/2);ctx.stroke()
 }
 ctx.restore()
}
function pins(m){
 return m.points.map(([x,y,o],i)=>{
   const at=v=>v+'%'
   return '<span class="point '+(o===0?'own':o===1?'foe':'neutral')+'" style="left:'+at(x)+';top:'+at(y)+'"><b>'+String.fromCharCode(i+65)+'</b></span>'
 }).join('')
}
