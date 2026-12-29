function buildScenery(){
 const f=Math.pow(N/800,.32),random=rng(seed+812);
 let used=new Set();
 for(let [x,y,r] of towns){
 let a=(random()-.5)*.42;
 for(let u=-r;u<r;u+=10)for(let v=-r;v<r;v+=8){
 let X=x+u*cos(a)-v*sin(a),Y=y+v*cos(a)+u*sin(a),id=round(X/8)+1000*round(Y/7);
 if(used.has(id)||land[I(X,Y)]!==3||street[I(X+2,Y)]||street[I(X,Y-2)]||random()<.22)continue;
 used.add(id);buildings.push({x:X,y:Y,w:4+random()*3.3,d:3.4+random()*1.6,z:2.6+random()*2.5,t:random()})
 }}
 for(let k=0;k<Math.floor(W*W/(6*f*f));k++){
 let x=random()*W-off,y=random()*W-off,t=land[I(x,y)];
 if(t!==2&&!(t===0&&random()<.009&&abs(x-river(y))>19))continue;
 trees.push({x,y,h:(4+random()*4.6)*f,t:random()})
 }
 trees.sort((a,b)=>a.x+a.y-b.x-b.y);buildings.sort((a,b)=>a.x+a.y-b.x-b.y)
}
function renderBoard(){
 clearDetail();
 contourCache=null;
 const w=ortho?S:S*2;
 board=surface(w,S);let g=board.getContext('2d');
 if(ortho){heights=null;g.drawImage(ground,0,0)}
 else{
 // Scan parallel diagonals from back to front, recording the visible elevation for picking.
 let src=new Uint32Array(ground.getContext('2d').getImageData(0,0,S,S).data.buffer);
 let image=g.createImageData(w,S),dst=new Uint32Array(image.data.buffer);
 heights=new Int16Array(w*S);
 let prev=new Int32Array(w);prev.fill(-1);
 for(let j=1;j<S-1;j++){
 let limit=Math.min(j-1,S-j-2)*2;
 for(let k=-limit;k<=limit;k++){
 let i=S+k,a=j+(k>>1),b=j-(k>>1),p=a+b*S;
 let dz=round(zbuf[p]*isoZ*Q),v=clamp(j-dz,0,S-1),lo=prev[i]+1;
 if(lo===0||lo>v)lo=v;
 for(let l=lo;l<=v;l++){let out=l*w+i;dst[out]=src[p];heights[out]=j-l}
 prev[i]=v
 }}
 g.putImageData(image,0,0)
 }
 g.scale(Q,Q);g.translate(ortho?off:W,off);
 for(let b of bridges){
 let start=project(P(b.x-24,b.y)),end=project(P(b.x+24,b.y));
 let deck=project(b),a=ortho?0:Math.atan(.5);
 g.save();g.translate(deck.x,deck.y);g.rotate(a);let l=ortho?23:27;
 g.fillStyle='#1c34388a';g.fillRect(-l+3,-1,2*l+3,10);
 g.fillStyle='#454139';g.fillRect(-l,-4.7,2*l,10);
 g.fillStyle='#cbb69a';g.fillRect(-l,-3.5,2*l,7);
 g.fillStyle='#f7d8a1';g.fillRect(-l,-4.3,2*l,.9);
 for(let x=-l;x<=l;x+=l/3){
 g.fillStyle='#615c54';g.fillRect(x-1,-5.5,2.4,11);g.fillStyle='#c8c2b2';g.fillRect(x-1,-5.5,2.4,9.5)
 }
 g.restore()
 }
 for(let t of trees){
 let p=project(t),x=p.x,y=p.y,h=t.h,r=h*.39;
 if(ortho){disk(g,x+1,y+1,r,'#16291f7a');disk(g,x,y,r,t.t>.5?'#285235':'#234331');disk(g,x-.6,y-.8,.7*r,t.t>.52?'#63874f':'#497044');continue}
 poly(g,[[x-r,y],[x+h*.68,y+h*.1],[x+h*.93,y-.5],[x+r,y-1]],'#1a291e78');
 g.fillStyle='#433e2f';g.fillRect(x-.35,y-2,.85,2.3);
 poly(g,[[x-r,y-1],[x-r*.45,y-h*.49],[x-r*.69,y-h*.44],[x,y-h],[x+r*.79,y-h*.42],[x+r*.54,y-h*.46],[x+r,y-1],[x,y-.3]],t.t>.48?'#294f39':'#183c31');
 poly(g,[[x-r,y-1],[x-r*.45,y-h*.49],[x-r*.69,y-h*.44],[x,y-h],[x-.35,y-h*.42],[x+.19,y-1]],t.t>.72?'#a3ae56':t.t>.28?'#759349':'#4b7546')
 }
 for(let b of buildings){
 let {x,y}=project(b),w=b.w,d=b.d,z=b.z;
 let roof=b.t<.4?'#af593e':b.t<.78?'#776864':'#45626b',lit=b.t<.4?'#eb9d6e':b.t<.78?'#cbbfa7':'#95acb1';
 if(ortho){g.fillStyle='#39362c78';g.fillRect(x-w/2+1,y-d/2+1,w,d);g.fillStyle=roof;g.fillRect(x-w/2,y-d/2,w,d);g.fillStyle=lit;g.fillRect(x-w/2,y-d/2,w,d*.5);continue}
 g.save();g.translate(x,y);
 let a=w*.5,h=d*.5;
 poly(g,[[-d,h],[w-d,h+a],[w+z*1.4,a+1],[w+z*1.4,-1],[0,0]],'#1a222385');
 poly(g,[[-d,h],[-d,h-z],[w-d,a+h-z],[w-d,a+h]],'#f0dfbd');
 poly(g,[[w-d,a+h],[w-d,a+h-z],[w,a-z],[w,a]],'#827664');
 poly(g,[[0,-z],[w,a-z],[w-d/2,a+h/2-z-2.2],[-d/2,h/2-z-2.2]],lit);
 poly(g,[[-d-.45,h-z],[-d/2,h/2-z-2.2],[w-d/2+.3,a+h/2-z-2.2],[w-d+.25,a+h-z]],roof);
 g.fillStyle='#514c45';g.fillRect(w*.24-d,h-z+1+w*.12,1,1.4);g.fillRect(w*.68-d,h-z+1+w*.34,1,2);
 g.restore()
 }
}
function contours(){
 if(contourCache)return contourCache;
 let buf=surface(board.width,board.height),g=buf.getContext('2d');
 g.scale(Q,Q);g.translate(ortho?off:W,off);
 let d=Math.max(2,round(N/500));
 for(let y=0;y<N;y+=d){
 g.beginPath();
 for(let x=0;x<N;x+=d){
 let a=height(x,y),b=height(x+d,y),e=height(x+d,y+d),f=height(x,y+d);
 let m=Math.max(a,b,e,f);
 for(let z=(floor(Math.min(a,b,e,f)/5)+1)*5;z<=m;z+=5){
 let pts=[];
 if((a>=z)!==(b>=z))pts.push(P(x+d*(z-a)/(b-a),y));
 if((b>=z)!==(e>=z))pts.push(P(x+d,y+d*(z-b)/(e-b)));
 if((f>=z)!==(e>=z))pts.push(P(x+d*(z-f)/(e-f),y+d));
 if((a>=z)!==(f>=z))pts.push(P(x,y+d*(z-a)/(f-a)));
 for(let i=0;i<pts.length;i++){
 let p=pts[i],px=ortho?p.x:p.x-p.y,py=ortho?p.y:(p.x+p.y)*.5-z*isoZ;
 if(i%2)g.lineTo(px,py);else g.moveTo(px,py)
 }
 }}
 g.lineWidth=.93;g.strokeStyle='#533a21a1';g.stroke()
 }
 return contourCache=buf
}
