let generating=false;
const styleNames=['双湖谷','双湖密林','双湖田野','旷野平原'];
function mapMeta(){
 $('newMap').innerHTML=ico('layers',16)+'<span>生成地图</span><small>'+(N/100)+' km</small>';
 $('newMap').title='地图与通行规则  N · '+(classic?'原始雾川河谷':styleNames[biome]+' · 种子 '+seed);
 $('mapName').textContent='#'+seed+' / '+N/100+'km';
 refreshDeck()
}
function randomId(){return 10000+Math.floor(Math.random()*999980000)}
function openMapPanel(){
 if(generating)return;
 modal('生成地图',`<div class="mapfields"><label>战场边长<select id="extent">${[8,16,24,32].map(n=>'<option value="'+n+'" '+(n===N/100?'selected':'')+'>'+n+' × '+n+' km</option>').join('')}</select></label>
 <label>地形<select id="style">${[...styleNames,'原始雾川'].map((n,i)=>'<option value="'+i+'" '+(i===(classic?4:biome)?'selected':'')+'>'+n+'</option>').join('')}</select></label>
 <label>种子<input type="text" maxlength="9" inputmode="numeric" id="seed" value="${seed}"></label>
 <button id="roll" class="lite">换一个</button></div>
 <div class="title" style="margin-bottom:18px"><label><input id="noBridge" type="checkbox" ${noBridge&&biome!==3?'checked':''}> 无桥地图</label><small id="passages"></small></div>
 <div class="title rules"><strong>地形移速</strong><small>相对平地 · 双方共用</small></div>
 <table id="speeds"><thead><tr><th>兵牌</th><th>平地</th><th>道路</th><th>森林</th><th>城镇</th><th>山地</th><th>桥梁</th><th>允许泅渡</th></tr></thead>
 <tbody>${spec.map((r,k)=>'<tr><th>'+r[0]+'</th>'+[0,1,2,3,4,6].map(t=>'<td>'+round(mobility[k][t]*100)+'%</td>').join('')+'<td><label><input aria-label="'+r[0]+'允许泅渡" type="checkbox" data-swim="'+k+'" '+(amphib[k]?'checked':'')+'><span></span></label></td></tr>').join('')}</tbody></table>
 <p class="note" id="settingsNote">勾选可泅渡的兵牌。其他单位和补给线走陆路或桥梁。相同地图设置与种子可重现布局。</p>
 <div class="title"><button class="lite" id="defaults">恢复通行默认值</button><small id="specs"></small></div>`);
 $('box').classList.add('mapbox');
 $('close').textContent='取消';$('close').parentNode.insertAdjacentHTML('beforeend','<button class="gold" id="generate">生成并开始新局</button>');
 function fill(){
 
 let old=$('style').value==='4',plain=$('style').value==='3';
 $('noBridge').disabled=old||plain;
 $('noBridge').parentNode.hidden=plain;
 for(let b of $('speeds').querySelectorAll('input'))b.disabled=plain;

 $('settingsNote').textContent=plain?'五处前沿、四处后方枢纽。深水湖禁行，可沿公路穿插。':'勾选可泅渡的兵牌。其他单位和补给线走陆路或桥梁。';
 if(old)$('noBridge').checked=false;
 $('passages').textContent=plain?'五处前沿 · 四处枢纽':old?'经典地图 · 三座桥':$('noBridge').checked?'中部陆桥 · 两翼可绕湖':'北部山口 · 中央桥镇 · 南部平原';
 $('extent').disabled=$('roll').disabled=$('seed').disabled=old;
 if(old){$('extent').value=8;$('seed').value=3821}
 let n=+$('extent').value;
 $('specs').textContent=n*n+' km² · 将重置本局';
 for(let el of $('speeds').querySelectorAll('input'))el.nextSibling.textContent=plain?'禁行':el.checked?round(100*mobility[+el.dataset.swim][5])+'%':'禁行'
 }
 $('noBridge').onchange=$('style').onchange=$('extent').onchange=$('speeds').onchange=fill;
 $('roll').onclick=()=>{$('seed').value=randomId()};
 $('defaults').onclick=()=>{$('speeds').querySelectorAll('input').forEach((b,i)=>b.checked=amphibDefault[i]);fill()};
 fill();
 $('generate').onclick=()=>{
 let size=+$('extent').value,id=$('seed').value.trim(),style=+$('style').value;
 if(!/^\d{1,9}$/.test(id)){$('settingsNote').textContent='请输入 1 至 9 位数字作为地图种子。';$('seed').focus();return}
 let allowed=Array.from($('speeds').querySelectorAll('input'),b=>b.checked),landOnly=$('noBridge').checked;
 generating=true;
 $('box').innerHTML='<h2>正在铺设 '+size+' × '+size+' km 战场</h2><p>生成地形、检查桥梁与通行路线…</p>';
 const previous=[N/100,seed,biome,classic,noBridge],oldRules=amphib;
 setTimeout(()=>{
 let msg='';
 try{amphib=allowed;prepare(size,+id,style===4?0:style,style===4,landOnly)}
 catch(e){console.error(e);amphib=oldRules;prepare(...previous);msg='地图未通过通行检查，已恢复之前的地形'}
 generating=false;$('box').classList.remove('mapbox');$('modal').hidden=true;
 reset();signature='';opening();selectTool('move');switchTab(false);mapMeta();hud();last=performance.now();acc=0;
 report('地图 '+seed+' · '+N/100+' km · '+hex.length+' 格');
 toast(msg||'已生成 '+N/100+' × '+N/100+' km 地图 · 种子 '+seed)
 },80)
 }
}
$('newMap').onclick=openMapPanel;
