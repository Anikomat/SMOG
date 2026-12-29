from lab import *

def study(tag, label,ids,workers):
    jobs=[]
    for n in ids:
        j=read(HERE/'runs'/label/str(n)/'input.json')
        for variant in ('base','active'):
            jobs.append(dict(j,variant=variant))
    results=batch('diagnostics/'+tag,jobs,'approach_objectives',workers)
    write(HERE/'diagnostics'/tag/'report.json',dict(ids=ids,rows=results))
    for label,rows in [('prior',results[::2]),('now',results[1::2])]:
        print(label)
        for k in range(4):
            r=rows[0]['roles'][k]
            print(k,*(key+'='+str(sum(s['roles'][k][key] for s in rows)) for key in r if key not in ['count','seen','cover','guns','held']))
        for i,r in zip(ids,rows):
            if max(r['taken'])<0 or i in [18,26]:
                print(i,'arrival',r['arrival'],'time contested',r['contest'],'peak',r['peak'],'captured',r['taken'])

if __name__=='__main__':
    study(sys.argv[1],'new32',[int(i) for i in sys.argv[3:]] or list(range(32)),int(sys.argv[2]))
