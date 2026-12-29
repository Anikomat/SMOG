const gateNames=['北','中','南'];
function buildEntries(s){
 return [.23,.5,.77].map((fraction,i)=>{
  const x=s?N:0,y=N*fraction;
  const strip=hex.filter(n=>!n.wet&&abs(n.x-x)<hx&&abs(n.y-y)<N*.095);
  const score=n=>abs(n.y-y)+(n.t===1?0:Math.min(54,N*.045));
  const at=strip.sort((a,b)=>score(a)-score(b))[0];
  // Fan out along the edge, never inland at the supply camp.
  const cells=strip.filter(n=>abs(n.y-at.y)<105).sort((a,b)=>D(a,at)-D(b,at));
  return {x,y:at.y,i,cells}
 })
}
function nearEntry(u){return sim.sides[u.g.s].entries.some(e=>D(u,e)<140)}
function gateOrder(g){
 const gates=sim.sides[g.s].entries;
 if(g.gate!=null)return [gates[g.gate]];
 const target=g.forming?(g.entry!=null?gates[g.entry]:g.line[0]||gates[[1,0,2][g.id%3]]):g;
 return gates.slice().sort((a,b)=>abs(a.y-target.y)-abs(b.y-target.y))
}
function deploymentCell(g){
 for(const gate of gateOrder(g)){
  const at=gate.cells.find(n=>n.link===g.s&&roomAt(g.s,n));
  if(!at)continue;
  g.entry=gate.i;
  if(!g.units.length){g.x=at.x;g.y=at.y}
  return at
 }
 return null
}
function setGate(i){
 takeCommand();
 for(const g of chosen()){
  g.gate=i<0?null:i;g.entry=null;
  if(!g.units.length){const p=gateOrder(g)[0];g.x=p.x;g.y=p.y}
 }
 signature='';dirty=true;hud();
 toast('后续部署与补员 · '+(i<0?'自动选择入口':gateNames[i]+'侧入口'))
}
function gateSelect(g){
 return '<label class="gateRow">进场点<select id="gateSelect">'+['自动',...gateNames.map(n=>n+'侧入口')].map((name,i)=>'<option value="'+(i-1)+'" '+((g.gate??-1)===i-1?'selected':'')+'>'+name+'</option>').join('')+'</select></label>'
}
function gateTag(e,s){
 const p=loc(e);
 return P(p.x+(ortho?(s?-18:18):(s?22:-22)),p.y+(ortho?0:s?11:-11))
}
function gateAt(p){return sim.sides[0].entries.find(e=>D(p,gateTag(e,0))<18)}
function drawEntries(){
 const current=gateOrder(focus())[0];
 for(const s of [0,1])for(const e of sim.sides[s].entries){
  const a=loc(e),v=gateTag(e,s),col=s?'#ff9076':current===e?'#ffe285':'#75ddff';
  const dx=s?-1:1;
  path(c,[v,a],col,2);
  path(c,[P(a.x-6*dx,a.y-5),a,P(a.x-6*dx,a.y+2)],col,2);
  box(v.x-11,v.y-10,22,20,0,'#081924',col);
  label(gateNames[e.i],v.x,v.y,col)
 }
}
function radarEntries(ctx,m){
 for(const s of [0,1])for(const e of sim.sides[s].entries){
  const y=e.y*m/N,x=s?m-2:2,d=s?-1:1;
  poly(ctx,[[x,y-7],[x+d*12,y],[x,y+7]],s?'#ff927a':'#85e9ff')
 }
}
