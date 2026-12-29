module.exports=async(p,snap)=>{
 await p.click('#workshopBtn');await snap('kit45');
 console.log(await p.evaluate(()=>{
  const imgs=[...document.querySelectorAll('.loadout img')];
  const hashes=new Set(imgs.map(i=>i.src));if(hashes.size!==18)throw Error('reused portraits');
  closeBox();const g=focus();const units=catalog.map(t=>unit(g,t.id,P(0,0)));
  const out=[];
  for(const far of [false,true]){
   const tmp=surface(128,128),old=c;c=tmp.getContext('2d',{willReadFrequently:true});c.translate(64,76);c.scale(4,4);
   for(let dir=0;dir<8;dir++){
    let unique=new Set();
    for(const u of units){
     u.yaw=u.aim=dir*TAU/8;c.clearRect(-16,-19,32,32);
     if(far)distantModel(u,1,false);else if(u.k)spriteUnit(u,1);else spriteFoot(u,1,false);
     unique.add(tmp.toDataURL())
    }out.push(unique.size)
   }c=old
  }
  reset();lit.fill(1);known.fill(1);paintedMist=-1;hud();centerCamera(objectives[2],closeZoom(7));draw();return out
 }));
 await p.waitForTimeout(2200);await snap('town45')
}

