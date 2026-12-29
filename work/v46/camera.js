function view(){
 sx=sy=zoom*Math.min(w/(N*(ortho?1:2)+30),h/(N+48));
 let cx=(ortho?N/2:0)-pan.x/sx,cy=N/2-pan.y/sy;
 let X=ortho?cx:cy+cx/2,Y=ortho?cy:cy-cx/2;
 X=clamp(X,0,N);Y=clamp(Y,0,N);
 pan.x=((ortho?N/2:0)-(ortho?X:X-Y))*sx;pan.y=(N/2-(ortho?Y:(X+Y)/2))*sy;
 ox=w/2-sx*(ortho?N/2:0)+pan.x;oy=h/2-sy*N/2+pan.y
}
function loc(p){return scr(project(p))}
function scr(v){return P(ox+sx*v.x,oy+sy*v.y)}
function unproject(p){
 let x=(p.x-ox)/sx,y=(p.y-oy)/sy;
 if(ortho)return P(x,y);
 let i=round((x+W)*Q),j=round((y+off)*Q);
 if(i>=0&&j>=0&&i<2*S&&j<S)y+=heights[i+j*2*S]/Q;
 return P(y+x/2,y-x/2)
}
function world(p){
 let q=unproject(p);return P(clamp(q.x,0,N),clamp(q.y,0,N))
}
function fit(){leaveBattle(false);zoom=1;pan=P(0,0);dirty=true;view()}
function opening(){fit();zoom=ortho?1:1.14;view();dirty=true}
function zoomBy(f,x=w/2,y=h/2){
 if(battleView)battleView.waiting=false;
 let z=clamp(zoom*f,1,Math.max(8,9.6/Math.min(w/(N*(ortho?1:2)+30),h/(N+48)))),k=z/zoom;pan=P((pan.x+w/2-x)*k+x-w/2,(pan.y+h/2-y)*k+y-h/2);zoom=z;if(z===1)pan=P(0,0);view();dirty=true
}
function locate(g){leaveBattle(false);centerCamera(g,closeZoom(3.2))}
function changeView(){
 let mid=world(P(w/2,h/2)),was=zoom;
 ortho=!ortho;paintedMist=-1;renderBoard();warmSprites();
 $('projection').textContent=ortho?'垂直俯视 ⇄':'45° 沙盘 ⇄';
 if(was<=1.01)fit();else centerCamera(mid,was*(ortho?.77:1/.77));
 $('hover').hidden=true;dirty=true;last=performance.now()
}
function mapBase(){
 c.fillStyle='#172326';c.fillRect(0,0,w,h);
 c.strokeStyle='#293639';c.lineWidth=1;c.beginPath();for(let i=-2*h;i<w+2*h;i+=52){c.moveTo(i,0);c.lineTo(i+h*2,h);c.moveTo(i,0);c.lineTo(i-h*2,h)}c.stroke();
 let x=ox-(ortho?off:W)*sx,y=oy-off*sx,a=(ortho?W:2*W)*sx,b=W*sx;
 c.imageSmoothingEnabled=false;if(!drawDetail())c.drawImage(board,x,y,a,b);
 if(show.contour)c.drawImage(contours(),x,y,a,b);
}
function mapGuides(){
 c.beginPath();c.rect(0,0,w,h);let first=true;
 for(let i=0;i<4;i++)for(let j=0;j<130;j++){
 let v=j*N/130,p=loc([P(v,0),P(N,v),P(N-v,N),P(0,N-v)][i]);
 if(first)c.moveTo(p.x,p.y);else c.lineTo(p.x,p.y);first=false}
 c.closePath();c.fillStyle='#0c181ee0';c.fill('evenodd');c.lineWidth=1;c.strokeStyle='#f8e8bf94';c.stroke();
 if(show.grid||show.control){
 let lineWidth=sx>.8?.7:.4;
 for(let n of hex){
 let v=loc(n);if(v.x<-30*sx||v.y<-30*sx||v.x>w+30*sx||v.y>h+30*sx)continue;
 c.beginPath();for(let i=0;i<6;i++){let p=loc(corner(n,i));c.lineTo(p.x,p.y)}c.closePath();
 if(show.control&&inSight(n)&&!n.wet){c.fillStyle=n.owner<0?'#d5cea633':n.owner?'#dc372f45':'#186bd54d';c.fill()}
 if(show.grid){c.strokeStyle='#192a2e87';c.lineWidth=lineWidth;c.stroke()}
 if(show.control&&inSight(n)&&!n.wet&&n.owner!==n.link)path(c,[P(v.x-4*sx,v.y+3*sy),P(v.x+4*sx,v.y-3*sy)],'#332d2caa',1.6);
 if(show.control&&inSight(n)&&n.owner===0)for(let m of n.adj)if(m.owner===1&&inSight(m)){
 let k=(round(Math.atan2(m.y-n.y,m.x-n.x)*3/pi)+6)%6;path(c,[loc(corner(n,k)),loc(corner(n,k+1))],'#fff0b9',2)
 }
 }}
 let shade=c.createRadialGradient(w/2,h*.45,h*.22,w/2,h*.45,Math.hypot(w,h)*.57);
 shade.addColorStop(0,'#13222700');shade.addColorStop(.7,'#1322270b');shade.addColorStop(1,'#10233753');c.fillStyle=shade;c.fillRect(0,0,w,h);
 if(!battleView){
 c.save();c.translate(w-36,72);
 for(let j=0;j<12;j++){
  let width=1+floor(j*(ortho?.5:.4));
  let x=ortho?-width:12-2*j,y=ortho?-12+j*2:-6+floor(j*.5)*2;
  box(x-2,y-2,ortho?width*2+4:6,ortho?6:width*2+4,0,'#10170f')
 }
 for(let j=0;j<12;j++){
  if(ortho){let n=1+floor(j/2);box(0,j*2-12,n,2,0,'#fff3c4')}
  else box(12-2*j,-6+floor(j*.5)*2,2,2+floor(j*.4)*2,0,'#fff3c4')
 }
 c.restore();label('N',w-(ortho?36:17),ortho?49:59,'#fff9db',12,false,'Consolas');
 let km=[.05,.1,.2,.5,1,2,5].filter(n=>n*100*sx*(ortho?1:Math.SQRT2)<130).at(-1)||.05,len=km*100*sx*(ortho?1:Math.SQRT2);
 let p=w-76-len/2;
 c.shadowBlur=0;label(km>=1?km+' km':round(km*1000)+' m',p,52,'#fffde6',12,false,'Consolas');path(c,[P(p-len/2,59),P(p-len/2,63),P(p+len/2,63),P(p+len/2,59)],'#fffde6',2);c.shadowBlur=0
 }}
