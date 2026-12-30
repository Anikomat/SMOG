'use strict'
// Bundle and offline-test the gallery from the verified local PSD catalogue.
// The game itself reads only the PNG sheets.
const path=require('node:path')
const fs=require('node:fs')
const assert=require('node:assert/strict')
const {pathToFileURL}=require('node:url')
const {chromium}=require('playwright')
const base=path.join(__dirname,'local')
const preview=process.argv.includes('--preview')
const source=process.argv.includes('--published')?path.resolve(__dirname,'../../outputs/兵牌'):path.join(base,'library')
const pagePath=path.join(source,preview?'sample.html':'index.html')
const cards=JSON.parse(fs.readFileSync(preview?path.join(base,'catalog-demo.json'):path.join(source,'cards.json'),'utf8'))
const recipes=preview?0:cards.filter(card=>['ink.json','workflow.json'].every(file=>fs.existsSync(path.join(source,card.path,file)))).length
const workflows=recipes===72
assert(recipes===0||workflows)
function build(){
 const template=fs.readFileSync(path.join(__dirname,'catalogue.html.in'),'utf8')
 const output=cards.map(({name,era,role,path:src},slot)=>{
  if(!preview)assert.equal(slot,era*24+role)
  for(const file of ['144.png','60.png','guide.png','control.png','photo.png','subject.png','source.psd']){
   assert(fs.statSync(path.join(source,src,file)).size>320)
  }
  return {name,era,role,path:src}
 })
 if(!preview){
  assert.equal(cards.length,72)
  for(const title of ['portraits','chips'])for(const ext of ['.png','.psd'])assert(fs.statSync(path.join(source,title+ext)).size>320)
 }
 const table=preview?[...output,...output,...output]:output
 const sources=workflows&&cards.map(card=>Object.fromEntries(['workflow','ink'].map(key=>[
   key,fs.readFileSync(path.join(source,card.path,key+'.json'),'utf8')
 ])))
 const html=template.replace('__WORKFLOWS__',()=>JSON.stringify(sources).replaceAll('<','\\u003c')).replace('__CATALOG__',JSON.stringify(table).replaceAll('<','\\u003c'))
 if(process.argv.includes('--published'))assert.equal(fs.readFileSync(pagePath,'utf8'),html)
 else fs.writeFileSync(pagePath,html)
}
async function verify(){
 const browser=await chromium.launch({channel:'msedge',headless:true})
 try{
  for(const [width,height] of [[1440,900],[1032,768],[390,844],[320,820]]){
   const page=await browser.newPage({viewport:{width,height},offline:true})
   const errors=[]
   page.on('pageerror',e=>errors.push(e.message))
   page.on('console',e=>{if(e.type()==='error')errors.push(e.text())})
   page.on('request',req=>{if(!/^(file|blob):/.test(req.url()))errors.push(req.url())})
   await page.goto(pathToFileURL(pagePath).href)
   const ready=async()=>page.evaluate(()=>Promise.all([...document.images].map(img=>img.decode())))
   await ready()
   assert.equal(await page.title(),'SMOG · 单位兵牌')
   assert.equal(await page.locator('.card').count(),24)
   assert.equal(await page.locator('#name').textContent(),'T-72B')
   assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),width)
   await page.screenshot({path:path.join(base,'sheet-'+width+'.png'),fullPage:true})
   assert.equal(await page.isVisible('#tools'),workflows)
   if(workflows){
     await page.locator('#guide').click()
     assert.equal(await page.locator('#slot').innerText(),'80s/03-T-72B')
     assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),width)
     assert.equal(await page.isVisible('#usage'),true)
     await page.locator('#guide').click()
     for(const key of ['workflow','ink']){
       const file=page.waitForEvent('download',{timeout:5000})
       await page.locator('#'+key).click()
       const item=await file
       const expected=key==='workflow'?'full':'ink'
       assert.equal(item.suggestedFilename(),'SMOG-80s-T-72B-'+expected+'.json')
       assert.deepEqual(fs.readFileSync(await item.path()),fs.readFileSync(path.join(source,cards[26].path,key+'.json')))
     }
   }
   await page.locator('#scrubber').focus()
   await page.keyboard.press('ArrowRight')
   assert.equal(await page.locator('#scrubber').inputValue(),'52')
   await page.locator('#next').click()
   assert.equal(await page.locator('#name').textContent(),'T-80U')
   await page.keyboard.press('ArrowLeft')
   assert.equal(await page.locator('#name').textContent(),'T-72B')
   if(!preview){
    for(const e of [0,2,1]){
     await page.locator('.range button').nth(e).click()
     await ready()
     assert.equal(await page.locator('#name').textContent(),cards[e*24+2].name)
     if(width===1440){
      for(let j=0;j<24;j++){
       await page.locator('.card').nth(j).click()
       await ready()
       const item=await page.evaluate(()=>[location.hash,document.querySelector('#name').textContent,document.querySelector('#get').getAttribute('href')])
       const params=new URLSearchParams(item[0].slice(1))
       const card=cards[e*24+Number(params.get('role'))]
       assert.equal(item[1],card.name)
       assert.equal(item[2],card.path+'source.psd')
       if(workflows)for(const key of ['workflow','ink']){
         const file=key+'.json'
         assert.equal(await page.locator('#'+key).getAttribute('href'),card.path+file)
         const graph=JSON.parse(fs.readFileSync(path.join(source,card.path,file),'utf8'))
         assert.equal(graph.nodes.find(x=>x.type==='SMOGCardInk').widgets_values[0].split(' / ')[2],card.name)
       }
      }
      await page.locator('.card').nth(10).click()
     }
    }
   }
   for(const v of [0,1,2,3,4,5,6]){
    await page.locator('.viewbar button').nth(v).click()
    await ready()
    const dims=await page.locator('#left').evaluate(img=>[img.naturalWidth,img.naturalHeight])
    assert.deepEqual(dims,v===4?[144,82]:v===5?[60,34]:[1024,576])
    assert.equal(await page.locator('#scrubber').isVisible(),v===6)
    assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),width)
   }
   assert.deepEqual(errors,[])
   console.log('Gallery OK',width,await page.evaluate(()=>document.body.scrollHeight))
   await page.close()
  }
 }finally{await browser.close()}
}
build()
verify().catch(error=>{console.error(error);process.exitCode=1})
