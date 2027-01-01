const fs=require('node:fs')
const path=require('node:path')
const read=p=>fs.readFileSync(path.join(__dirname,p),'utf8')
const image=p=>'data:image/png;base64,'+fs.readFileSync(path.join(__dirname,p)).toString('base64')
const units=JSON.parse(read('catalog.log').split('CATALOG ')[1].trim())
if(units.length!==75)throw Error('Expected 75 items')
const base='../../godot/assets/'
const maps=JSON.parse(read(base+'battlefields.json')).map(m=>{
 const dir=base+(m.folder?m.folder+'/':'')
 const {extent=1600,points,grid,elevation}=JSON.parse(read(dir+(m.folder?'map':'scenario')+'.json'))
 if(grid.length!==(extent/8)**2)throw Error('Bad terrain data: '+m.id)
 return {name:m.title,km:extent/400,brief:m.brief,points:points.map(([x,y,o])=>[100*x/extent,100*y/extent,o]),
  terrain:Buffer.from(grid).toString('base64'),height:Buffer.from(elevation).toString('base64')}
})
const photos=Object.fromEntries(['flight','gulf','wreck','troops','convoy'].map(key=>[key,'data:image/jpeg;base64,'+fs.readFileSync(path.join(__dirname,'archive',key+'.jpg')).toString('base64')]))
const glyphs={}
for(const m of read(base+'field.fnt').matchAll(/char id=(\d+) x=(\d+) y=(\d+) width=(\d+)/g)){
 glyphs[String.fromCodePoint(+m[1])]=[+m[2],+m[3],+m[4]]
}
const consoleCode=read('../../godot/view/console.gd')
const symbols=JSON.parse(consoleCode.match(/const SYMBOLS := (\{[^}]+\})/)[1])
const field={glyphs,symbols,atlas:image(base+'glyphs.png'),license:read(base+'LICENSES/NotoSansSC/OFL.txt')}
const glass=`<svg width="0" height="0" style="position:absolute" aria-hidden="true"><defs>
<filter id="signal" color-interpolation-filters="sRGB" x="-5%" y="-5%" width="110%" height="110%">
<feColorMatrix type="matrix" values="1 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 1 0"/>
<feOffset dx="-1.5" result="r"/>
<feColorMatrix in="SourceGraphic" type="matrix" values="0 0 0 0 0  0 1 0 0 0  0 0 0 0 0  0 0 0 1 0"/>
<feBlend in2="r" mode="screen" result="rg"/>
<feColorMatrix in="SourceGraphic" type="matrix" values="0 0 0 0 0  0 0 0 0 0  0 0 1 0 0  0 0 0 1 0"/>
<feOffset dx="1.5"/><feBlend in2="rg" mode="screen"/>
</filter></defs></svg><div id="still" aria-hidden="true"></div>`
const out=path.resolve(__dirname,'../../outputs/SMOG-Menu/SMOG.html')
fs.mkdirSync(path.dirname(out),{recursive:true})
fs.writeFileSync(out,'<!doctype html><html lang="zh-CN"><meta charset="utf-8"><title>SMOG</title><meta name="viewport" content="width=device-width, initial-scale=1"><style>'+read('menu.css').replace('CARDS',image(base+'unit_cards.png'))+'</style><body><main id="tube"><div id="glass">'+glass+'<div id="stage"></div></div></main><script>const field='+JSON.stringify(field)+';const photos='+JSON.stringify(photos)+';const units='+JSON.stringify(units)+',maps='+JSON.stringify(maps)+';\n'+read('scope.js')+'\n'+read('wall.js')+'\nconst battlePhoto='+JSON.stringify(image('../../docs/screens/moscow-orbital.png'))+';\n'+read('hud.js')+'\n'+read('menu.js')+'</script></body></html>')
console.log(out)
