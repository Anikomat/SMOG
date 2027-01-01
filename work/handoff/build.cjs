// From the repository root: node work/handoff/build.cjs
// Use one current source. Never concatenate historical experiments into the handoff.
const fs = require('node:fs')
const path = require('node:path')
const {pathToFileURL} = require('node:url')
const root = path.resolve(__dirname, '../..')
const source = path.join(root, 'docs/00-SMOG设计与交接.md')
const dest = path.join(root, 'outputs/交接/SMOG.html')
const template = fs.readFileSync(path.join(__dirname, 'reader.html'), 'utf8')
const esc = value => value.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;')

async function build(){
  const paths = [__dirname,path.resolve(process.execPath,'../..')]
  const {marked} = await import(pathToFileURL(require.resolve('marked',{paths})).href)
  const [intro,...chapters] = fs.readFileSync(source,'utf8').replaceAll('\r','').trim().split(/^## /m)
  if(!intro.startsWith('# SMOG\n') || !chapters.length) throw Error('Missing handoff heading or chapters')
  const names = chapters.map(s => s.split('\n')[0].trim())
  if(new Set(names).size !== names.length) throw Error('Duplicate chapter')
  const refs = new Set()
  const number = i => String(i+1).padStart(2,'0')
  function render(md){
    return marked.parse(md).replace(/<a href="([^"]+)">([\s\S]*?)<\/a>/g, (all,href,label) => {
      const [rel,anchor] = decodeURIComponent(href).split('#')
      if(!rel){
        const id = names.indexOf(anchor)
        if(id < 0) throw Error('Missing chapter '+href)
        return '<a href="#s'+id+'">'+label+'</a>'
      }
      const file = path.resolve(path.dirname(source),rel)
      const key = path.relative(root,file).replaceAll('\\','/')
      if(key.startsWith('..') || path.isAbsolute(key) || !fs.existsSync(file)) throw Error('Missing '+key)
      refs.add(key)
      const address = path.relative(path.dirname(dest),file).replaceAll('\\','/') + (anchor ? '#'+anchor : '')
      return '<a class="src" href="'+esc(encodeURI(address))+'" title="'+esc(key)+'" target="_blank" rel="noopener">'+label+'</a>'
    })
  }
  const nav = names.map((n,i)=>'<a href="#s'+i+'"><b>'+number(i)+'</b>'+esc(n)+'</a>').join('\n')
  const body = chapters.map((s,i)=>'<section id="s'+i+'"><h2><span>'+number(i)+'</span>'+esc(names[i])+'</h2>'+
      render(s.slice(s.indexOf('\n'))) +'</section>').join('\n')
  const html = template.replace('@@nav',()=>nav).replace('@@intro',()=>render(intro)).replace('@@body',()=>body)
  if(/@@\w+|<img |<script src=/.test(html)) throw Error('Handoff must be self-contained')
  fs.mkdirSync(path.dirname(dest),{recursive:true})
  fs.writeFileSync(dest,html)
  console.log(names.length,'chapters,',refs.size,'local references,',Buffer.byteLength(html),'bytes')
}
build().catch(error=>{console.error(error);process.exitCode=1})
