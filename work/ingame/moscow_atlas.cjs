'use strict'
// QA plate from the game's final graded heights, independent of the DEM cache.
const fs=require('node:fs'),path=require('node:path')
let canvas
try{canvas=require('@napi-rs/canvas')}catch{canvas=require(path.resolve(process.execPath,'../..','node_modules','@napi-rs/canvas'))}
const dir=path.resolve(__dirname,'../../godot/assets/moscow')
const m=require(dir+'/map.json'),g=require(dir+'/lod/levels.json').ground
const L=1120,X=54,Y=116,W=1632,H=1290,R=1220
const sheet=canvas.createCanvas(W,H),c=sheet.getContext('2d')
const ink='#203d3c',soft='#586b62',paper='#f7f5ed',water='#3285a5'
function rect(x,y,w,h,col){c.fillStyle=col;c.fillRect(x,y,w,h)}
function label(s,x,y,size,col=ink,bold=false,right=false){
 c.font=(bold?'bold ':'')+size+'px "Segoe UI","Microsoft YaHei"'
 c.textAlign=right?'right':'left';c.fillStyle=col;c.fillText(s,x,y)
}
function line(seq,col,w=1){
 c.strokeStyle=col;c.lineWidth=w;c.beginPath()
 seq.forEach(([x,y],i)=>i?c.lineTo(x,y):c.moveTo(x,y))
 c.stroke()
}
const ix=(x,y)=>Math.max(0,Math.min(499,x))+Math.max(0,Math.min(499,y))*500
function z(x,y){
 const i=Math.floor(x),j=Math.floor(y),u=x-i,v=y-j,a=m.elevation
 return (a[ix(i,j)]*(1-u)+a[ix(i+1,j)]*u)*(1-v)+(a[ix(i,j+1)]*(1-u)+a[ix(i+1,j+1)]*u)*v
}
const stops=[[143,189,170],[173,197,156],[209,211,162],[229,205,151],[209,161,115],[181,119,87],[157,95,67]]
function shade(h,k=1){
 const i=Math.min(5,Math.floor(h/8)),t=h/8-i
 return stops[i].map((v,j)=>(v*(1-t)+stops[i+1][j]*t)*k)
}
rect(0,0,W,H,paper)
label('莫斯科南部',X,69,41,ink,true)
label('游戏地形与建筑分布',X+250,67,25,soft)
label('SMOG    /    MOSCOW    01',W-55,66,20,soft,true,true)
const img=c.createImageData(L,L)
for(let y=0;y<L;y++)for(let x=0;x<L;x++){
 const a=(x+.5)/L*500-.5,b=(y+.5)/L*500-.5
 const h=z(a,b),d=z(a+1,b+1)-z(a-1,b-1)
 const tile=m.grid[ix(Math.round(a),Math.round(b))]
 const k=(1+Math.tanh(d*.27)*.20)*(tile===2?.92:1.)
 const rgb=tile===5?[50,133,165]:shade(h,k)
 img.data.set([...rgb,255],4*(x+y*L))
}
c.putImageData(img,X,Y)
c.save();c.translate(X,Y);c.scale(L/4000,L/4000)
c.beginPath();c.rect(0,0,4000,4000);c.clip()
for(const [x,y,kind] of m.landscape.objects)if(kind===0)rect(x-2.4,y-2.4,4.8,4.8,'#315a433a')
for(const [pts,w] of g.streets)line(pts,'#fff9dfbd',Math.max(3,w*.86))
for(const [a,b,d,e,t] of g.paths)if(t===3)line([[a,b],[d,e]],'#885c4b',2.4)
for(const [x,y,kind,,w,h,,r=0] of m.landscape.objects)if(kind===1){
 c.save();c.translate(x,y);c.rotate(r);rect(-w*.5,-h*.5,w,h,ink);c.restore()
}
for(const [x,y,kind,,w,h] of m.landscape.objects)if(kind===2){
 rect(x-w/2,y-h/2-3,w,h+6,ink);rect(x-w/2,y-h/2+1,w,h-2,'#fffbf2')
}
c.restore()
const cuts=[720,2000,3280]
for(let j=0;j<3;j++){
 const y=Y+L*cuts[j]/4000
 c.setLineDash([6,6]);line([[X,y],[X+L,y]],'#aa4336bc',1.5);c.setLineDash([])
 label('ABC'[j],X-15,y+6,19,'#a43f32',true,true)
}
for(let i=0;i<=5;i++){
 const x=X+L*i/5
 line([[x,Y+L],[x,Y+L+7]],soft)
 label(i===5?'10 km':String(i*2),x-(i===5?38:5),Y+L+31,16,soft)
}
label('北  ↑',X+L,87,18,ink,true,true)
label('10 × 10 km',R,149,32,ink,true)
label('20 米采样间距    /    500 × 500 格',R,186,19,soft)
label('相对高度档位',R,249,22,ink,true)
for(let i=0;i<360;i++)rect(R+i,270,1,24,'rgb('+shade(i*48/359).map(Math.round).join(',')+')')
for(let i=0;i<=4;i++)label(String(i*12),R+i*90-(i===0?0:12),320,17,soft)
for(const [i,[col,name]] of [[ink,'建筑轮廓'],[water,'河道'],['#fdf8dd','道路'],['#885c4b','铁路']].entries()){
 const x=R+190*(i%2),y=373+43*Math.floor(i/2)
 rect(x,y-15,27,15,i===2?'#d7ccb3':col)
 if(i===2)rect(x+1,y-13,25,11,col)
 label(name,x+40,y,18)
}
line([[R,464],[R+360,464]],'#bdc5b8')
label('东西向地形剖面',R,518,24,ink,true)
label('西侧入口至东侧入口，含河床',R,551,18,soft)
for(let i=0;i<3;i++){
 const by=725+i*190
 label('ABC'[i]+'    '+['北段','中段','南段'][i],R,by-122,19,'#934334',true)
 const pts=Array.from({length:500},(_,n)=>[R+n*360/499,by-z(n,cuts[i]/8-.5)*2.2])
 c.beginPath();c.moveTo(R,by);for(const p of pts)c.lineTo(...p)
 c.lineTo(R+360,by);c.closePath();c.fillStyle='#d4d9b9';c.fill()
 line(pts,ink,2);line([[R,by],[R+360,by]],'#85927f')
}
line([[R,1150],[R+360,1150]],'#bdc5b8')
label('地形取自 Mapzen Skadi，经游戏整地',R,1192,17,soft)
label('街区、道路与桥位按对局设计',R,1225,17,soft)
fs.writeFileSync(path.resolve(__dirname,'../../docs/screens/moscow-south-atlas.png'),sheet.toBuffer('image/png'))
