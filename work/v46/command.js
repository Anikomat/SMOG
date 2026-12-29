function centerCamera(p,z){
 zoom=z;pan=P(0,0);view();let v=loc(p);pan=P(w/2-v.x,h/2-v.y);view();dirty=true
}
function groupLocked(g){return !!g.anchor&&g.lockUntil>sim.t}
function trackContact(g){
 if(g.contact&&g.units.length){
 if(!groupLocked(g)){
 let local=g.units.filter(u=>u.target);
 g.anchor=center(local.length?local:g.units,g);
 if(!g.s&&!g.routed)report(pad(g.id+1)+' 群接敌，仍可画线')
 }
 g.lockUntil=sim.t+5;
 }else if(g.anchor&&(!g.units.length||!groupLocked(g))){
 g.anchor=null;g.lockUntil=0;
 if(!g.s&&g.units.length&&!g.routed)report(pad(g.id+1)+' 群已脱战，可重新下令')
 }
}

$('projection').onclick=changeView;
const groupButtons=[...$('orders').querySelectorAll('[data-tool]')];
for(let b of groupButtons)b.dataset.tip=b.title;
function groupHUD(){
 const list=chosen(),locked=list.every(g=>groupLocked(g)||g.routed),back=list.every(g=>g.routed);
 for(let b of groupButtons){
 let k=b.dataset.tool;
 b.disabled=back&&k!=='undo'||locked&&['move','idle'].includes(k);
 b.title=b.disabled?(back?'撤退重整中':'交战中可画推进线、穿插线或撤退'):b.dataset.tip;
 }
}
