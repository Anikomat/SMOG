"""Join original, simultaneous 3D in-engine renders, using the local encoder."""
from lab import *
import hashlib
movie=ROOT/'outputs/射击阵地/选位对照.mp4'
movie.parent.mkdir(parents=True,exist_ok=True)
tool=next((ROOT/'work/miniatures/deps/imageio_ffmpeg/binaries').glob('ffmpeg-*.exe'))
opts=[str(tool),'-y','-v','error','-filter_complex_threads','2']
tapes=[]
graph=[]
for i in range(3):
    arms=[]
    for letter in ('off','on'):
        folder=HERE/'film'/f'{i}_{letter}'
        arm=read(folder.with_suffix('.json'))
        assert arm['frames']==240 and all((folder/f'{k:04d}.jpg').exists() for k in range(arm['frames']))
        opts+=['-framerate','60','-threads','1','-i',str(folder/'%04d.jpg')]
        arms.append(arm)
    assert arms[0]['start']==arms[1]['start'] and not arms[0]['marks'] and arms[1]['marks']
    assert arms[0]['samples']!=arms[1]['samples']
    tapes.append(arms)
    graph.append('[%d:v][%d:v]hstack=inputs=2[x%d]'%(2*i,2*i+1,i))
graph+=['[x0][x1][x2]concat=n=3:v=1:a=0,drawbox=x=767:y=0:w=2:h=ih:color=0x071317:t=fill,format=yuv420p[out]']
opts+=['-filter_complex',';'.join(graph),'-map','[out]','-an','-c:v','libx264','-crf','15','-preset','fast',
    '-threads','3','-g','60','-movflags','+faststart',str(movie)]
subprocess.run(opts,check=True)
v=subprocess.run([str(tool),'-v','error','-threads','2','-i',str(movie),'-map','0:v:0','-f','framemd5','-'],check=True,stdout=subprocess.PIPE).stdout.decode()
keys=[s.split()[-1] for s in v.splitlines() if s and s[0]!='#']
print('recording',len(keys),'frames distinct',len(set(keys)),movie.stat().st_size,'bytes')
assert len(keys)==720 and len(set(keys))>430
write(HERE/'movie.json',{'tapes':tapes,'frames':len(keys),'unique':len(set(keys)),'sha':hashlib.sha256(movie.read_bytes()).hexdigest()})
