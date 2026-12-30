const {chromium}=require('playwright'),{pathToFileURL}=require('node:url'),p=require('node:path'),assert=require('node:assert/strict');
(async()=>{
 const browser=await chromium.launch({channel:'msedge',headless:true});
 try{for(const width of [1320,390]){
 const page=await browser.newPage({viewport:{width,height:870},offline:true});
 const errors=[];
 page.on('pageerror',e=>errors.push(e.message));
 await page.goto(pathToFileURL(p.resolve('outputs/交接/SMOG.html')).href);
 const info=await page.evaluate(()=>[document.title,document.querySelectorAll('section').length,document.querySelectorAll('nav a').length,document.querySelectorAll('table').length,document.querySelectorAll('.src').length,[...document.images].filter(im=>im.naturalWidth).length,document.body.scrollWidth]);
 console.log(width,info);assert.equal(info[0],'SMOG');assert.equal(info[1],16);assert.equal(info[2],16);assert.equal(info[5],11);assert.equal(info[6],width);
 await page.screenshot({path:'work/handoff/preview'+width+'.png'});
 for(let n=0;n<16;n++){await page.locator('nav a').nth(n).click();await page.waitForTimeout(45);assert(page.url().endsWith('#s'+n));assert.equal(await page.locator('nav a.active').getAttribute('href'),'#s'+n)}
 assert.equal(await page.locator('a[href^="https://"]').count(),8);
 await page.locator('#s8 a[href="#s9"]').first().click();assert(page.url().endsWith('#s9'));
 await page.locator('#s9 a[href="#s1"]').first().click();assert(page.url().endsWith('#s1'));
 assert.equal(await page.locator('#s1 .shot').count(),4);
 assert.equal(await page.locator('#s2 .shot').count(),1);
 assert.equal(await page.locator('#s3 .shot').count(),1);
 await page.locator('#s2 a[href="#s3"]').first().click();assert(page.url().endsWith('#s3'));
 assert.equal(await page.locator('#s3 .shot img').evaluate(el=>el.naturalWidth),1260);
 const canvas=async key=>page.locator('#'+key+' canvas').evaluate(el=>el.toDataURL());
 const stages=new Set();
 for(let i=0;i<4;i++){
  const pick=page.locator('#garage [data-pick="'+i+'"]');
  await pick.click();
  assert.equal(await pick.getAttribute('aria-pressed'),'true');
  stages.add(await canvas('garage'));
 }
 assert.equal(stages.size,4);
 await page.locator('#garage [data-pick="1"]').click();
 await page.locator('#garage').screenshot({path:'work/handoff/garage'+width+'.png'});
 const track=page.locator('#motion input');
 const start=await canvas('motion');
 await track.focus();await track.press('End');
 assert.equal(await track.inputValue(),'89');assert(await page.locator('#motion [data-jump="1"]').isDisabled());
 assert.notEqual(start,await canvas('motion'));
 await page.locator('#motion [data-jump="-1"]').click();
 assert.equal(await track.inputValue(),'88');
 await page.locator('#motion [data-jump="1"]').click();
 await page.locator('#motion select').selectOption('1');
 const toggle=page.locator('#motion [data-go]');
 await toggle.click();
 await page.waitForFunction(()=>document.querySelector('#motion input').valueAsNumber>=28,{},{timeout:5000});
 await toggle.click();
 const paused=await track.inputValue();
 assert(Number(paused)>=28&&Number(paused)<89);
 const rifle=await canvas('motion');
 await page.locator('#motion [data-pick="1"]').click();
 assert.equal(paused,await track.inputValue());
 assert.notEqual(rifle,await canvas('motion'));
 await page.locator('#motion').screenshot({path:'work/handoff/motion'+width+'.png'});
 await track.focus();await track.press('End');await track.press('ArrowLeft');await toggle.click();
 await page.waitForFunction(()=>document.querySelector('#motion [data-go]').textContent==='重播',{},{timeout:3000});
 assert.equal(await track.inputValue(),'89');
 assert.equal(await page.evaluate(()=>document.body.scrollWidth),width);
 await page.locator('#s1 a[href="#s2"]').first().click();assert(page.url().endsWith('#s2'));
 for(const shot of await page.locator('figure .shot').all()){
   const alt=await shot.locator('img').getAttribute('alt');
   await shot.click();assert(await page.locator('dialog').isVisible());
   assert.equal(await page.locator('dialog img').getAttribute('alt'),alt);
   assert(await page.locator('dialog img').evaluate(img=>img.complete&&img.naturalWidth>0));
   await page.keyboard.press('Escape');assert(!(await page.locator('dialog').isVisible()));
 }
 for(const i of [1,2,0]){
   await page.locator('[data-set="'+i+'"]').click();
   assert.equal(await page.locator('.experiment [aria-pressed=true]').count(),1);
   assert.equal(await page.locator('.experiment .reading:not(.legend):visible').count(),[6,4,6][i]);
   assert.equal(await page.locator('#series-'+i+' .readline').isVisible(),true);
   assert.equal(await page.evaluate(()=>document.body.scrollWidth),width);
 }
 await page.locator('.experiment').screenshot({path:'work/handoff/compare'+width+'.png'});
 await page.locator('.src').first().click();assert.equal(await page.locator('#ref').innerText(),'启动.cmd');await page.locator('#close').click();
 assert.deepEqual(errors,[]);await page.close()
 }}finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1})