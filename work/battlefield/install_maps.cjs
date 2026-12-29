const fs=require('fs'),path=require('path');
for(const key of ['home','basin','lake','west']){
 const dst=path.resolve('godot/assets/',key==='home'?'.':'winter/'+key);
 const backup=path.resolve('work/battlefield/original',key);
 const src=path.resolve('work/battlefield/maps',key);
 for(const f of ['detail.png','depth.png',...(key==='home'?[]:['map.json']),...fs.readdirSync(path.join(src,'lod')).map(v=>'lod/'+v)]){
  const prev=path.join(dst,f),bak=path.join(backup,f);
  if(fs.existsSync(prev)&&!fs.existsSync(bak)){fs.mkdirSync(path.dirname(bak),{recursive:true});fs.copyFileSync(prev,bak)}
  fs.copyFileSync(path.join(src,f),prev)
 }
 console.log('updated',key)
}