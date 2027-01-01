// Pre-render the independent paper/cork set once. No menu text or controls in this image.
const {chromium}=require('playwright'),fs=require('node:fs'),path=require('node:path')
const dir=path.resolve(__dirname,'../main_menu')
const read=name=>fs.readFileSync(path.join(dir,name),'utf8')
const photos=Object.fromEntries(['gulf','troops','flight','wreck','convoy'].map(key=>[key,'data:image/jpeg;base64,'+fs.readFileSync(path.join(dir,'archive',key+'.jpg')).toString('base64')]))
;(async()=>{
 const b=await chromium.launch({channel:'msedge',headless:true})
 try{
  const p=await b.newPage({viewport:{width:1600,height:1000},deviceScaleFactor:2.5})
  await p.setContent('<style>'+read('menu.css')+'#tube{--s:1;--w0:1600px;--h0:1000px}.collage{filter:none}.fade,.tracking{display:none}.board{top:38px;left:477px;transform:rotate(-4deg)}.portrait{transform:rotate(8deg)}.tag{font-size:19px}</style><div id="tube" class="home"><div id="still"></div></div><script>const photos='+JSON.stringify(photos)+';'+read('wall.js')+'\nhangBoard()</script>')
  await p.evaluate(()=>Promise.all([...document.images].map(im=>im.decode())))
  await p.screenshot({path:path.join(__dirname,'board.jpg'),quality:94})
 }finally{await b.close()}
})()
