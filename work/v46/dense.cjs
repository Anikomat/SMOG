const fs=require('fs');
function edit(f,fn){fs.writeFileSync(f,fn(fs.readFileSync(f,'utf8').replaceAll('\r','')))}
edit('models.js',s=>s.replace('function drawUnits(){',`// Low projected size: keep shadows and body in one image. Every sprite
// still goes through the same depth, team, health and selection tests.
const distantUnits=new Map();
function distantModel(u,t,wet){
 const k=u.k,foot=!k,dir=foot?8:16;
 const yaw=round(u.yaw*dir/TAU)&(dir-1);
 const aim=k===5?0:round(u.aim*dir/TAU)&(dir-1);
 const phase=foot?(wet?floor(t*4)%4:u.motion>.01?(round(u.travel*1.6*4/TAU)&3):u.g.contact?4:5):0;
 const key=((((((k*2+u.g.s)*2+Number(ortho))*2+Number(!!wet))*16+yaw)*16+aim)*6+phase);
 let img=lookupSprite(distantUnits,key);
 if(!img){
  const save=c,old=sx;
  img=surface(64,64);c=img.getContext('2d',{willReadFrequently:true});
  c.translate(32,36);c.scale(1.8,1.8);c.lineCap='square';c.lineJoin='miter';sx=4;
  const model={k,g:u.g,yaw:yaw*TAU/dir,aim:aim*TAU/dir,fired:-1,motion:u.motion,travel:u.travel};
  if(foot)footSquad(model,t,wet);
  else{
   if(wet){oval(0,.4,6,2.4,'#dfffffc7');oval(0,.1,5.6,2,'#257589');c.scale(.85,.68)}
   else oval(1.1,.47,6.26,ortho?3.6:2.8,'#121b19a0');
   vehicle(model,t)
  }
  sx=old;c=save;
  keepSprite(distantUnits,key,img,2048)
 }
 c.drawImage(img,-32/1.8,-20,64/1.8,64/1.8)
}
let crowdedView=false;
function drawUnits(){`).replace(' let visible=[],time=fxTime();',' let visible=[],time=fxTime(),margin=Math.ceil(sx*14+6);')
.replace('if(q.x< -110||q.x>w+110||q.y< -110||q.y>h+110)continue;', 'if(q.x< -margin||q.x>w+margin||q.y< -margin||q.y>h+margin)continue;')
.replace(' visible.sort((a,b)=>a.q.y-b.q.y);',` crowdedView=visible.length>(crowdedView?115:150);
 const distant=crowdedView&&sx<3.8&&!battleView;
 visible.sort((a,b)=>a.q.y-b.q.y);`)
.replace(' for(let j=0;j<5;j++){\n let a=(time*1.1+j*.2)%1',' for(let j=0;j<5;j+=distant?3:1){\n let a=(time*1.1+j*.2)%1')
.replace(' if(!u.k)spriteFoot(u,time,wet);',' if(distant)distantModel(u,time,wet);\n else if(!u.k)spriteFoot(u,time,wet);')
.replace(' const bars=[],ceiling=new Int32Array(w).fill(h+thickness+3);',' const ceiling=new Int32Array(w).fill(h+thickness+3);')
.replace('  const bar={x,y,width,u};\n  bars.push(bar);','').replace(' return bars\n',' return []\n'))
edit('battle.js',s=>s.replace(' let age=time-q.t;',' if(ground&&!q.destroyed&&!q.blast)continue;\n let age=time-q.t;'))
