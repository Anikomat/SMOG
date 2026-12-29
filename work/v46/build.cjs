const fs=require('fs'),d=__dirname+'/',get=f=>fs.readFileSync(d+f,'utf8');
let html=get('shell.html').replace('/*GAME*/',()=>['terrain','world','plains','scene','mesh','movement','spacing','entry','barrage','org','sim','catalog','weapons','vision','rays','mist-worker','shroud','tactics','reaction','stack','engage','front','formation','strategy','depth','ui','command','camera','maps','plan','materials','detail','variants','models','battle','pixel','workshop','draw'].map(f=>get(f+'.js')).join('\n'));
html=html.replace('</style>',get('retro.css')+get('console.css').replace(/TILE_(\w+)/g,(_,n)=>'url(data:image/png;base64,'+fs.readFileSync(d+n+'.png').toString('base64')+')')+get('game.css')+get('workshop.css')+'</style>').replace('/*PIXEL_TERRAIN*/',()=>get('scenery.txt'));
const font=fs.readFileSync(d+'fusion/fusion-pixel-12px-monospaced-zh_hans.ttf.woff2').toString('base64');
const licenses=fs.readdirSync(d+'fusion',{recursive:true}).filter(n=>n.endsWith('.txt')).map(n=>n+'\n'+get('fusion/'+n)).join('\n');
html=html.replace('/*FONTDATA*/',()=>font).replace('</head>',()=>'<script type="text/plain" id="font-licenses">'+licenses+'</script></head>');
new Function(html.split('<script>').at(-1).split('</script>')[0]);
fs.writeFileSync(d+'沙盘测试.html',html);
