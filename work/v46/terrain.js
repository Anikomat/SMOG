'use strict';
const $=id=>document.getElementById(id), clamp=(x,a=0,b=1)=>Math.max(a,Math.min(b,x)), lerp=(a,b,t)=>a+(b-a)*t,
D=(a,b)=>Math.hypot(a.x-b.x,a.y-b.y),P=(x,y)=>({x,y}),pi=Math.PI,TAU=2*pi, {sin,cos,abs,floor,round,sqrt,exp}=Math;
function rng(seed){return ()=>((seed=Math.imul(seed,1664525)+1013904223>>>0)/4294967296)}
let rand=rng(3821), noiseData=Float32Array.from({length:65536},()=>rand());
function noise(x,y){
 let i=floor(x),j=floor(y),a=x-i,b=y-j;a*=a*(3-2*a);b*=b*(3-2*b);
 let u=i&255,v=(i+1)&255,h=(j&255)*256,k=((j+1)&255)*256;
 return lerp(lerp(noiseData[h+u],noiseData[h+v],a),lerp(noiseData[k+u],noiseData[k+v],a),b)
}
function surface(w,h){let c=document.createElement('canvas');c.width=w;c.height=h;return c}
function path(c,a,col,width,dash=[],close=false){
 c.beginPath();for(let p of a)c.lineTo(p.x,p.y);if(close)c.closePath();c.strokeStyle=col;c.lineWidth=width;c.setLineDash(dash);c.stroke();c.setLineDash([])
}
function poly(c,a,col){c.fillStyle=col;c.beginPath();for(let p of a)c.lineTo(p[0],p[1]);c.closePath();c.fill()}
function disk(c,x,y,r,col){c.beginPath();c.arc(x,y,r,0,TAU);c.fillStyle=col;c.fill()}
function originalLayout(){
river=y=>400+39*sin(y*.017+1)+14*sin(y*.035-1.25)+6*sin(y*.06+.4);
waterWidth=y=>8.4+1.2*sin(y*.04)+1.5*cos(y*.09)+1.8*noise(y*.07,20);
bridges=[144,398,656].map((y,i)=>({...P(river(y),y),id:i,name:names[i]}));
bases=[P(53,408),P(747,408)];
for(let i=0;i<3;i++){
 let {x,y}=bridges[i],b=i===1?2:1;
 road(b,...[
 [[-230,235],[32,211],[106,180],[181,187],[264,138],[x-51,y],[x+50,y],[536,119],[618,169],[710,145],[1000,60]],
 [[-210,450],[53,408],[141,372],[239,388],[310,366],[x-53,y],[x+52,y],[562,403],[639,377],[747,408],[1030,348]],
 [[-230,575],[46,609],[154,600],[209,641],[x-53,y],[x+55,y],[533,631],[609,666],[715,602],[1000,653]]][i]);
 towns.push([x-73,y+(i===1?-8:2),i===1?49:23],[x+76,y+(i===1?5:-1),i===1?43:22]);
}
for(const a of [
 [[106,-180],[125,38],[106,180],[138,261],[85,315],[53,408],[113,509],[154,600],[134,705],[201,936]],
 [[710,-180],[666,94],[710,145],[674,278],[747,408],[684,481],[715,602],[672,757],[733,930]],
 [[181,187],[232,270],[239,388],[208,483],[264,547],[209,641],[279,792]],
 [[618,169],[574,221],[564,289],[562,403],[601,514],[568,588],[609,666],[530,864]],
 [[85,315],[232,270],[312,319],[310,366],[293,439],[208,483],[113,509]],
 [[674,278],[564,289],[507,328],[510,401],[490,462],[601,514],[684,481]],
 [[46,609],[66,711],[134,705],[209,641]],
 [[747,408],[771,324],[930,286]],
 [[264,138],[238,41],[273,-126]],
 [[536,119],[506,28],[532,-100]]])road(0,...a);
towns.push([53,408,35],[747,408,35],[181,187,24],[154,600,23],[232,270,16],[674,278,22],[568,588,20],[710,145,25],[134,705,19],[684,481,16],[239,388,22],[639,377,18],[106,180,16]);
hills=[[20,65,120,93,39],[205,62,79,56,36],[27,260,76,85,23],[328,238,68,79,17],[570,28,135,90,38],[780,221,77,92,36],[492,252,59,48,12],[88,516,82,68,16],[755,530,94,55,15],[297,790,102,72,35],[505,753,59,43,22],[706,762,123,68,42],[295,521,72,49,11],[50,798,91,89,18]];
}
let parcels=[];
function landscape(){
 parcels=[];
 const ctx=ground.getContext("2d",{willReadFrequently:true});
 const paint=surface(S,S),c=paint.getContext('2d',{willReadFrequently:true});c.scale(Q,Q);c.translate(off,off);c.lineJoin=c.lineCap='round';
 function traceRoads(size,col,main=-1){for(let r of roads)if(main<0||r.main===main)path(c,r.a.map(([x,y])=>P(x,y)),col,size+r.main*1.6)}
 traceRoads(6,'#fff');let mask=c.getImageData(0,0,S,S).data;c.clearRect(-off,-off,W,W);
 for(let i=0;i<street.length;i++)street[i]=mask[i*4+3]>120;
 for(let t of towns)disk(c,t[0],t[1],t[2],'#fff');
 const urb=c.getImageData(0,0,S,S).data;
 c.clearRect(-off,-off,W,W);
 // Patchwork fields painted into the valley floor
 for(let j=0;j<(biome>=2?440:210)*W*W/1210000;j++){
 let x=rand()*W-off,y=rand()*W-off;if(y<N*.25&&rand()<.81)continue;
 let angle=(rand()-.5)*1.5;
 c.save();c.translate(x,y);c.rotate(angle);let w=rand()*23+14,h=rand()*20+13;
 for(let u=-1;u<=1;u++)for(let v=-1;v<=1;v++){
 if(rand()<.22)continue;let crop=floor(rand()*6);c.fillStyle=['#d8bd78','#9caa65','#dbcd94','#ab9d59','#b8b977','#b9a572'][crop];
 let X=(u+.5)*w-.6,Y=(v+.5)*h-.55;
 parcels.push([x+X*cos(angle)-Y*sin(angle),y+X*sin(angle)+Y*cos(angle),cos(angle),sin(angle),(w-1.2)/2,(h-1.1)/2,crop]);
 c.fillRect(u*w,v*h,w-1.2,h-1.1);c.fillStyle='#56482044';
 for(let f=1;f<w-1;f+=1.9)c.fillRect(u*w+f,v*h,.48,h-1)
 }c.restore()
 }
 const field=c.getImageData(0,0,S,S).data;
 
 let idx=0;
 for(let j=0;j<S;j++){
 let y=j/Q-off,rv=river(y),w=waterWidth(y),north=clamp((.43*N-y)/(.25*N)),ys=hills.map(a=>a[4]*exp(-(((y-a[1])/a[3])**2)));
 for(let i=0;i<S;i++,idx++){
 let x=i/Q-off,d=w?abs(x-rv)-w:biome===3?100:Math.hypot(x-rv,Math.max(head-y,y-mouth));
 if(d<0){land[idx]=5;continue}
 let tx=classic?x:objectives[1].axis-abs(x-objectives[1].axis);
 let n=noise(tx/62,y/62),n2=noise(tx/23,y/23),n3=noise(tx/7,y/7),z=0;
 for(let k=0;k<hills.length;k++){if(ys[k]<.1)continue;let dx=(x-hills[k][0])/hills[k][2];if(abs(dx)<2.7)z+=ys[k]*exp(-dx*dx)}
 let hill=z*(.68+.48*n+.16*n2+.035*n3);
 zbuf[idx]=(hill+2.3+n*2+n2*.8+n3*.21)*clamp(d/19)**.6;
 let f=noise(tx/53+75,y/48)+.54*noise(tx/18+13,y/17)+.28*noise(tx/6,y/6)+north*(biome===3?.06:classic?.31:.52);
 if(!classic)f-=.28*clamp((y/N-.57)*6);
 land[idx]=street[idx]?1:urb[idx*4+3]?3:d<4?0:f>(biome===1?1.09:biome>=2?1.43:1.25)&&hill<36?2:hill>10?4:0
 }}
 limitRelief();let im=ctx.createImageData(S,S),data=im.data;
 idx=S;
 for(let j=1;j<S-1;j++){
 let y=j/Q-off,rv=river(y),w=waterWidth(y);
 for(let i=0;i<S;i++,idx++){
 let x=i/Q-off,z=zbuf[idx],t=land[idx],d=w?abs(x-rv)-w:100,n=noise(x/33,y/33),grain=(rand()-.5)*14;
 let dx=zbuf[idx+1]-zbuf[idx-1],dy=zbuf[idx+S]-zbuf[idx-S],light=clamp((dx*.95+dy*.32)*70*Q,-73,50);
 let shade=light+grain+(n-.5)*33+(noise(x/7,y/7)-.5)*11;
 let r=169,g=172,b=119;
 if(t===5){
 let edge=clamp(1+d/4),shine=rand()<.02?19:0;
 r=32+edge*63;g=108+edge*58;b=125+edge*46;shade=grain*.6+shine+n*12;
 }else if(d<1.7){r=215;g=204;b=162}
 else if(t===2){r=79;g=109;b=75}
 else if(t===3){r=178;g=161;b=131}
 else if(t===4){r=147+z*.93;g=148+z*.88;b=114+z*1.14}
 else if(field[4*idx+3]){let a=field[4*idx+3]/255;r=lerp(r,field[idx*4],a);g=lerp(g,field[idx*4+1],a);b=lerp(b,field[idx*4+2],a);shade*=.82}
 let a=4*idx;data[a]=r+shade;data[a+1]=g+shade;data[a+2]=b+shade*.84;data[a+3]=255
 }}
 ctx.putImageData(im,0,0);ctx.scale(Q,Q);ctx.translate(off,off);ctx.lineJoin=ctx.lineCap='round';
 let routes=roads.map(r=>{let pts=[];for(let i=1;i<r.a.length;i++){
 let [x,y]=r.a[i-1],[a,b]=r.a[i],l=Math.ceil(Math.hypot(a-x,b-y)/2);for(let k=0;k<l;k++)pts.push(P(lerp(x,a,k/l),lerp(y,b,k/l)))
 }return {pts,m:r.main}});
 for(let a of routes)path(ctx,a.pts,'#695842a1',2.45+1.95*a.m);
 for(let a of routes){path(ctx,a.pts,a.m?'#f3dfab':'#decb9b',1.45+1.77*a.m);if(a.m===2)path(ctx,a.pts,'#ab9163',.65)}

 for(let j=0;j<N*5;j++){let y=rand()*W-off,x=river(y)+(rand()-.5)*1.8*waterWidth(y);if(!inRiver(x,y))continue;ctx.fillStyle='#d7f7f464';ctx.fillRect(x,y*1,rand()*3.3,.42)}
 for(let b of bridges){ctx.fillStyle='#baa682';ctx.fillRect(b.x-23,b.y-4,46,8)}
 miniGround=surface(320,320);let m=miniGround.getContext('2d');m.filter='grayscale(1) sepia(.75) hue-rotate(144deg) saturate(2) brightness(.72)';m.imageSmoothingQuality='high';m.drawImage(ground,off*Q,off*Q,N*Q,N*Q,0,0,320,320)
}
