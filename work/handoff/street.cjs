'use strict'
// Source stills are consecutive frames of one take. Timing and joints are
// evaluated in Godot. The reader only chooses rectangles from the filmstrip.
const fs=require('node:fs'),path=require('node:path')
module.exports=(root,check)=>{
 const image=(name)=>'<img alt="" hidden src="data:image/png;base64,'+
    fs.readFileSync(path.join(root,check('../work/architecture/'+name+'.png'))).toString('base64')+'">'
 const buttons=labels=>labels.map((name,i)=>'<button type="button" data-pick="'+i+'" aria-pressed="'+(i===0)+'">'+name+'</button>').join('')
 const garage=`<figure class="study" id="garage">
   <div class="study-bar" role="group" aria-label="建筑损伤">
    <strong>维修车库</strong>${buttons(['完好','屋面破损','局部坍塌','废墟'])}
   </div>
   <canvas width="1024" height="576" role="img" aria-label="维修车库正面"></canvas>
   <figcaption aria-live="polite"></figcaption>
   ${image('garage')}
 </figure>`
 const motion=`<figure class="study" id="motion">
   <div class="study-bar" role="group" aria-label="观察对象">
    <strong>货场交火</strong>${buttons(['步枪手','机枪手'])}<output>01 / 90</output>
   </div>
   <canvas width="240" height="135" role="img" aria-label="阵亡步兵运动分解"></canvas>
   <div class="study-tools">
    <input type="range" min="0" max="89" step="1" value="0" aria-label="倒地进度">
    <div class="study-bar">
     <button type="button" data-go>播放</button>
     <button type="button" data-jump="-1">前一帧</button>
     <button type="button" data-jump="1">后一帧</button>
     <label>速度 <select aria-label="播放速度"><option value=".25">0.25×</option><option value=".5" selected>0.5×</option><option value="1">1×</option></select></label>
    </div>
   </div>
   <figcaption>拖动进度条可逐帧查看。切换人物时保持相对于命中的时刻。</figcaption>
   ${image('fall')}${image('fall_mg')}
 </figure>`
 return {garage,motion}
}
