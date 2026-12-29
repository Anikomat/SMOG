// Stable model IDs are used for saved rosters. k stays the six-way movement,
// sprite, targeting and armour class. All numbers are game balance values.
const catalog=[
 // class, model, role, price, health, speed, range, power, sight, org, reload, preferred, description, modifiers
 [0,'AK-74','步枪',20,100,6.2,60,14,94,220,1,42,'低价占线，组织度高'],
 [1,'BMP-2','机步',40,115,9,90,16,112,200,1,72,'均衡伴随火力，机动射击'],
 [2,'T-72B','主战',70,135,8.2,120,19,136,90,1,110,'远距反装甲，克制机步'],
 [3,'BRDM-2','轮侦',25,90,11,50,12,224,130,1,40,'快速开视野，掩护炮兵'],
 [4,'2S3','榴炮',60,95,6.5,420,24,72,80,1,0,'中型曲射，兼顾射程和射速'],
 [5,'Ural-4320','补给',30,90,10,0,0,56,0,1,0,'标准补给，载量 150'],
 [0,'RPK-74','机枪',27,100,5.8,76,13,99,195,.74,60,'高射速反步兵，打装甲乏力'],
 [0,'9K111','反坦克',42,76,4.8,115,33,105,155,1.85,101,'远距伏击车辆，步兵对射弱，移动命中低'],
 [1,'BTR-80','轮步',32,94,11.6,73,14,120,185,.9,56,'快速增援，反装甲能力弱'],
 [1,'BMP-3','重机步',56,123,9.3,102,20,121,178,1.12,84,'强化反装甲，单位成本较高'],
 [2,'T-62M','中坦',49,113,7.3,101,17,115,105,1.08,90,'低价装甲支援，射程较短'],
 [2,'T-80U','突击坦克',94,158,10.1,130,21,145,85,.96,116,'高速主战，移动射击更稳'],
 [3,'BRM-1K','履侦',43,113,9.1,65,14,265,134,1.1,55,'最远观察距离，适合引导炮火'],
 [3,'PT-76B','火力侦察',39,102,9.6,85,17,162,112,1.18,73,'侦察距离较短，能对抗轻装甲'],
 [4,'2S1','轻榴炮',46,86,8.5,335,18,81,90,.74,0,'装填快、散布小，跟进支援',{spread:.82}],
 [4,'2S7','重榴炮',98,103,5.5,565,45,63,63,1.6,0,'远程重击，装填慢、散布大',{spread:1.28}],
 [5,'MT-LB','装甲补给',47,135,8.4,0,0,65,0,1,0,'装甲抢修，维修速度翻倍，载量 120',{cargo:120,repair:2}],
 [5,'ZiL-131','弹药车',39,80,10.6,0,0,52,0,1,0,'载量 240，弹药转运快，维修慢',{cargo:240,transfer:1.65,repair:.5}]
].map(([k,name,role,price,hp,speed,range,power,sight,org,reload,ideal,note,extra],id)=>({
 id,k,name,role,price,hp,speed,range,power,sight,org,reload,ideal,note,spread:1,cargo:150,transfer:1,repair:1,...extra
}));
const classes=spec.map((_,k)=>catalog.filter(t=>t.k===k));
const modelCounts=()=>catalog.map(()=>0);
const modelList=counts=>counts.flatMap((n,m)=>Array(n).fill(m));
function modelTally(list){let tally=modelCounts();for(let id of list)tally[id]++;return tally}
function adjustRoster(g,m,n){g.roster[m]+=n;g.goal[catalog[m].k]+=n}
function fieldCounts(g){
 const n=modelCounts();for(let u of g.units)n[u.m]++;for(let q of g.queue)n[q.m]++;return n
}
function describeModel(t){
 const stats=[t.role+' · '+t.name,'生命 '+t.hp,'速度 '+t.speed,'视野 '+t.sight*10+' m','组织 '+t.org];
 return stats.join('　')+'\n'+t.note+'。'+(canSwim(t.k)?'可泅渡':'走陆地或桥梁')+'\n'+(t.weapons.map(weaponLine).join('\n')||'无武装')
}

