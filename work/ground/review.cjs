'use strict'
// Package genuine, paired Godot readbacks. No reprojection, enhancement or
// repainting. Both layers of the wipe are pixel-exact at the original size.
const fs=require('node:fs'),path=require('node:path'),sharp=require('sharp')
const root=path.resolve(__dirname,'../..')
const dest=path.join(root,'outputs/地表细节')
const data=path.join(__dirname,'local/proof')
const maps=JSON.parse(fs.readFileSync(path.join(root,'godot/assets/battlefields.json')))
const scenes=[
 ['highway',6,'货运干道','沿坦克左侧看过去，能分辨沥青骨料、车轮压痕、褪色的中线与分段路缘。',51,49],
 ['yard',6,'维修车场','坦克和步兵的脚下有混凝土板缝、磨损的车位线，还有车轮转弯留下的弧形擦痕。',52,50],
 ['sidings',6,'铁路侧线','看两条钢轨之间的木枕和扣件，旁边的碎石道床会逐渐过渡到裸地。',51,56],
 ['wheat',1,'收割后的田地','庄稼、短茬和机械碾过的沟沿着每块田的播种方向排列。',50,48],
 ['dirt',1,'田间土路','观察两条深色车辙。田块方向改变时，幼苗的排列也跟着变化。',49,47],
 ['village',1,'村镇巷道','居民区保留暖色铺地。接缝和碎屑会在房屋周围露出来，停车格只出现在货场硬地。',51,53],
 ['wood',2,'林缘山坡','越过土路往坡上看，草皮、林下落叶和泥土之间露出层状碎岩。',56,49],
 ['river',2,'渡口桥面','桥面上的伸缩缝横穿车道，栏杆下是独立的水面，近岸能看到浅滩。',50,49],
 ['marsh',6,'运河浅滩','水色随深度变化，沿岸有淤泥、湿石和零星细浪。',52,62],
 ['rough',3,'风蚀山脊','从背风坡看向右侧的岩壁，雪壳、风纹和裸岩沿坡度逐渐过渡。',71,50],
 ['snow',4,'西城雪地','以步兵和履带作参照，雪面有起伏的硬壳、露出雪面的草根和小石。',52,52],
 ['ridge',5,'冬季湖岸','沿着弧形湖岸看，雪线从浅水一直延伸至山脚。',62,47],
 ['far',6,'指挥视距','两次实机截图的每个像素都相同。远处继续使用原有地图，拉近镜头后才逐步出现新材质。',50,49]
]
const shots=['previous','ground']
function read(folder,key){return path.join(root,'work/delivery/qa-'+folder+'/ground/'+key+'.png')}
async function pack(){
 fs.mkdirSync(dest,{recursive:true})
 fs.mkdirSync(data,{recursive:true})
 const catalogue=[]
 const log=fs.readFileSync(path.join(root,'work/delivery/qa-ground/run.log'),'utf8')
 if(!/GROUND checks \d+ scenes 24 failures 0/.test(log))throw Error('Missing current readbacks')
 let total=0
 for(const [key,n,title,note,fx,fy]of scenes){
  const camera=new RegExp('MATERIAL '+key+' land [0-9]+ zoom ([\\d.]+) ').exec(log)
  if(!camera)throw Error('Missing camera '+key)
  const files=shots.map(name=>read(name,key))
  let raw=null
  const imgs=[]
  for(const file of files){
   const source=sharp(file).removeAlpha()
   const {width,height}=await source.metadata()
   if(width!==1280||height!==720)throw Error('Frame size')
   const bytes=await source.clone().raw().toBuffer()
   if(raw&&raw.equals(bytes)!==(key==='far'))throw Error('Unexpected match '+key)
   raw=bytes
   if(key==='far'&&imgs.length)continue
   const encoded=await source.webp({lossless:true,effort:3}).toBuffer()
   if(!bytes.equals(await sharp(encoded).raw().toBuffer()))throw Error('Lossy capture '+key)
   total+=encoded.length
   imgs.push(encoded.toString('base64'))
  }
  const thumb=await sharp(files[1]).resize(220,124).webp({quality:88}).toBuffer()
  catalogue.push({key,n,title,note,fx,fy,map:maps[n-1].title,zoom:Number(camera[1]),imgs,thumb:thumb.toString('base64')})
  if(['yard','highway','wheat','marsh'].includes(key))fs.copyFileSync(files[1],path.join(dest,title+'.png'))
 }
 const html=fs.readFileSync(path.join(__dirname,'viewer.html.in'),'utf8').replace('/*SCENES*/',()=>JSON.stringify(catalogue))
 fs.writeFileSync(path.join(dest,'SMOG-地表对照.html'),html)
 console.log(catalogue.length,'paired scenes;',total,'bytes, lossless')
}
pack().catch(e=>{console.error(e);process.exitCode=1})
