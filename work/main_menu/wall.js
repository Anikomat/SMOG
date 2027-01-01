// The scene is a stationary pinboard. Prints use unmodified archive files.
function material(cork){
 const c=document.createElement('canvas'),s=360
 c.width=c.height=s
 const ctx=c.getContext('2d')
 let seed=953
 const rnd=()=>((seed=seed*16807%2147483647)/2147483647)
 if(cork){
  ctx.fillStyle='#775237';ctx.fillRect(0,0,s,s)
  for(let j=0;j<22300;j++){
   const x=rnd()*s,y=rnd()*s,r=rnd()**2*3+.4
   ctx.fillStyle=['#b1956a','#cc9160','#a67e52','#5e3822','#3d2518','#925c33','#34170f'][j%7]
   ctx.globalAlpha=.2+rnd()*.56
   ctx.beginPath()
   for(let k=0;k<=6;k++){
    const a=k*Math.PI/3
    ctx.lineTo(x+Math.cos(a)*r*(rnd()+.5),y+Math.sin(a)*r*.9)
   }
   ctx.fill()
  }
 }
 const im=ctx.getImageData(0,0,s,s)
 for(let i=0;i<im.data.length;i+=4){
  let v=(rnd()+rnd()-1)*(cork?52:167)
  for(let k=0;k<3;k++)im.data[i+k]=(cork?im.data[i+k]:128)+v
  im.data[i+3]=255
 }
 ctx.putImageData(im,0,0)
 return 'url('+c.toDataURL()+')'
}
function hangBoard(){
 const wall=document.getElementById('still')
 tube.style.setProperty('--grain',material(false))
 wall.style.setProperty('--cork',material(true))
 const pin=(x,y,t='red')=>`<i class="tack ${t}" style="left:${x}px;top:${y}px"></i>`
 const photo=(file,caption,style)=>`<figure class="print ${style}"><img src="${photos[file]}" alt=""><figcaption>${caption}</figcaption></figure>`
 wall.innerHTML=`<div class="collage">
 <div class="board">
 <div class="backSheet"></div>
 <div class="memo"><b>FIELD REPORT</b><em>IRAQ &nbsp;/&nbsp; KUWAIT</em><hr>ARCHIVE No. 041<br>PERIOD &nbsp;1991–1997<br><br>REGION &nbsp;&nbsp;GULF<br>REF. &nbsp;&nbsp;&nbsp; <mark>         </mark><hr>
 <p>Photographic record of the Kuwait theatre. See enclosed map and contact prints.</p><p>Distribution restricted to operations and intelligence sections.</p><strong>CONFIDENTIAL</strong></div>
 <div class="survey"><img alt="" src="${photos.gulf}"><i></i></div>
 <div class="tag">GULF &nbsp;/&nbsp; 1991 – 97</div>
 ${photo('troops','M198 &nbsp; / &nbsp; 20 Jan 91','gun')}
 ${photo('flight','KUWAIT &nbsp; / &nbsp; 1991 &nbsp;&nbsp;&nbsp; · &nbsp;&nbsp; VF–84','plane')}
 ${photo('wreck','Kuwait &nbsp; · &nbsp; T-55 &nbsp; · &nbsp; 1991','portrait')}
 <div class="tape t1"></div><div class="tape t2"></div>
 <div class="clip"></div>
 <div class="scribble">Basra<br><span>↓</span> &nbsp; Hwy 80<br><u>Al Jahra</u></div>
 <div class="negatives">${['convoy','wreck','troops','flight'].map((file,i)=>`<div><img src="${photos[file]}" alt=""><small>▸ &nbsp;${22+i}A</small></div>`).join('')}</div>
 <div class="tape t3"></div>
 <svg class="cord" viewBox="0 0 1230 1000"><g fill="none" stroke-linecap="round"><path d="M249 425 Q425 384 530 329 Q664 217 799 109 M530 329 Q545 440 582 541 L805 547" stroke="#5b1712" stroke-width="4"/><path d="M249 424 Q425 383 530 328 Q664 216 799 108 M530 328 Q545 439 582 540 L805 546" stroke="#c33723" stroke-width="2.3"/></g></svg>
 ${pin(799,109)}${pin(530,329)}${pin(249,425)}${pin(582,541,'brass')}${pin(805,547)}
 ${pin(139,131,'brass')}${pin(1066,270,'brass')}${pin(180,725,'black')}
 </div></div><div class="fade"></div><div class="tracking"></div>`
}
function osd(){
 const now=document.getElementById('counter')
 if(!now)return
 const s=Math.floor(performance.now()/1000)
 now.textContent=n2(Math.floor(s/3600))+':'+n2(Math.floor(s/60)%60)+':'+n2(s%60)
}
setInterval(osd,1000)
