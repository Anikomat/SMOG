const {chromium}=require('playwright'),{pathToFileURL}=require('node:url'),p=require('node:path'),assert=require('node:assert/strict');
(async()=>{
 const browser=await chromium.launch({channel:'msedge',headless:true});
 try{for(const width of [1320,390]){
 const page=await browser.newPage({viewport:{width,height:870},offline:true});
 const errors=[];
 page.on('pageerror',e=>errors.push(e.message));
 await page.goto(pathToFileURL(p.resolve('outputs/交接/SMOG.html')).href);
 const info=await page.evaluate(()=>[document.title,document.querySelectorAll('section').length,document.querySelectorAll('nav a').length,document.querySelectorAll('table').length,document.querySelectorAll('.src').length,[...document.images].filter(im=>im.naturalWidth).length,document.body.scrollWidth]);
 console.log(width,info);assert.equal(info[0],'SMOG');assert.equal(info[1],12);assert.equal(info[2],12);assert.equal(info[5],2);assert.equal(info[6],width);
 await page.screenshot({path:'work/handoff/preview'+width+'.png'});
 for(let n=0;n<12;n++){await page.locator('nav a').nth(n).click();await page.waitForTimeout(45);assert(page.url().endsWith('#s'+n));assert.equal(await page.locator('nav a.active').getAttribute('href'),'#s'+n)}
 await page.locator('.src').first().click();assert.equal(await page.locator('#ref').innerText(),'启动.cmd');await page.locator('#close').click();
 await page.locator('.shot').last().click();assert(await page.locator('dialog').isVisible());await page.keyboard.press('Escape');assert(!(await page.locator('dialog').isVisible()));
 assert.deepEqual(errors,[]);await page.close()
 }}finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1})