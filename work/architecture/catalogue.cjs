'use strict'
// Assemble an index of the actual sprites used in the classic renderer.
// The labels come from the same table as the in-game Alt inspection.
const path=require('node:path'),fs=require('node:fs'),sharp=require('sharp')
const root=path.resolve(__dirname,'../..'),art=path.join(root,'godot/assets/lod')
const conditions=fs.readFileSync(path.join(root,'godot/view/conditions.gd'),'utf8')
const names=Array.from(conditions.match(/const BUILDINGS:=\[([^\]]+)/)[1].matchAll(/"([^"]+)"/g),m=>m[1])
if(names.length!==27)throw Error('Missing house labels')
names.push('屋面破损','局部坍塌','废墟','弃置轿车','烧毁轿车','侧翻旅行车','厢式货车','平板货车','客车')
const w=1712,h=1802,margin=64,cell=264,row=252,head=166
const paper='#222a2a',chalk='#ede8d2',muted='#acb8aa',amber='#efab5f',blue='#92bfbd'
const panels=[],ink=[],sprites=[]
const rect=(x,y,width,height,c,opacity=1)=>'<rect x="'+x+'" y="'+y+'" width="'+width+'" height="'+height+'" fill="'+c+'" opacity="'+opacity+'"/>'
function text(x,y,t,size,c=chalk,bold=400,font='Microsoft YaHei',extra=''){
 ink.push('<text x="'+x+'" y="'+y+'" font-size="'+size+'" font-weight="'+bold+'" font-family="'+font+'" fill="'+c+'" '+extra+'>'+t+'</text>')
}
function svg(parts){return Buffer.from('<svg xmlns="http://www.w3.org/2000/svg" width="'+w+'" height="'+h+'">'+parts.join('')+'</svg>')}
function diamond(cx,cy,x,y,c,opacity){
 return '<path d="M '+(cx-x)+' '+cy+' l '+x+' '+(-y)+' l '+x+' '+y+' l '+(-x)+' '+y+' z" fill="'+c+'" opacity="'+opacity+'"/>'
}
async function build(){
 panels.push(rect(0,0,w,h,paper),rect(margin,43,13,80,amber))
 text(97,114,'SMOG',86,chalk,800,'Arial','letter-spacing="2"')
 text(400,108,'街区图鉴',42,chalk,700)
 text(w-margin,76,'27 种建筑　 /　 3 个受损阶段　 /　 6 种民用车残骸',25,muted,400,'Microsoft YaHei','text-anchor="end"')
 text(w-margin,118,'FIELD  RECOGNITION     /     01',21,amber,700,'Consolas','text-anchor="end" letter-spacing="2"')
 panels.push(rect(margin,head-7,6*cell,2,muted,.57))
 const atlas=await sharp(path.join(art,'objects.png')).ensureAlpha().raw().toBuffer()
 const cars=await sharp(path.join(art,'roadside.png')).ensureAlpha().raw().toBuffer()
 for(let i=0;i<36;i++){
  const isCar=i>=30,isDamage=i>=27&&!isCar
  const x=margin+i%6*cell,y=head+Math.floor(i/6)*row,cx=x+cell/2
  const color=isCar?blue:isDamage?amber:muted
  const sprite=isCar?(i-30)*24+[0,0,12,0,0,0][i-30]:(isDamage?28+23+68*(i-26):28+i)
  const cols=isCar?12:16,src=isCar?cars:atlas
  const pixels=Buffer.alloc(128*128*4)
  let lx=128,ly=128,rx=0,ry=0
  for(let v=0;v<128;v++){
   const ofs=(sprite%cols*128+(Math.floor(sprite/cols)*128+v)*128*cols)*4
   src.copy(pixels,v*512,ofs,ofs+512)
   for(let u=0;u<128;u++)if(pixels[(u+v*128)*4+3]>7){
    lx=Math.min(lx,u);ly=Math.min(ly,v);rx=Math.max(rx,u);ry=Math.max(ry,v)
   }
  }
  if(lx>=rx||ly>=ry)throw Error('Empty image '+i)
  const content=await sharp(pixels,{raw:{width:128,height:128,channels:4}}).extract({left:lx,top:ly,width:rx-lx+1,height:ry-ly+1}).resize((rx-lx+1)*2,(ry-ly+1)*2,{kernel:sharp.kernel.nearest}).png().toBuffer()
  const cy=y+156
  panels.push(rect(x+1,y+1,cell-2,row-2,isCar?'#2a3837':isDamage?'#39362f':'#303937'))
  for(let j=0;j<3;j++){
   const dx=(isCar?123:108)-j*4
   panels.push(diamond(cx,cy,dx,dx*.438,j===2?'#171d1c':'#54605a',.22+j*.14))
  }
  const top=Math.floor(y+205-(ry-ly+1)*2-(isCar&&i!==35?10:0))
  sprites.push({input:content,left:cx-(rx-lx+1),top:Math.max(y+2,top)})
  const symbol=isCar?'V':isDamage?'D':'H'
  const id=String(isCar?i-29:isDamage?i-26:i+1).padStart(2,'0')
  text(i===35?x+cell-48:x+14,y+29,symbol+id,18,color,700,'Consolas')
  text(cx,y+237,names[i],23,isDamage?amber:chalk,500,'Microsoft YaHei','text-anchor="middle"')
 }
 panels.push(rect(margin,head+6*row+8,cell*6,2,muted,.43))
 text(margin,1740,'按住 Alt 指向建筑，可查看名称、损伤与驻军。',24,chalk)
 text(w-margin,1740,'D01–D03 为维修车库受损后的形态',22,muted,400,'Microsoft YaHei','text-anchor="end"')
 const dest=path.join(root,'outputs/街区与战损')
 fs.mkdirSync(dest,{recursive:true})
 const final=path.join(dest,'建筑与车辆图鉴.png')
 await sharp(svg(panels)).composite([...sprites,{input:svg(ink)}]).png().toFile(final)
 console.log(final)
}
build().catch(err=>{console.error(err);process.exitCode=1})
