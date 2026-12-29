// Build after running art.cjs --custom work/battlefield/crossing 8 52523 1 0 0
const fs=require('fs'),path=require('path'),src=path.resolve(__dirname,'crossing');
const dst=path.resolve(__dirname,'../../godot/assets/crossing');
fs.mkdirSync(dst,{recursive:true});
fs.writeFileSync(path.join(dst,'.gdignore'),'');
for(const name of ['detail.png','depth.png','lod'])fs.cpSync(path.join(src,name),path.join(dst,name),{recursive:true});
const data=JSON.parse(fs.readFileSync(path.join(src,'map.json'),'utf8'));
// The crossing itself must remain readable, so the district marker stands on
// the eastern approach and not on the destructible deck.
data.points[1]=[522,336,-1];
data.environment_file="res://assets/crossing/environment.json";
const cfg=JSON.parse(fs.readFileSync(path.join(dst,'environment.json'),'utf8'));
for(const spec of cfg.overrides){
 if(!spec.target_at) continue;
 const [x,y]=spec.target_at,kind=['tree','house','bridge','service','rock'].indexOf(spec.kind);
 if(!data.landscape.objects.some(([a,b,k])=>k===kind&&Math.hypot(a*1.25-x,b*1.25-y)<(spec.tolerance||2)))throw Error("check drill layout "+spec.id)
}
fs.writeFileSync(path.join(dst,'map.json'),JSON.stringify(data));
console.log('objects',data.landscape.counts,'point soil',data.grid[42*100+65]);
