const {chromium}=require("playwright"),path=require('path'),{pathToFileURL}=require('url');
(async()=>{
 const browser=await chromium.launch({executablePath:'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',headless:true});
 try{
 let p=await browser.newPage({deviceScaleFactor:1.75,viewport:{width:+process.argv[2]||1440,height:+process.argv[3]||900}});
 p.on('pageerror',e=>console.log(e));p.on('console',m=>console.log(m.text()));
 await p.goto(pathToFileURL(path.resolve(__dirname,'沙盘测试.html')).href);
 let snap=async(name='preview'+process.argv[4])=>{await p.waitForTimeout(120);await p.waitForFunction(()=>detailReady&&!detailFailed,null,{timeout:18000});await p.waitForTimeout(120);await p.screenshot({path:__dirname+'/'+name+'.png'})};
 await snap();if(process.argv[4])await require('./'+process.argv[4]+'.cjs')(p,snap)
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1})


