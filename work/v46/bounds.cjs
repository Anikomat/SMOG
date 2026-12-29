module.exports=async p=>console.log(await p.evaluate(()=>{
 let clipped=new Set(),old=c,oldProjection=ortho;
 const buf=surface(144,144);c=buf.getContext('2d',{willReadFrequently:true});c.lineCap='square';
 const g=focus();
 for(const mode of [false,true]){
  ortho=mode;
  for(let def of catalog){
   const u=unit(g,def.id,P(0,0)),k=u.k;
   for(let i=0;i<32;i++){
    c.setTransform(1,0,0,1,0,0);c.clearRect(0,0,144,144);
    c.translate(72,80);c.scale(k?3.6:4,k?3.6:4);
    u.yaw=u.aim=TAU*i/32;if(k)vehicle(u,1);else footSquad(u,1,false);
    const data=c.getImageData(0,0,144,144).data;
    for(let j=0;j<144*144;j++)if(data[4*j+3]>124){
     const x=j%144-72,y=(j/144|0)-80;
     if(Math.abs(x)>=(k?47:35)||y<=(k?-61:-36)||y>=(k?33:30)){clipped.add(def.name);break}
    }
   }
  }
 }
 c=old;ortho=oldProjection;return [...clipped]
}));
