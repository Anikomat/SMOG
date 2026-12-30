'use strict'
// Build native graphs with the same frontend that will reopen them. The prompt
// that comes back must match the production API graph, without the _meta labels.
const fs=require('node:fs')
const path=require('node:path')
const assert=require('node:assert/strict')
const {chromium}=require('playwright')
const home=path.join(__dirname,'local')
const cache=path.join(home,'workflows')
const recipes=JSON.parse(fs.readFileSync(path.join(cache,'recipes.json'),'utf8'))
const readOnly=process.argv.includes('--published')
const root=readOnly?path.resolve(__dirname,'../../outputs/兵牌'):path.join(home,'library')
const target='http://127.0.0.1:8193/'
const verifyOnly=process.argv.slice(2).filter(x=>!x.startsWith('--'))
const roles=new Set(verifyOnly)
assert(roles.size===recipes.filter(x=>roles.has(x.key)).length)

const tabs=[
  ['#2b6157','#163331'],['#3a5574','#1b2d41'],['#87643a','#3a2e23']
]
const fields={
  1:[40,96,348,106,'底模 · SDXL Base'],
  2:[435,96,439,254,'正向 · 构图与镜头'],
  3:[435,431,439,226,'负向 · 排除文字与多车'],
  4:[40,354,348,315,'初稿 · 颜色与体积'],
  5:[40,808,348,315,'轮廓参考'],
  6:[435,909,439,110,'Canny · 提取边缘'],
  7:[435,750,439,68,'ControlNet · Canny SDXL'],
  8:[918,395,327,217,'ControlNet · 姿态约束'],
  9:[918,776,327,155,'潜空间'],
  10:[1295,149,335,295,'采样 · 构图'],
  11:[1295,534,335,71,'解码 · 构图'],
  12:[1295,788,335,310,'保存构图'],
  13:[1295,666,335,43,'印样 · RGB 8'],
  14:[1778,98,421,99,'Qwen Image 2.1 · Turbo'],
  15:[1778,310,421,129,'Qwen · 文字与图像'],
  16:[1778,930,421,79,'Qwen · VAE'],
  18:[2247,312,490,679,'精修提示词 · 光线、材质与涂装'],
  19:[2247,98,490,108,'Qwen · 采样缓存'],
  20:[2787,98,338,297,'采样 · 拟真'],
  21:[2787,536,338,77,'解码 · 拟真'],
  22:[2787,743,338,343,'保存拟真原图'],
  23:[3268,548,378,238,'像素化 · 线条、曝光、对比与饱和'],
  24:[3697,98,358,341,'大图 · 144 × 82'],
  25:[3697,542,358,313,'侧栏 · 60 × 34'],
  26:[3268,939,787,373,'检查 · 两档像素图']
}
const single={
  21:[40,96,445,389,'拟真底稿 · 可换入自己的 1024 × 576 PNG'],
  23:[538,99,400,243,fields[23][4]],
  24:[995,97,374,278,fields[24][4]],
  25:[995,467,374,286,fields[25][4]],
  26:[40,572,895,381,fields[26][4]]
}
function design(data,mode,card){
  const quick=mode==='ink'
  const unit=card[mode]['23'].inputs.unit
  const group=(id,title,bounding)=>({id,title,bounding,color:tabs[id-1][0],font_size:30,flags:{}})
  // Preserve the backend's real widget order (including dynamic Qwen references).
  data.groups=quick?[group(3,'SMOG     /     '+unit+'     ·     双尺寸兵牌',[0,-32,1415,1035])]:[
    group(1,'01     /     '+unit+'     ·     控制构图',[0,-32,1672,1205]),
    group(2,'02     /     拟真精修',[1734,-32,1435,1205]),
    group(3,'03     /     双尺寸兵牌',[3228,-32,870,1395])
  ]
  for(const n of data.nodes){
    const [x,y,w,h,title]=(quick?single:fields)[n.id]
    n.pos=[x,y];n.size=[w,h];n.title=title
    const side=quick?2:n.id<=13?0:n.id<=22?1:2
    n.color=tabs[side][0];n.bgcolor=tabs[side][1]
    if(n.type==='KSampler')n.widgets_values[1]='fixed'
  }
  const addNote=(title,pos,size,text)=>{
    data.nodes.push({id:++data.last_node_id,type:'Note',pos,size,flags:{},order:data.nodes.length,
      mode:0,inputs:[],outputs:[],properties:{},widgets_values:[text],title,color:'#465362',bgcolor:'#243343'})
  }
  if(!quick){
    addNote('A     /     如何重新取景',[918,987],[327,136],'更换轮廓参考或调整 ControlNet 强度。采样种子默认固定。这个工作流只会另存新图。')
    addNote('B     /     如何改变气氛',[1778,562],[421,234],'右边的英文提示词决定光线、材质与环境。先改第一栏。\n\n如果只想调整明暗、墨线与颜色，可单独打开这张牌的 ink.json，不用再次运行扩散模型。')
    addNote('C     /     保留游戏原件',[3268,96],[378,329],'拟真图经过前景分割后，按两种分辨率分别推理。\n\n增减 ink 观察边线，调整 exposure 改变亮度。contrast 和 saturation 控制对比与饱和度。\n\n下方的并排放大图方便检查细节。正式文件为右侧两幅小图。')
  }else{
    addNote('SMOG     /     修改一张牌',[538,414],[400,98],'只需调上方四个参数。另存两张原生尺寸图，左下是放大对照。')
    addNote('保留游戏原件',[995,835],[374,118],'默认使用选定型号的原画。新图保存在制图目录 output/SMOG 下。')
  }
  data.extra.ds=quick?{scale:0.68,offset:[250,201]}:{scale:0.30,offset:[230,477]}
  return data
}
async function build(){
  const browser=await chromium.launch({channel:'msedge',headless:true})
  try{
    const page=await browser.newPage({viewport:{width:1720,height:970}})
    const errors=[]
    await page.route('**/*',r=>/^https?:/.test(r.request().url())&&!r.request().url().startsWith(target)?r.abort():r.continue())
    page.on('pageerror',e=>errors.push(e.message.slice(0,200)))
    await page.goto(target,{waitUntil:'domcontentloaded'})
    await page.waitForFunction(()=>window.app?.graph)
    const roundtrip=path.join(cache,'roundtrip')
    fs.mkdirSync(roundtrip,{recursive:true})
    let total=0
    for(const card of recipes){
      if(roles.size&&!roles.has(card.key))continue
      for(const m of ['ink','full']){
        const file=path.join(root,card.path,m==='ink'?'ink.json':'workflow.json')
        const api=card[m]
        let saved
        if(readOnly){
          saved=JSON.parse(fs.readFileSync(file,'utf8'))
        }else{
          const native=await page.evaluate(async prompt=>{
            await app.loadApiJson(prompt)
            return (await app.graphToPrompt()).workflow
          },api)
          saved=design(native,m,card)
        }
        for(const n of saved.nodes)if(n.type==='KSampler')assert.equal(n.widgets_values[1],'fixed')
        const actual=await page.evaluate(async w=>{
          await app.loadGraphData(w,true,true)
          const {output}=await app.graphToPrompt()
          for(const step of Object.values(output))delete step._meta
          return output
        },saved)
        assert.deepEqual(actual,api,card.key+' / '+m)
        if(!readOnly)fs.writeFileSync(file,JSON.stringify(saved,null,2)+'\n')
        fs.writeFileSync(path.join(roundtrip,card.key+'_'+m+'.json'),JSON.stringify(actual))
        if(card.key==='1_2'){
          await page.waitForTimeout(380)
          await page.screenshot({path:path.join(cache,'editor-'+m+'.png')})
        }
        assert.deepEqual(errors,[])
        ++total
      }
      if(total%24===0){
        console.log(total,'reloaded')
        if(total<144){
          await page.reload({waitUntil:'domcontentloaded'})
          await page.waitForFunction(()=>window.app?.graph)
        }
      }
    }
    assert(total)
    console.log('Native workflow roundtrip OK',total)
  }finally{await browser.close()}
}
build().catch(e=>{console.error(e);process.exitCode=1})
