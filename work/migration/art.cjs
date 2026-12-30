const fs=require('fs'),path=require('path');
const atlasFont=path.join(__dirname,'atlas_font.py');
// Resolve before Playwright, so the HUD atlas can be rebuilt on a clean checkout.
if(process.argv[2]==='--font' && fs.existsSync(atlasFont)){
 const {spawnSync}=require('node:child_process');
 const windows=process.platform==='win32';
 const bundled=path.resolve(path.dirname(process.execPath),'../../python',windows?'python.exe':'bin/python3');
 const venv=process.env.VIRTUAL_ENV && path.join(process.env.VIRTUAL_ENV,windows?'Scripts/python.exe':'bin/python3');
 const interpreter=process.env.SMOG_PYTHON || [venv,bundled].find(p=>p&&fs.existsSync(p)) || (windows?'python':'python3');
 const child=spawnSync(interpreter,['-X','utf8',atlasFont,...process.argv.slice(3)],{stdio:'inherit',windowsHide:true});
 if(child.error) console.error('Set SMOG_PYTHON to a Python executable with Pillow and fonttools.',child.error.message);
 process.exit(child.status??1);
}
const {chromium}=(()=>{try{return require('playwright')}catch{return require(path.resolve(process.execPath,'../..','node_modules/playwright'))}})(),{pathToFileURL}=require('url'),sharp=['--custom','--font'].includes(process.argv[2])?null:require('sharp');
const winter=process.argv[2]==='--winter',fontOnly=process.argv[2]==='--font';
const freight=process.argv[2]==='--freight'?require('../ingame/freight.cjs'):null;
const custom=process.argv[2]==='--custom'||winter||!!freight;
const bare=process.argv[2]==='--earth';
const dest=(custom||bare)?process.argv[3]:path.resolve(__dirname,'../../godot/assets/');
fs.mkdirSync(dest,{recursive:true});
const save=(name,s)=>fs.writeFileSync(path.join(dest,name+".png"),Buffer.from(s.split(',')[1],"base64"));
(async()=>{
const browser=await chromium.launch({executablePath:'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',headless:true});
try{
 const page=await browser.newPage({viewport:{width:1440,height:900}});
 await page.goto(pathToFileURL(path.resolve(__dirname,"../v46/沙盘测试.html")).href);
 await page.waitForFunction(()=>detailReady);
 await page.evaluate(()=>document.fonts.ready);
 if(!custom&&!bare&&!fontOnly&&!process.argv.includes('--lod')){
 save('impacts',await page.evaluate(()=>{
 const tmp=surface(128*8,128*4),ctx=tmp.getContext('2d');
 for(let i=0;i<16;i++)ctx.drawImage(burstTile(i),i%8*128+4,Math.floor(i/8)*128+4);
 for(let i=0;i<9;i++)ctx.drawImage(smokeSprite(i),i%8*128+12,256+Math.floor(i/8)*128+12);
 [...glowTiles.values()].forEach((im,i)=>ctx.drawImage(im,(i+1)*128,384,128,128));
 return tmp.toDataURL()
 }))
 if(process.argv.includes('--effects'))return;
}
if(winter||freight){
 const map=freight?await freight.install(page):await require('./winter.cjs')(page,process.argv[4]);
 fs.writeFileSync(path.join(dest,'map.json'),JSON.stringify(map));
 console.log(map.extent,map.scenery);
}else if(custom){
const [size,id,style,water,mask]=process.argv.slice(4).map(Number);
const map=await page.evaluate(({size,id,style,water,mask})=>{
amphib=amphib.map((_,k)=>!!(mask&(1<<k)));
prepare(size,id,style===4?0:style,style===4,!!water);reset();
const grid=[],elevation=[],point=p=>[p.x,p.y];
for(let y=4;y<N;y+=8)for(let x=4;x<N;x+=8){
grid.push(tileAt(P(x,y)));elevation.push(round(isoZ*height(x,y)))
}
return {extent:N,seed,grid,elevation,generator:{version:2,style,water,mask,size,id},bases:bases.map(point),amphib:amphib.map((_,i)=>canSwim(i)),entries:sim.sides.map(s=>s.entries.map(point)),points:objectives.map(o=>[o.x,o.y,o.owner??-1])}
},{size,id,style,water,mask});
fs.writeFileSync(path.join(dest,'map.json'),JSON.stringify(map));
}
if(!custom&&!bare&&!process.argv.includes('--maps')&&!process.argv.includes('--lod')){
 if(!fontOnly)for(const top of [false,true]){
 save(top?'overunits':'facing',await page.evaluate(top=>{
 const old=c,tmp=surface(64*32,64*36);c=tmp.getContext('2d');const original=ortho;ortho=top;c.imageSmoothingEnabled=false;
 for(let s=0;s<2;s++)for(let m=0;m<18;m++){
 const u=unit(sim.sides[s].groups[0],m,P(10,10));
 for(let i=0;i<32;i++){
 c.save();c.translate(i*64+32,(s*18+m)*64+37);c.scale(3,3);u.yaw=u.aim=i*TAU/32;
 if(u.k)spriteUnit(u,1);else spriteFoot(u,1,false);c.restore()
 }}
 ortho=original;c=old;return tmp.toDataURL()
 },top))
 }
 // Legacy v46 migration folders without a font builder can still export
 // their original atlas. Never overwrite the current game's HUD font.
 if(fontOnly && !fs.existsSync(atlasFont)){
 const chars=new Set(Array.from({length:95},(_,i)=>String.fromCharCode(i+32)));
 // Keep existing UVs stable when adding new labels to the in-game font.
 const metrics=path.join(dest,'field.fnt');
 if(fontOnly && fs.existsSync(metrics)){
  for(const [,id] of fs.readFileSync(metrics,'utf8').matchAll(/^char id=(\d+)/gm))chars.add(String.fromCharCode(Number(id)));
 }
 for(const c of '热诱弹、导弹、炸弹、规避、挂载、连射、连投')chars.add(c);
 for(const folder of ['../v46','../../godot/view','../../godot/sim','../../docs']){
 const dir=path.resolve(__dirname,folder);
 for(const f of fs.readdirSync(dir).filter(f=>/\.(js|gd|md|html)$/.test(f)&&!f.includes('沙盘测试'))){
 for(const s of fs.readFileSync(path.join(dir,f),'utf8').match(/[^\x00-\x7F]/gu)||[])chars.add(s)
 }}
 for(const file of ['battlefields','scenario']){
  for(const c of fs.readFileSync(path.resolve(__dirname,'../../godot/assets/'+file+'.json'),'utf8').match(/[^\x00-\x7F]/gu)||[])chars.add(c);
 }
 const glyphs=[...chars].filter(s=>s.codePointAt(0)<65536);
 const font=await page.evaluate(async list=>{
 await document.fonts.load('12px Field12','河谷前线');
 const tmp=surface(1024,Math.ceil(list.length/64)*16),ctx=tmp.getContext('2d');ctx.fillStyle='#fff';ctx.font='12px Field12,monospace';ctx.textBaseline='middle';
 const widths=list.map((s,i)=>{ctx.fillText(s,i%64*16,Math.floor(i/64)*16+8);return Math.round(ctx.measureText(s).width)});
 return [tmp.toDataURL(),tmp.height,widths]
 },glyphs);
 save('glyphs',font[0]);
 const lines=['info face="Fusion Pixel" size=12 bold=0 italic=0 charset="" unicode=1 stretchH=100 smooth=0 aa=1 padding=0,0,0,0 spacing=0,0','common lineHeight=16 base=13 scaleW=1024 scaleH='+font[1]+' pages=1 packed=0','page id=0 file="glyphs.png"','chars count='+glyphs.length];
 glyphs.forEach((ch,i)=>lines.push('char id='+ch.charCodeAt(0)+' x='+i%64*16+' y='+Math.floor(i/64)*16+' width='+font[2][i]+' height=16 xoffset=0 yoffset=0 xadvance='+font[2][i]+' page=0 chnl=15'));
 fs.writeFileSync(path.join(dest,'field.fnt'),lines.join('\n')+'\n');
 if(fontOnly)return;
 }
 const r=await page.evaluate(()=>{
 let list=[...document.querySelectorAll('button')].filter(t=>t.offsetWidth&&t.offsetHeight&&!t.closest('#cards'));
 return list.map(e=>{let {x,y,width,height}=e.getBoundingClientRect();return [e.id||e.dataset.tool||e.dataset.speed||e.textContent.trim(),Math.round(x),Math.round(y),Math.round(width),Math.round(height)]})
 });
 // Runtime controls.json belongs to the compact Godot layout.
 const snap=await page.screenshot();
 const blocks=r.map(([id,left,top,width,height])=>({left,top,width,height}));
 const inputs=await Promise.all(blocks.map(async r=>({input:await sharp(snap).extract(r).png().toBuffer(),left:r.left,top:r.top})));
 await sharp({create:{width:1440,height:900,channels:4,background:'#00000000'}}).composite(inputs).png().toFile(path.join(dest,'controls.png'));
 }
 if(process.argv.includes('--ui'))return;
 // Use the same world-space material painter at strategic and close zoom.
 // Keep the near tiles out of the Godot importer. The client only streams a viewport.
 const dir=path.join(dest,'lod');
 fs.mkdirSync(dir,{recursive:true});
 fs.writeFileSync(path.join(dir,'.gdignore'),'');
 const planning=JSON.parse(fs.readFileSync(custom?path.join(dest,'map.json'):path.resolve(__dirname,'../../godot/assets/scenario.json'),'utf8'));
 const crossing=custom&&planning.seed===52523&&planning.extent===800;
 const config=crossing?require('../../godot/assets/crossing/environment.json'):{};
 if(crossing)planning.points[1]=[522,336,-1];
 await require('./terrain_layers.cjs')(page,winter,terrain=>{
  console.log('landscape',terrain.extent,terrain.climate,terrain.counts);
  fs.writeFileSync(path.join(dir,'landscape.json'),JSON.stringify(terrain));
  if(custom){
   const fn=path.join(dest,'map.json'),cfg=JSON.parse(fs.readFileSync(fn,'utf8'));
   cfg.landscape=terrain;cfg.battlefield=true;fs.writeFileSync(fn,JSON.stringify(cfg));
  }
 },planning,config);
 const meta=await page.evaluate(()=>{
  const side=N+1,im=surface(side,side),g=im.getContext('2d'),d=g.createImageData(side,side);
  for(let y=0;y<=N;y++)for(let x=0;x<=N;x++){
   const a=(x+off)*Q,b=(y+off)*Q,i=Math.floor(a),j=Math.floor(b),k=j*S+i;
   const z=lerp(lerp(zbuf[k],zbuf[k+1],a-i),lerp(zbuf[k+S],zbuf[k+S+1],a-i),b-j);
   const h=Math.max(0,Math.round(z*isoZ*64)),p=4*(y*side+x);
   d.data[p]=h>>8;d.data[p+1]=h&255;d.data[p+3]=255;
  }
  g.putImageData(d,0,0);
  return {height:im.toDataURL(),extent:N,scale:Math.min(6,9600/N),tile:600};
 });
 const write=(name,data)=>fs.writeFileSync(path.join(dir,name+'.png'),Buffer.from(data.split(',')[1],'base64'));
 write('height',meta.height);
 const gridFile=custom?path.join(dest,'map.json'):path.resolve(__dirname,'../../godot/assets/scenario.json');
 const raster=JSON.parse(fs.readFileSync(gridFile,'utf8')).grid;
 await require('./light_bake.cjs')(page,{input:{height:meta.height,grid:raster},write});
 delete meta.height;
 for(const top of [false,true]){
  await page.evaluate(({top,tile})=>{
   const banks=new Float32Array(Math.ceil(W*4+2)*2),forest=new Float32Array(trees.length*4);
   for(let i=0;i<banks.length;i+=2){let y=i/8-off;banks[i]=river(y);banks[i+1]=waterWidth(y)}
   trees.forEach((t,i)=>forest.set([t.x,t.y,t.h,t.t],4*i));
   const port={postMessage:({image})=>{port.target.drawImage(image,2,2,tile,tile,port.x,port.y,tile,tile);image.close?.()}};
   materialPainter(port,surface);
   port.onmessage({data:{setup:true,S,Q,W,N,off,ortho:top,isoZ,zbuf,land,banks,noiseData,seed,parcels,roads,buildings,bridges,forest,tileSize:tile}});
   window.bake=(scale,i,j,overview)=>{
    const w=overview?Math.round(N*scale):tile,canvas=surface(overview&&!top?2*w:w,w);
    port.target=canvas.getContext('2d');
    const n=overview?Math.ceil(w/tile):1;
    for(let y=0;y<n;y++)for(let x=overview&&!top?-n:0;x<n;x++){
     port.x=x*tile+(overview&&!top?w:0);port.y=y*tile;
     port.onmessage({data:{i:i+x,j:j+y,key:0,scale}});
    }
    return canvas.toDataURL()
   }
  },{top,tile:meta.tile});
  const tag=top?'top':'iso',n=meta.extent*meta.scale/meta.tile;
  write(tag,await page.evaluate(()=>window.bake(.625,0,0,true)));
  if(top)continue; // radar only
  for(let j=0;j<n;j++){
   for(let i=top?0:-n;i<n;i++){
    if(!top&&Math.abs(i+.5)*.5+Math.abs(j+.5-n*.5)>n*.5+1)continue;
    const pic=await page.evaluate(args=>window.bake(...args),[meta.scale,i,j,false]);
    write(tag+'_'+i+'_'+j,pic);
   }
   console.log(tag,j+1,'/',n);
  }
 }
 // Reusing mapA/mapB from either renderer must invalidate an older 3D bake.
 if(custom)meta.surface_build=freight?'quays-1':process.pid+'-'+Date.now();
 const alignments=await page.evaluate(()=>({roads,parcels}));
 meta.ground=require('../ground/chart.cjs')(alignments.roads,alignments.parcels,meta.extent,freight?freight.rails:[]);
 meta.ground.mask=await page.evaluate(require('../ground/cover.cjs'));
 fs.writeFileSync(path.join(dir,'levels.json'),JSON.stringify(meta));
 if(process.argv.includes('--with-3d'))await require('../relief/soil.cjs')(page,dir);
 if(process.argv.includes('--lod'))return;
 for(const top of [false]){
 const images=await page.evaluate(top=>{
 // Depth output is disabled below 0.95 by the material painter.
 const scale=Math.max(1,Math.min(2,3200/N)),L=tileSize+4,canvas=surface((top?N:2*N)*scale,N*scale),ctx=canvas.getContext('2d');
 const dep=surface(canvas.width,canvas.height),dc=dep.getContext('2d');
 let banks=new Float32Array(Math.ceil(W*4+2)*2);
 for(let i=0;i<banks.length;i+=2){let y=i/8-off;banks[i]=river(y);banks[i+1]=waterWidth(y)}
 let forest=new Float32Array(trees.length*4);
 for(let i=0;i<trees.length;i++){let t=trees[i];forest[4*i]=t.x;forest[4*i+1]=t.y;forest[4*i+2]=t.h;forest[4*i+3]=t.t}
 let port={postMessage:({image,depth,key})=>{
 const [x,y]=key;
 ctx.drawImage(image,2,2,tileSize,tileSize,x,y,tileSize,tileSize);
 if(!top){const d=dc.createImageData(tileSize,tileSize);
 for(let row=0;row<tileSize;row++) for(let col=0;col<tileSize;col++){
 let val=depth[(row+2)*L+col+2],k=(row*tileSize+col)*4;
 d.data[k]=val>>8;d.data[k+1]=val&255;d.data[k+3]=255
 }
 dc.putImageData(d,x,y)}
 }};
 materialPainter(port,surface);
 port.onmessage({data:{setup:true,S,Q,W,N,off,ortho:top,isoZ,zbuf,land,banks,noiseData,seed,parcels,roads,buildings,bridges,forest,tileSize}});
 for(let j=0;j*tileSize<canvas.height;j++)for(let i=top?0:Math.floor(-N*scale/tileSize);i*tileSize<N*scale;i++)
 port.onmessage({data:{i,j,key:[i*tileSize+(top?0:N*scale),j*tileSize],scale}});
 return [canvas.toDataURL(),top?null:dep.toDataURL()]
 },top);
 save(top?'overhead':'detail',images[0]);if(!top)save('depth',images[1]);
 console.log('terrain',top)
 }
}finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
