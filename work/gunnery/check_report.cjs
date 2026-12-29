const {chromium}=require('playwright');
const path=require('path'),{pathToFileURL}=require('url');
(async()=>{
 const browser=await chromium.launch({channel:'msedge',headless:true,args:['--disable-extensions','--disable-gpu','--no-first-run']})
 try{
 const page=await browser.newPage({viewport:{width:1440,height:960}});
 const errors=[];
 page.on('pageerror',e=>errors.push(String(e)));
 page.on('requestfailed',r=>errors.push(r.url()));
 const src=pathToFileURL(path.resolve(__dirname,'../../outputs/行进间射击/训练回测.html')).href;
 await page.goto(src,{waitUntil:'load'});
 if(errors.length) throw Error(errors.join(' '));
 await page.screenshot({path:path.join(__dirname,'render/report.png')});
 const initial=await page.locator('.weapon strong').allTextContents();
 if(initial.join()!=["80%","23%","74%"].join()) throw Error(initial);
 const w=await page.locator('#sku option').count();
 for (let i=1;i<w;i++){
    await page.selectOption('#sku',{index:i});
    if(!(await page.locator('.weapon').count())) throw Error('empty option '+i)
 }
 await page.locator('#models button').last().click();
 const first=await page.locator('.weapon strong').allTextContents();
 for(const key of await page.locator('#motions button').all()) await key.click();
 await page.locator('#motions button').first().click();
 const stopped=await page.locator('.weapon strong').allTextContents();
 if(stopped.some(v=>v!=='100%') || !first.includes('67%'))throw Error('bad selector');
 for(const key of await page.locator('#cuts button').all()) await key.click();
 if(await page.locator('#breakdown tr').count()!==3 ||await page.locator('#duels tr').count()!==4) throw Error("incomplete");
 for(const width of [1440,1050,790,390,340]){
  await page.setViewportSize({width,height:960});
  let result=await page.evaluate(()=>[document.documentElement.scrollWidth,[...document.images].every(i=>i.complete&&i.naturalWidth>0),document.body.innerText.includes("NaN")]);
  if(result[0]>width||!result[1]||result[2]) throw Error('layout '+width+' '+result);
  if(width==390) await page.screenshot({path:path.join(__dirname,'render/mobile.png')});
 }
 if(errors.length)throw Error(errors.join(' '));
 console.log('REPORT OK',initial,w-1,'weapons platforms / 5 viewports')
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exit(1)})