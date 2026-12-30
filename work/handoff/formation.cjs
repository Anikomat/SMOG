// Self-contained chart used by the offline handoff. Values come from the
// paired results, including the four maps withheld during model selection.
const pct=x=>(x*100).toFixed(1)+'%';
const delta=x=>(x>0?'+':'')+x.toFixed(1);
const dot=(x,label,cls)=>'<div class="lane '+cls+'"><span aria-hidden="true"><i style="width:'+pct(x)+'"></i></span><b><small>'+label+'</small> '+pct(x)+'</b></div>';
function group(test,id,heading,names,base){
 const order=Object.keys(names).filter(k=>test.maps[k]);
 const brief='<div class="readline"><span>'+test.games+' 局 · '+base+' → 新编制</span><strong>平均分差 '+delta(test.metrics.scores[2])+'</strong></div>';
 const rows=order.map(k=>{
  const s=test.maps[k], cell=key=>'<div class="levels">'+dot(s[key][1],'对照','old')+dot(s[key][0],'新','new')+'</div>';
  return '<div class="reading"><div>'+names[k]+'<small>'+s.games+' 局</small></div>'+cell('walk')+cell('ride')+'<b class="'+(s.score<0?'minus':'')+'">'+delta(s.score)+'</b></div>';
 }).join('');
 return '<div id="series-'+id+'" aria-label="'+heading+'" role="group" '+(id?'hidden':'')+'>'+brief+
  '<div class="reading legend"><div>战场</div><div>远途徒步</div><div>乘车</div><div>分差</div></div>'+rows+'</div>';
}
module.exports=function(evidence,maps){
 const names={...Object.fromEntries(maps.map(x=>[x.id,x.title])),fir:'密林 10 km',farm:'田野 10 km',valley:'河谷 20 km',flat:'旷野 20 km'};
 const datasets=[['六张预设','fieldRelease','旧 5+5'],['另选四图','unseenRelease','旧 5+5'],['只换权重','ruleRelease','同编制关权重']];
 let buttons='',series='';
 datasets.forEach(([heading,field,base],i)=>{
   const item=evidence.final[field];
   if(!item || (i<2 ? item.against!=='5+5':item.against!=='rules'))throw Error('Unexpected field set '+field);
   buttons+='<button type="button" data-set="'+i+'" aria-controls="series-'+i+'" aria-pressed="'+(!i)+'">'+heading+'</button>';
   series+=group(item,i,heading,names,base);
 });
 return '<div class="experiment"><div class="compare-buttons" role="group" aria-label="切换换边实验">'+buttons+'</div>'+
 '<div aria-live="polite">'+series+'</div><small>战局前 5 分钟。条长表示该图对应状态占全部前线步兵班观测的比例。分差为新编制得分减去对照得分。</small></div>';
};
