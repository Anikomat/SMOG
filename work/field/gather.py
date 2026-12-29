from bench import *
landing='--landing' in sys.argv
def collect(item):
    i,m=item
    job=dict(seed=(7302410 if landing else 5311341)+i*317,map=m,mode='collect',ticks=360 if i>=40 else 930,support=i>=40,landing=landing)
    r=worker('landings' if landing else 'collect',i,job)
    print(i,m,len(r['rows']),flush=True)
    return len(r['rows'])
if __name__=='__main__':
    with cf.ThreadPoolExecutor(max_workers=10) as pool:
        print('training decisions',sum(pool.map(collect,enumerate(MAPS*16) if landing else enumerate(MAPS*6,40) if '--support' in sys.argv else enumerate(MAPS*10))))
