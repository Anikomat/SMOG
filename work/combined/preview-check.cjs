const {chromium}=require('playwright'),{pathToFileURL}=require('url'),path=require('path');
(async()=>{const b=await chromium.launch({channel:'msedge',headless:true});
try{const p=await b.newPage({viewport:{width:1420,height:927}}),errors=[];
p.on('pageerror',e=>errors.push(e.message));
await p.goto(pathToFileURL(path.resolve('outputs/画面对比/像素细节.html')).href);
for(const light of ['-squall','-snow','-night','']) {
await p.click('[data-light="'+light+'"]');
for(const i of '1234567'){
await p.keyboard.press(i);
await p.waitForFunction(()=>ready&&images.every(im=>im.naturalWidth===1440));
}
if(!await p.evaluate((s)=>images.every(im=>im.src.endsWith(s+'1400.png')),light))errors.push('condition '+light)
}
await p.screenshot({path:'work/combined/preview.png'});
for(const width of [1440,852,411]){
 await p.setViewportSize({width,height:840});
 for(const button of ['0','100','43']){
  await p.click('[data-cut="'+button+'"]');
  if((await p.evaluate(()=>slider))!=button)errors.push('switch');
 }
 let rect=await p.locator('#scene').boundingBox();
 await p.mouse.move(rect.x+rect.width*.43,rect.y+100);await p.mouse.down();await p.mouse.move(rect.x+rect.width*.85,rect.y+105);await p.mouse.up();
 if(!await p.evaluate(()=>slider>84&&slider<86&&document.documentElement.scrollWidth<=innerWidth))errors.push('drag/width '+width);
} console.log('preview 28 pairs 3 sizes',errors);process.exitCode=errors.length?1:0;
}finally{await b.close()}})()