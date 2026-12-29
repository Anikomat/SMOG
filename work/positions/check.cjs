const {chromium}=require('playwright');
const assert=require('node:assert/strict'), fs=require('node:fs'), path=require('node:path'),{pathToFileURL}=require('node:url');
(async()=>{
 const preview=process.argv.includes('--preview');
 const browser=await chromium.launch({channel:'msedge',headless:true,args:['--disable-extensions','--disable-gpu','--no-first-run']});
 try{
  const p=await browser.newPage({viewport:{width:1440,height:940}});
  const issues=[];
  p.on('pageerror',e=>issues.push(String(e)));
  p.on('requestfailed',r=>{if(!String(r.failure()?.errorText).includes('ABORTED'))issues.push(r.url()+' '+r.failure()?.errorText)});
  const file=path.resolve(__dirname,preview?'preview.html':'../../outputs/射击阵地/训练回测.html');
  await p.goto(pathToFileURL(file).href,{waitUntil:'load'});
  if(issues.length)throw Error(issues.join(' '));
  await p.waitForFunction(()=>document.getElementById('film').readyState>=2,null,{timeout:8000});
  const stats=await p.evaluate(()=>[film.videoWidth,film.videoHeight,film.duration,document.querySelector('#top').innerText]);
  console.log('video, metrics',stats);
  assert.deepEqual(stats.slice(0,3),[1536,432,12]);
  assert(stats[3].includes('47.17%'));
  await p.screenshot({path:path.join(__dirname,'render/report.png')});
  await p.locator('#analysis summary').click();
  for (const k of [0,1,2]) {
    await p.locator('#chapters button[data-k="'+k+'"]').click();
    await p.waitForFunction(i=>film.currentTime>=i*4&&!film.paused&&!film.seeking,k,{timeout:6000});
    await p.evaluate(()=>film.pause());
    assert.equal(await p.locator('#chapters button[aria-pressed=true][data-k]').getAttribute('data-k'),String(k));
    const expectedChoice=['A 点短停','B 点短停','A 点通过'][k];
    assert((await p.locator('#verdict').innerText()).includes(expectedChoice));
    assert.equal(await p.locator('#options tbody tr').count(),k===1?3:4);
    const gate=p.locator('#gate');
    await gate.focus();
    await gate.press(k===2?'Home':'End');
    assert((await p.locator('#verdict').innerText()).includes(k===2?'B 点短停':'沿原路'));
    await p.locator('#undo').click();
    assert((await p.locator('#verdict').innerText()).includes(expectedChoice));
    assert((await p.locator('#options .primary').innerText()).includes('实机'));
    if(k===1)await p.locator('#analysis').screenshot({path:path.join(__dirname,'render/logic.png')});
    const statsText=await p.locator('#readings').innerText();
    for (const expected of [['92.00%', '85.24%'],['99.35%', '95.29%'],['54.55%', '44.54%']][k])assert(statsText.includes(expected),statsText);
  }
  await p.locator('#slow').click();assert.equal(await p.evaluate(()=>film.playbackRate),.5);
  await p.locator('#slow').click();assert.equal(await p.evaluate(()=>film.playbackRate),1);
  for (const key of ['situations','mounts','roles']){
    await p.locator('#drilltabs button[data-k="'+key+'"]').click();
    assert.equal(await p.locator('#micro tbody tr').count(),{roles:6,situations:7,mounts:5}[key]);
  }
  for (const key of preview?['before']:['before','release']){
    await p.locator('#versions button[data-k="'+key+'"]').click();
    assert.equal(await p.locator('#maps tbody tr').count(),5);
    if(key==='release'){
      assert((await p.locator('#gameNote').innerText()).includes('219,523'));
      assert((await p.locator('#gameNote').innerText()).includes('208,053'));
    }
    assert.equal(await p.locator('#seeds button').count(),key==='release'?8:12);
    for(const button of await p.locator('#seeds button').all()){
      await button.click();
      assert.equal(await p.locator('#pair .game').count(),2);
      assert(await p.locator('#pair .trace').count()>=4);
    }
  }
  if(!preview){
    assert.equal(await p.locator('#cost tbody tr').count(),4);
    for(const key of ['snapshot','logic']){
      await p.locator('#timingtabs button[data-k="'+key+'"]').click();
      assert.equal((await p.locator('#cost').innerText()).includes('—'),key==='snapshot');
      for(const k of [2,5,1]){
        await p.locator('#speedtabs button[data-k="'+k+'"]').click();
        assert((await p.locator('#costnote').innerText()).includes((200/.85/k).toFixed(1)));
      }
    }
    await p.locator('#spreading summary').click();
    assert.equal(await p.locator('#waves tbody tr').count(),3);
    assert((await p.locator('#waves').innerText()).includes('586 → 213'));
    assert((await p.locator('#waves').innerText()).includes('762 → 196'));
    await p.locator('#spreading').screenshot({path:path.join(__dirname,'render/peaks.png')});
    const hrefs=await p.locator('a').evaluateAll(nodes=>nodes.map(a=>a.getAttribute('href')));
    for(const s of hrefs)if(!s.startsWith('#'))assert(fs.existsSync(path.resolve(path.dirname(file),s)),s);
  }
  for(const width of [1440,1100,881,768,490,390,340]){
    await p.setViewportSize({width,height:950});
    const a=await p.evaluate(()=>[document.documentElement.scrollWidth, /NaN|undefined|\bnull\b/.test(document.body.innerText), [...document.querySelectorAll('.metric')].some(c=>c.scrollWidth>c.clientWidth+1)]);
    assert(a[0]<=width&&!a[1]&&!a[2],'layout '+width+' '+a);
  }
  assert.deepEqual(issues,[]);
  console.log('REPORT PASS mouse, video, chapters, live scoring, keyboard, tabs, all matches, seven viewport widths');
 }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1});