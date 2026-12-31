"""Fill in both checkpoints on the identical two evaluation suites."""
import joint as j
from joint import D,scenario,matches,save,unpack,ThreadPoolExecutor,prepare,np,time,json
j.out=D/'joint'
j.workers=[prepare('cross'+str(i)) for i in range(4)]
start=time.time()
with ThreadPoolExecutor(4) as pool:
    for tag,name,first,variant,ticks,count in [('main_large','last',513000,2,220,8),('combined_short','large',490000,0,320,12)]:
        v=np.load(j.out/(name+'.npy'))
        results=[]
        for i in range(0,count,4):
            jobs=[(v,scenario(first+i+n,variant,ticks)) for n in range(4)]
            results+=matches(pool,jobs)
            save(tag,results)
            print(tag,len(results),round(time.time()-start,1),flush=True)
