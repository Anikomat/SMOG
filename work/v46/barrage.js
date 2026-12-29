// One fire mission for the player's enabled artillery groups, independent of movement.
function zoneFrom(d){
 const center=d.line[0],edge=world(d.end);
 return {...center,r:clamp(D(center,edge),18,200)}
}
function zoneReady(u,z){
 if(u.k!==4||u.hp<=0||!u.g.active||u.g.routed||u.g.task==='retreat'||u.ammo<3||inRiver(u.x,u.y))return false;
 const d=D(u,z);
 return d+z.r>=60&&d-z.r<=u.type.range
}
function areaAim(u,z){
 if(!zoneReady(u,z))return null;
 const valid=p=>p.x>=0&&p.x<=N&&p.y>=0&&p.y<=N&&D(p,u)>=60&&D(p,u)<=u.type.range;
 for(let i=0;i<10;i++){
  const t=gameRand()*TAU,r=z.r*sqrt(gameRand());
  const p=P(z.x+cos(t)*r,z.y+sin(t)*r);
  if(valid(p))return {...p,k:0,hp:1}
 }
 // A small portion of the circle may be in range.
 const d=D(u,z),f=clamp(d,60.01,u.type.range-.01)/(d||1);
 const p=d?P(lerp(u.x,z.x,f),lerp(u.y,z.y,f)):P(u.x+60.01,u.y);
 return D(p,z)<=z.r&&valid(p)?{...p,k:0,hp:1}:null
}
function zoneStatus(z){
 let count=0;
 for(const g of allied())for(const u of g.units)if(zoneReady(u,z))count++;
 return '半径 '+round(z.r*10)+' m · '+(!sim.sides[0].budget?'停火':count?count+' 炮可覆盖':'暂无炮可覆盖')
}
function setBarrage(z){
 takeCommand();sim.sides[0].zone=z;
 selectTool('move');radarKey='';dirty=true;
 const msg=z?'区域炮击 · '+zoneStatus(z):'区域炮击已取消 · 恢复自动选敌';
 toast(msg);report(msg);
 if(!$('fires').hidden)fireUI();else hud()
}
function selectBarrage(){
 if(battleView)leaveBattle();
 if(show.clean)$('clean').click();
 switchTab(false);selectTool('move');tool='barrage';
 document.querySelectorAll('[data-tool]').forEach(b=>b.classList.remove('on'));
 $('hint').hidden=false;$('hint').textContent='区域炮击 · 按住左键从圆心向外拖动 · Esc 退出 · Shift+Q 清除';
 cv.style.cursor='crosshair';dirty=true
}
function drawBarrage(){
 const preview=drag?.draw&&drag.mode==='barrage';
 const z=preview?zoneFrom(drag):sim.sides[0].zone;
 if(!z)return;
 const points=[];
 for(let i=0;i<64;i++){
  const t=i*TAU/64;
  points.push(loc(P(z.x+cos(t)*z.r,z.y+sin(t)*z.r)))
 }
 const a=loc(z);
 c.save();path(c,points,'#341a14',3,[],true);c.fillStyle='#ff63242b';c.fill();
 path(c,points,'#ffb659',2,[7,4],true);
 for(let d of [-1,1]){
  path(c,[P(a.x+d*3,a.y),P(a.x+d*12,a.y)],'#ffcc7c',2);
  path(c,[P(a.x,a.y+d*3),P(a.x,a.y+d*12)],'#ffcc7c',2)
 }
 const text=preview?zoneStatus(z):'区域炮击';
 const width=preview?186:62;
 box(a.x-width/2,a.y-33,width,17,0,'#28170fe8','#ffaf5d');label(text,a.x,a.y-24,'#ffd38b');
 c.restore()
}
function fireControls(){
 const z=sim.sides[0].zone;
 return '<div class="areaBtns"><button class="lite" id="paintZone">'+(z?'重画':'圈选')+'炮击区 Q</button><button class="lite" id="stopZone" '+(!z?'disabled':'')+'>取消区域</button></div><p id="zoneRead" class="note">'+(z?zoneStatus(z):'从圆心向外拖动，可覆盖迷雾。')+'</p>'
}
