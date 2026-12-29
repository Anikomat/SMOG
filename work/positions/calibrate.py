from fit import *
from duel import *
# Compare explicit behaviour tradeoffs on development scenarios only.
POLICIES={
    'steady': ('trial3a.json',[.035,.035,.13,.13,.21,.24,.16,.11]),
    'flexible': ('trial3a.json',[.035,.035,.13,.13,.21,.035,.05,.02]),
    'balanced': ('trial3a.json',[.075,.055,.16,.14,.24,.05,.065,.04]),
    'selective': ('trial3a.json',[.12,.07,.20,.17,.26,.05,.05,.035]),
    'previous': ('trial2.json',[.035,.035,.1,.13,.17,.07,.2,.2]),
}
def build():
    d=Data('dev')
    data={}
    for tag,(model,thresholds) in POLICIES.items():
        m=read(HERE/model)
        m['margins']=thresholds
        m['run']='candidate-'+tag
        write(HERE/(tag+'.json'),m)
        idx=d.pick(evaluate(decode(m),d.x)[0],thresholds)
        s=d.score(idx)
        data[tag]=s
        print(tag,round(s['reward'],4),round(s['progress'],3),s['chosen'],s['rolls'])
    write(HERE/'calibration.json',data)
if __name__=='__main__':
    build()
    for tag in (sys.argv[1:] or POLICIES):
        execute('check_'+tag,True,8,cases(True,1400,3,26615431,tag+'.json'))
