const {chromium}=require("playwright"),path=require("path"),{pathToFileURL}=require('url');
const file=path.resolve(__dirname,'../../outputs/战场重制/超分对照.html');
(async()=>{
 const b=await chromium.launch({executablePath:'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',headless:true});
 try{
 const p=await b.newPage({viewport:{width:1280,height:1000}});
 const errors=[];p.on("pageerror",err=>errors.push(err.message));
 await p.goto(pathToFileURL(file).href);
 for(const name of ['NIS','SGSR 1','FSR 1']){
  await p.getByRole('button',{name,exact:true}).click();
  for(const preset of ['质量','性能']){
   await p.getByRole('button',{name:preset,exact:true}).click();
   await p.evaluate(()=>document.getElementById('test').decode());
   if((await p.locator('#right').innerText())!==name+' '+preset)throw Error('method');
   if(await p.locator('#quality tr').count()!==4 || await p.locator('#quality tr.sel td:first-child').innerText()!==name+' 质量')throw Error('incorrect quality trials');
  }
 }
 await p.getByText('放大两倍',{exact:true}).click();
 await p.locator('#slider').focus();await p.keyboard.press("ArrowLeft");
 const clip=await p.locator('#wipe').evaluate(el=>getComputedStyle(el).clipPath);
 if(!clip.includes("49.9%")) throw Error(clip);
 await p.getByText('分界线居中',{exact:true}).click();
 for(const backend of ['DirectX 12','Vulkan','OpenGL']){
  await p.getByRole('button',{name:backend,exact:true}).click();
  if(await p.locator('#rows tr').count()!==7)throw Error('missing rows');
  if(await p.locator('#battles tr').count()!==3 || await p.locator('#battles tr.sel td:first-child').innerText()!==backend || !(await p.locator('#samples').innerText()).startsWith(backend+' '))throw Error('incorrect live trials');
 }
 for(const res of ['2560 × 1600','1440 × 900']){
  await p.getByRole('button',{name:res,exact:true}).click();
  if(!(await p.locator('#desc').innerText()).startsWith('风暴渡口，'+res))throw Error('incorrect resolution');
 }
 await p.getByRole('button',{name:'质量',exact:true}).click();
 await p.getByRole('button',{name:'SGSR 1',exact:true}).click();
 await p.getByRole('button',{name:'恢复全图'}).click();
 await p.locator('#test').evaluate(el=>el.decode());
 await p.screenshot({path:path.join(__dirname,'compare-preview.png')});
 await p.screenshot({path:path.join(__dirname,'compare-full.png'),fullPage:true});
 for(const w of [1440,1024,640,395]){
  await p.setViewportSize({width:w,height:900});
  if(await p.evaluate(()=>document.documentElement.scrollWidth>innerWidth)) throw Error('overflow '+w);
 }
 if(errors.length)throw Error(errors.join(','));
 console.log("Viewer checked: 6 modes, 3 backends, 2 measured resolutions, 4 widths, drag, reset and zoom.");
 }finally{await b.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
