'use strict';
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const url=require('node:url');
const {chromium}=require('playwright');
(async()=>{
 const browser=await chromium.launch({channel:'msedge',headless:true});
 try{
  const page=await browser.newPage({viewport:{width:1600,height:1020},locale:'zh-CN'});
  const errors=[];
  page.on('pageerror',e=>errors.push(e.message));
  await page.goto(url.pathToFileURL(path.resolve(__dirname,'../../docs/行军与掩护回测.html')).href);
  await page.waitForFunction(()=>[...document.querySelectorAll('video')].every(v=>v.readyState>=2));
  const v=()=>page.evaluate(()=>[...document.querySelectorAll('video')].map(v=>({time:v.currentTime,duration:v.duration,w:v.videoWidth,h:v.videoHeight,paused:v.paused,ready:v.readyState})));
  for(const video of await v()){
   assert.equal(video.w,1440);assert.equal(video.h,900);assert.ok(Math.abs(video.duration-38.117647)<.02);
  }
  assert.equal(await page.locator('#duels tr').count(),20);
  assert.equal(await page.locator('#fixed tr').count(),11);
  await page.locator('[data-tick="134"]').click();
  await page.waitForFunction(()=>[...document.querySelectorAll('video')].every(v=>!v.seeking && v.readyState>=2 && v.currentTime>24));
  await page.screenshot({path:path.join(__dirname,'review.png')});
  await page.click('#play');
  await page.waitForFunction(()=>document.querySelector('video').currentTime>24.85);
  await page.click('#play');
  let videos=await v();
  assert.ok(videos.every(q=>q.paused));
  const drift=Math.abs(videos[0].time-videos[1].time);
  assert.ok(drift<.13,'playback drift '+drift);
  await page.click('#slow');
  await page.click('[data-val="new"]');
  assert.ok(!await page.locator('#original').isVisible());
  await page.click('#restart');
  await page.click('#play');
  await page.waitForFunction(()=>[...document.querySelectorAll('video')].every(v=>v.currentTime>.28 && v.playbackRate<.65));
  await page.click('#play');
  await page.click('[data-val="both"]');
  await page.click('[data-val="west"]');
  assert.match(await page.locator('#pairCount').textContent(),/8 组/);
  await page.click('[data-val="all"]');
  assert.match(await page.locator('#pairCount').textContent(),/32 组/);
  assert.equal(await page.locator('#components tr').count(),8);
  assert.equal(await page.locator('#components .chosen td:nth-child(2)').textContent(),'5.92%');
  await page.click('#guide summary');
  for (const name of ['group-roster','roster-mixed','roster-aggregate','probe','probe-limits','roster']){
   await page.click('#shots [data-val="'+name+'"]');
   await page.locator('#example').evaluate(img=>img.decode());
   assert.equal(await page.locator('#example').evaluate(img=>img.naturalWidth),1440);
   assert.ok((await page.locator('#large').getAttribute('href')).endsWith(name+'.png'));
   assert.ok((await page.locator('#hint').textContent()).length>20);
  }
  await page.setViewportSize({width:410,height:864});
  assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),'mobile overflow');
  assert.equal(await page.locator('#error').textContent(),'');
  assert.deepStrictEqual(errors,[]);
  let result={drift,videos,games:40,fields:32,errors};
  fs.writeFileSync(path.join(__dirname,'review-check.json'),JSON.stringify(result,null,1));
  console.log(result);
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
