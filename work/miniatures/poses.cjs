const {render}=require('./raster.cjs'),{image,put,save,bounds}=require('./io.cjs'),{soldier}=require('./infantry.cjs');
const out=image(1184,680,0x6d8251ff);
for(let k=0;k<5;k++)for(let j=0;j<10;j++){
 const phase=[30,29,1,2,3,28,16,19,22,25][j],body=soldier(k,phase);
 const a=render(body,{width:56,height:56,cx:28,cy:37,scale:16,yaw:.24,ss:4,man:true});
 const b=render(body,{width:40,height:40,cx:18,cy:26,scale:9,yaw:Math.PI/4,ss:4,man:true});
 put(out,a,2+j*118,-15+k*133,2);
 put(out,b,37+j*118,82+k*133);
}
save(__dirname+'/poses.png',out)