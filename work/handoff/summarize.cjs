const fs=require('fs'), path=require('path'), out=__dirname;
const summary=[];
for(const cash of [2160,1500]) for(const rate of ["1.0","0.6"]){
 const rows=[];
 for(const seed of [74219,74220,74221]){
 const log=fs.readFileSync(path.join(out,'e-'+cash+'-'+rate+'-'+seed+'.log'),'utf8');
 const snapshots=log.split(/\r?\n/).filter(l=>l.startsWith('sample ')).map(l=>JSON.parse(l.slice(7)));
 if(snapshots.length!==5||snapshots[4].tick!==1500||/ERROR/.test(log))throw Error('incomplete '+seed)
 rows.push({seed,snapshots})
 }
 const avg=f=>+(rows.reduce((a,row)=>a+f(row.snapshots[4]),0)/3).toFixed(1);
 const mid=arr=>(arr[0]+arr[1])/2;
 const recap={cash,rate,gross:avg(v=>v.gross),hotSeconds:avg(v=>v.high/5),active:avg(v=>mid(v.front)),repurchase:avg(v=>mid(v.rebuy)),cashLeft:avg(v=>mid(v.cash)),newLand:avg(v=>mid(v.ground)),air:avg(v=>mid(v.air)),first:avg(v=>v.onset/5)};
 console.log(recap);summary.push({recap,rows})
}
fs.writeFileSync(path.join(out,'economy_samples.json'),JSON.stringify(summary,null,2));