from lab import *
def worker(key,count,model):
    sec,msg=engine('stage_'+str(key),'site_cast',[key,count]+([] if model=='live' else [(HERE/model).as_posix()]))
    data=[json.loads(l.split('REGION ',1)[1]) for l in msg.splitlines() if l.startswith('REGION ')]
    write(HERE/'stage'/(str(key)+'.json'),data)
    return key,len(data),sec
if __name__=='__main__':
    model=sys.argv[1]
    items=[(7*i,7,model) for i in range(int(sys.argv[2]) if len(sys.argv)>2 else 12)]
    batch(worker,items,4)
    panels=sorted((s for i,_,_ in items for s in read(HERE/'stage'/(str(i)+'.json'))),reverse=True)
    write(HERE/'stage'/'all.json',panels)
    print([r[:6] for r in panels[:7]])
