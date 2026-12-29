module.exports=async(p,snap)=>{
 console.log(await p.evaluate(()=>{draw();let f=hit[0],v={...f.v};for(let i=0;i<25;i++)draw();return {hit:atHit(f.v)?.g===f.g,drift:D(v,hit[0].v)}}))
 for(let type of ['house','trees','hill']){
 await p.evaluate(type=>{
 const interior=n=>n.x>200&&n.y>200&&n.x<N-200&&n.y<N-200;
 const slope=n=>height(n.x+3,n.y+3)-height(n.x,n.y);
 window.samples=(type==='house'?buildings:type==='trees'?trees:hex.filter(n=>n.t===4).sort((a,b)=>slope(b)-slope(a))).filter(interior);
 centerCamera(samples[0],closeZoom(6));draw()
 },type);
 await snap(type);
 console.log(type,await p.evaluate(()=>{
 draw();let save=c,hidden=0;
 function count(pos){hidden=0;clipScenery(loc(pos),pos,unitScale(2),false);return hidden}
 try{
 c={beginPath(){},rect(x,y,w,h){if(h===1/pixelRatio)hidden+=w*pixelRatio},clip(){}};
 let result=[];
 for(let n of samples){let q=loc(n);if(q.x<100||q.x>w-100||q.y<100||q.y>h-100)continue;
 let behind=count(P(n.x-1,n.y-1)),front=count(P(n.x+8,n.y+8));
 result.push([behind,front])}
 return {total:result.length,examples:result.sort((a,b)=>b[0]-b[1]-a[0]+a[1]).slice(0,3)}
 }finally{c=save}
 }))
 }
 await p.keyboard.press('o');await snap('overhead');console.log(await p.evaluate(()=>({ortho,detailReady})))
}
