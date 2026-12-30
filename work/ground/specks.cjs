'use strict'
// One premultiplied RGBA tile per small cluster. Drawn on a 32 px grid
// with a clear gutter so the shader can fade each group at its own scale.
// Palette values are in the same space as the unlit road and foliage colours.
module.exports=function specks(rand){
 const data=Buffer.alloc(1024*1024*4),N=32
 const r=(a,b)=>a+(b-a)*rand(),n=(a,b)=>Math.floor(r(a,b+1)),pick=a=>a[n(0,a.length-1)]
 let tile=0
 function put(x,y,rgb,alpha=1){
  x=Math.round(x);y=Math.round(y)
  if(x<3||y<3||x>=N-3||y>=N-3)return
  const j=tile+4*(x+1024*y),left=1-alpha
  for(let c=0;c<3;c++)data[j+c]=Math.round(data[j+c]*left+((rgb>>(16-c*8))&255)*alpha)
  data[j+3]=Math.round(data[j+3]*left+alpha*255)
 }
 function line(x,y,u,v,rgb,a=1){
  const count=Math.ceil(Math.max(Math.abs(x-u),Math.abs(y-v)))
  for(let i=0;i<=count;i++){
   const t=i/Math.max(count,1)
   put(x+(u-x)*t,y+(v-y)*t,rgb,a)
  }
 }
 function mark(x,y,w,h,colour,opacity){
  for(let j=-h;j<=h;j++)for(let i=-w;i<=w;i++){
   const d=(i/w)**2+(j/h)**2
   if(d<1)put(x+i,y+j,colour,(1-d*.91)*opacity)
  }
 }
 function grass(x,y,h,mode){
  const frost=mode===6,dry=mode===1||mode===7||frost
  const dark=dry?0x583620:0x27351b
  const blade=dry?[0x785630,0x996630,0xac7d37,0x987643]:[0x5b7427,0x697f24,0x497026,0x53631f,0x70732c]
  const tip=dry?[0xc9984d,0xe6bc62,0xd9a151,0xe2ad6c]:[0x9ea039,0x96b341,0xa2aa43,0xbdac4c]
  const lean=r(-1.1,2.5),stems=n(5,11),flower=rand()<.064
  mark(x+1,y+1,n(5,9),3,frost?0x3e4e63:0x191810,.52)
  line(x-2,y,x+6,y+1,dark,.71)
  for(let i=0;i<stems;i++){
   const a=x+r(-2.3,2.3),b=y+r(-1.35,1.3),reach=r(-.78,.78)*h
   const d=r(.41,1.)*h,u=a+lean+reach,v=b-d*.86+Math.abs(reach)*.36
   const mx=.51*(a+u),my=b-d*.66
   const light=pick(tip)
   line(a,b,mx+.67,my+.76,dark,.82)
   line(mx+.76,my+.74,u+.69,v+.66,dark,.72)
   line(a,b,mx,my,pick(blade),.95)
   line(mx,my,u,v,light,.91)
   if(i%4===0){
    if(frost)put(u,v-1,0xe2ecf0)
    else if(dry){
     put(u,v-1,light);put(u+1,v-2,0xf5d080,.91)
    }else if(flower){
     const petal=pick([0xede8ca,0xecc653,0xd7874c])
     put(u,v-2,petal);put(u-1,v-1,petal);put(u+1,v-1,0xf0c24a)
    }
   }
  }
 }
 function rosette(x,y){
  const a=r(-1,1)
  mark(x+1,y+1,7,3,0x1d2712,.58)
  for(let j=0;j<7;j++){
   const t=j*2.4+a,b=r(2.9,7.2)
   const u=x+b*Math.cos(t),v=y+b*Math.sin(t)*.67-b*.31
   line(x,y+1,u,v+1,0x283916,.86)
   line(x,y,u,v,pick([0x537023,0x456120,0x596b25]))
   line(x,y-1,u,v-1,pick([0x89a53b,0x8cab40,0x919635]))
   line(.5*(x+u),.5*(y+v)-1,u,v-2,pick([0xabc550,0xb2b74a,0x92b041]))
  }
  put(x,y-1,0xb6c049)
 }
 function stone(x,y,w,frost=false){
  const pal=frost?[0x556778,0x8998a2,0xbcceda,0xedf6f8]:pick([
   [0x42392f,0x64564b,0x918072,0xc0ae8e],
   [0x393634,0x5a534b,0x726b60,0xaaa192],
   [0x42454a,0x636262,0x8b8880,0xc1b9a2],
   [0x504336,0x716152,0xab9071,0xcab693]
  ])
  const h=Math.max(1,Math.ceil(w*r(.36,.77)))
  mark(x+2,y+1,w+3,h*.5+2,frost?0x556478:0x19140d,.61)
  for(let i=-h;i<=h;i++){
   const half=w*(1-.39*Math.abs(i)/h)
   const left=x-half+r(-.63,.63),right=x+half+r(-.63,.63)
   line(left,y+i,right,y+i,i>0?pal[0]:pal[1])
   if(i<=0)line(left,y+i,right-.67,y+i,pal[2],.9)
   if(i<0&&i===-h)line(left+.5,y+i,right-1,y+i,pal[3])
  }
  put(x-w,y,pal[2])
 }
 function chips(x,y,count,industrial){
  for(let j=0;j<count;j++){
   const u=x+r(-9,9),v=y+r(-5.4,5.4)
   const colour=pick(industrial?[0xb0a18a,0x827560,0x986044,0x98978a]:[0x8e7560,0xa3906b,0xb89f7e])
   line(u,v+1,u+1,v+1,0x2f2923,.89);put(u,v,colour)
  }
 }
 function twig(x,y,frost=false){
  const dx=r(6,13),dy=r(-5,4),u=x-dx/2,a=y-dy/2
  line(u,a+1,u+dx,a+1+dy,0x2c2a21,.79)
  line(u,a,u+dx,a+dy,frost?0x706a5a:0x836446)
  line(x,y,x+3,y-3,0x433825)
  line(u,a-1,u+dx*.42,a-1+dy*.42,frost?0xdfeaf0:0xb39959)
 }
 function paper(x,y){
  mark(x+1,y+1,5,3,0x2c2824,.44)
  line(x-2,y+2,x+3,y+1,0x3c3c3c,.93)
  for(let j=-1;j<=1;j++)line(x-2,y+j,x+2,y+j-1,j===1?0x9c9890:0xd4c8ad)
  put(x-2,y-1,0xf3e2c6);put(x+1,y-1,0x847d68)
 }
 for(let k=0;k<1024;k++){
  tile=4*((k%32)*32+Math.floor(k/32)*32*1024)
  const mode=k>>7
  const x=r(13.5,18.5),y=r(15.5,19.5),sel=rand()
  switch(mode){
   case 0:
    grass(x,y,r(6.5,12.5),sel>.76?1:0)
    if(rand()<.34)grass(x+r(-8,7),y+r(1,3),r(3,6),0)
    break
   case 1:
    grass(x,y,r(5,9),1)
    if(rand()<.64)grass(x+r(-8,7),y+1,r(4,7),1)
    break
   case 2:
    rosette(x,y)
    if(rand()<.57)rosette(x+r(-7,7),y+r(0,4))
    break
   case 3:
    chips(x,y,n(3,9),false)
    stone(x,y,n(1,4));if(sel>.54)stone(x+r(-8,7),y+3,n(1,2))
    break
   case 4:
    if(sel<.49)twig(x,y)
    for(let i=0;i<5;i++){
     const u=x+r(-8,7),v=y+r(-4,6),t=r(-1.4,1.4)
     line(u,v+1,u+2,v+1+t,0x2f2718)
     line(u,v,u+2,v+t,pick([0x887334,0xaa7130,0xb59641,0x93813e,0x6a9237]))
    }
    if(sel>.75)grass(x,y,7,0)
    break
   case 5:
    if(sel<.19)paper(x,y)
    if(sel>.59)stone(x,y,n(1,2))
    chips(x,y,n(1,6),true)
    break
   case 6:
    if(sel<.31)grass(x,y,r(4,8),6)
    else if(sel<.4)twig(x,y,true)
    else stone(x,y,n(1,4),true)
    break
   case 7:
    for(let j=0;j<11;j++){
     const u=x+r(-7,7),v=y+r(-3,4),d=r(1,5)
     line(u+1,v+1,u+1,v-d+1,0x55391a,.78)
     line(u,v,u-.62,v-d,pick([0x97713a,0xbf813b,0xc2984a]))
     put(u-1,v-d,0xe7b365)
    }
  }
 }
 return data
}
