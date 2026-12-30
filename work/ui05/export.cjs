const fs=require('fs'),{pathToFileURL}=require('url'),path=require('path'),{chromium}=require('playwright')
const dir='outputs/SMOG-UI-2005/',base='work/ui05/',read=f=>fs.readFileSync(base+f,'utf8')
const assets={MAP:'work/ui05/map719.png',RADAR:'godot/assets/freight/lod/top.png',ART:'godot/assets/portraits.png'}
let style=read("layout.css")
for(const [name,file] of Object.entries(assets))style=style.replace("'"+name+"'","'data:image/png;base64,"+fs.readFileSync(file).toString('base64')+"'")
const {units,formations}=require('../../godot/assets/scenario.json'),{points}=require('../../godot/assets/freight/map.json')
const doc='<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>SMOG　/　2005　·　界面设计稿　 T 切换主题　 B 整编</title><style>'+style+'</style><div id="ui"></div><script>const data='+JSON.stringify({units:units.map(({name,price,role})=>({name,price,role})),formations,points})+';\n'+read('ui.js')+'</script></html>'
fs.writeFileSync(dir+'SMOG.html',doc)
;(async()=>{const b=await chromium.launch({channel:'msedge',headless:true});try{
const p=await b.newPage({viewport:{width:1560,height:960}});p.on('pageerror',e=>console.log(e.message))
await p.goto(pathToFileURL(path.resolve(dir+'SMOG.html')).href)
async function shot(name){
await p.mouse.move(674,240)
await p.waitForTimeout(130)
console.log(name,await p.evaluate(()=>Array.from(document.querySelectorAll('button,header,.fit,.unit,.actions,aside,section,.frame,.parts,.bottom,.body,.score,#ui')).filter(e=>e.offsetWidth>0&&(e.scrollHeight>e.clientHeight+2||e.scrollWidth>e.clientWidth+2)).map(e=>[e.className,e.innerText.slice(0,10),e.clientWidth,e.scrollWidth,e.clientHeight,e.scrollHeight])))
await p.screenshot({path:dir+name+'.png'})}
await shot('01-Graphite')
await p.keyboard.press('t');await shot('02-Classic')
await p.keyboard.press('t');await p.keyboard.press('b');await shot('03-Formation')
await p.keyboard.press('t');await shot('04-Formation-Classic')
for(let i=0;i<18;i++){
await p.click('[data-pick="'+i+'"]');let issues=await p.evaluate(()=>[...document.querySelectorAll('.parts,.parts .row,.right,.parts span, .preset')].filter(e=>e.scrollWidth>e.clientWidth+2||e.scrollHeight>e.clientHeight+2).length);if(issues)console.log('kit:',i,issues)}
await p.keyboard.press('Escape');await p.click('.unit[data-group="2"]');await p.click('[data-page]');await p.click('#toggle');await p.setViewportSize({width:1280,height:720});await p.click('[data-kit]');console.log(await p.locator('section .bar').innerText())
}finally{await b.close()}})()