function overview(){
 const cv=$('radar'),g=cv.getContext('2d'),m=cv.width,scale=m/N;
 g.drawImage(miniGround,0,0,m,m);
 g.fillStyle='#001d31a0';g.fillRect(0,0,m,m);
 paintShroud();g.drawImage(mistCanvas,0,0,m,m);
 radarEntries(g,m);
 const z=sim.sides[0].zone;
 if(z){g.strokeStyle='#ffac4d';g.lineWidth=3;g.beginPath();g.arc(z.x*scale,z.y*scale,z.r*scale,0,TAU);g.stroke()}
 for(let s of sim.sides)for(let f of s.groups){
 if(!f.units.length||f.s&&!f.visible)continue;
 let p=f.s?f.last:f;
 disk(g,p.x*scale,p.y*scale,7,'#16252b');disk(g,p.x*scale,p.y*scale,5,f.s?'#ff8c6b':sel.includes(f.id)?gold:'#78c6ff')
 }
 for(let b of objectives){
 let x=b.x*scale,y=b.y*scale;
 g.fillStyle='#131c21';g.fillRect(x-11,y-11,22,22);
 g.fillStyle=b.owner===0?'#87c9ff':b.owner===1?'#ff8a76':'#ffe7ab';g.font='20px Field12, monospace';g.textAlign='center';g.fillText(keys[b.id],x,y+6)
 }
 let pts=[P(0,0),P(w,0),P(w,h),P(0,h)].map(p=>{let x=(p.x-ox)/sx,y=(p.y-oy)/sy;
 return P((ortho?x:y+x/2)*scale,(ortho?y:y-x/2)*scale)});
 path(g,pts,'#fffadf',3,[],true)
}
function jump(e){
 let a=$('radar').getBoundingClientRect(),x=clamp((e.clientX-a.left)/a.width),y=clamp((e.clientY-a.top)/a.height);
 centerCamera(P(x*N,y*N),Math.max(zoom,ortho?1.5:2))
}
$('radar').onpointerdown=e=>{if(e.button!==0)return;e.preventDefault();$('radar').setPointerCapture(e.pointerId);jump(e)};
$('radar').onpointermove=e=>{if(e.buttons===1&&$('radar').hasPointerCapture(e.pointerId))jump(e)};
function expandMap(){
 let mid=world(P(w/2,h/2)),z=zoom;
 document.body.classList.toggle('wide');$('expand').classList.toggle('on',document.body.classList.contains('wide'));
 resize();centerCamera(mid,z)
}
$('expand').onclick=expandMap;

