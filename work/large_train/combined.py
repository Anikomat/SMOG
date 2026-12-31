"""Continue on six groups per side with an extra helicopter reserve."""
import joint as j
from joint import D,keys,idx,scenario,matches,save,unpack,ThreadPoolExecutor,prepare,np,time,sys,json
j.out=D/'joint'
j.workers=[prepare('large'+str(i)) for i in range(4)]
v=np.load(j.out/'last.npy')
rng=np.random.default_rng(18125)
start=time.time()
with ThreadPoolExecutor(4) as pool:
    if 'eval' not in sys.argv:
        for epoch in range(3):
            eps=rng.standard_normal((2,len(v)))
            jobs=[(v+sign*eps[i],scenario(421000+2*epoch+i,2,170)) for i in range(2) for sign in [1,-1]]
            rows=matches(pool,jobs)
            save(f'force{epoch}',rows)
            for i,(a,b) in enumerate(zip(rows[::2],rows[1::2])):
                mask=np.array([a['hits'].get(k,0)+b['hits'].get(k,0)>0 for k in keys])
                v+=.23*eps[i]*mask[idx]*np.clip((a['score']-b['score'])/45.,-1.,1.)
            v=v.clip(-1.6,1.6)
            np.save(j.out/'large.npy',v)
            save('combined',unpack(v))
            print(epoch,round(time.time()-start,1),[round(r['score'],1) for r in rows], [r['hits']['rotation'] for r in rows],flush=True)
    else:v=np.load(j.out/'large.npy')
    results=[]
    for i in range(4):
        jobs=[(vec,scenario(513000+2*i+n,2,220)) for n in range(2) for vec in [np.zeros_like(v),v]]
        results+=matches(pool,jobs)
        save('large_validation',results)
        print('check',i,round(time.time()-start,1),[round(b['score']-a['score'],1) for a,b in zip(results[::2],results[1::2])],flush=True)
