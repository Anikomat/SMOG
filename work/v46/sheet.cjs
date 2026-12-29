module.exports=async (p,snap)=>{
 await p.click('#workshopBtn');
 const result=await p.evaluate(async()=>{
 const pics=[...document.querySelectorAll('.modelArt')];await Promise.all(pics.map(i=>i.decode()));
 const paper=surface(1024,1468),g=paper.getContext('2d');g.imageSmoothingEnabled=false;
 const labels=(txt,x,y,ink,size)=>{g.fillStyle=ink;g.font=size+'px Field12,monospace';g.fillText(txt,x,y)};
 g.fillStyle='#07141d';g.fillRect(0,0,1024,1468);
 labels('河谷前线   /   装备识别图册',32,53,'#bcf8f8',32);labels('V45    /    18 TYPES',747,51,'#e9bc75',20);
 let cut=[];
 classes.flat().forEach(({id,name,role,k},i)=>{
  const img=pics.find(img=>img.alt===name),x=32+i%3*324,y=84+Math.floor(i/3)*228;
  g.fillStyle='#103042';g.fillRect(x,y,312,214);g.fillStyle='#0a202d';g.fillRect(x+2,y+2,308,210);
  g.fillStyle='#143042';for(let j=16;j<311;j+=16)g.fillRect(x+j,y+2,1,158);for(let j=16;j<160;j+=16)g.fillRect(x+2,y+j,308,1);
  g.drawImage(img,x+36,y+12,240,136);
  g.fillStyle='#305059';g.fillRect(x+9,y+160,294,1);
  labels(name,x+16,y+194,'#d1f1ed',24);labels(role,x+229,y+193,'#e8bd78',18);
  const tmp=surface(120,68).getContext('2d');tmp.drawImage(img,0,0);
  const data=tmp.getImageData(0,0,120,68).data;
  for(let n=0;n<8160;n++)if(data[n*4+3]&&(n<120||n>=8040||n%120===0||n%120===119)){cut.push(name);break}
 });
 return [paper.toDataURL(),cut]
 });require('fs').writeFileSync('guide.png',Buffer.from(result[0].split(',')[1],'base64'));console.log('cut',result[1]);
 await p.evaluate(()=>{closeBox();lit.fill(1);known.fill(1);commitShroud();const y=(objectives[2].y+objectives[1].y)/2,x=river(y)-waterWidth(y);centerCamera(P(x-20,y),closeZoom(6.5));draw()});
 await snap('lake45')
}
