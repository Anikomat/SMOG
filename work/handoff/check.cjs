const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const {pathToFileURL,fileURLToPath} = require('node:url')
const paths = [__dirname,path.resolve(process.execPath,'../..')]
const {chromium} = require(require.resolve('playwright',{paths}))
const root = path.resolve(__dirname,'../..')
const doc = fs.readFileSync(path.join(root,'docs/00-SMOG设计与交接.md'),'utf8')
const headings = [...doc.matchAll(/^## (.+)$/gm)].map(r=>r[1].trim())
const url = pathToFileURL(path.join(root,'outputs/交接/SMOG.html')).href
;(async()=>{
  const browser = await chromium.launch({channel:'msedge',headless:true})
  try{
    for(const width of [1280,1920]){
      const page = await browser.newPage({viewport:{width,height:width===1280?800:1080},offline:true})
      const errors = []
      page.on('pageerror',e=>errors.push(e.message))
      page.on('request',r=>{if(!r.url().startsWith('file:')) errors.push(r.url())})
      await page.goto(url)
      assert.equal(await page.title(),'SMOG · 开发交接')
      const links=page.locator('nav a')
      assert.deepEqual(await links.evaluateAll(nodes=>nodes.map(a=>a.lastChild.textContent)),headings)
      assert.equal(await page.locator('section').count(),headings.length)
      assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),width)
      assert.match(await page.locator('article').innerText(),/裁撤战斗群|裁撤中的群/)
      for(const a of await page.locator('a.src').evaluateAll(nodes=>nodes.map(a=>({href:a.href,title:a.title})))){
        assert.equal(fileURLToPath(a.href),path.resolve(root,a.title))
        assert(fs.existsSync(fileURLToPath(a.href)))
      }
      await page.screenshot({path:path.join(__dirname,'preview'+width+'.png')})
      for(let i=0;i<headings.length;i++){
        await links.nth(i).click()
        assert(page.url().endsWith('#s'+i))
        await page.waitForFunction(id=>document.querySelector('nav a.active')?.hash==='#s'+id,i,{timeout:2500})
        assert(await page.locator('#s'+i).evaluate(el=>el.getBoundingClientRect().top<innerHeight))
      }
      await page.locator('aside>a').click()
      assert(page.url().endsWith('#top'))
      assert.deepEqual(errors,[])
      console.log(width,headings.length,'current sections,',await page.locator('.src').count(),'links verified')
      await page.close()
    }
  } finally { await browser.close() }
})().catch(error=>{console.error(error);process.exitCode=1})
