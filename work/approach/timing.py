"""Measure hot calls on a separate frozen project. No timers in the playable simulation."""
from lab import *
from freeze import freeze
import re

def build(tag,count):
    freeze(tag)
    p=HERE/'checkpoints'/tag
    tracked=dict(approach=['plan','features','edge','screen','friends','value'],relay=['prepare','visible','viable'],personnel=['deploy','follow'],siting=['contacts'],terrain=['traversable','clear'],
        battle=['advance','move','step','recover'],tactics=['dense','squad'],doctrine=['plan'],
        weapons=['resolve','member_target','scan','shoot'],spacing=['apply'],front=['update'],rotation=['step'])
    lines=[]
    for name,methods in tracked.items():
        f=p/'sim'/(name+'.gd')
        s=f.read_text(encoding='utf8')
        s=s.replace('\n','\nstatic var timing:={}\nstatic var prof_calls:={}\n',1)
        for key in methods:
            r=re.search(r'(?m)^((?:static )?func '+key+r'\(([^)]*)\).*?:)$',s)
            head=r[1]
            args=','.join(q.split(':')[0].split('=')[0].strip() for q in r[2].split(','))
            returns=(' -> ' in head and 'void' not in head) or key=='visible'
            lines2=[head,'\tvar start_us:=Time.get_ticks_usec()', '\t'+('var res=' if returns else '')+'_timed_'+key+'('+args+')',
                '\ttiming["'+key+'"]=timing.get("'+key+'",0)+Time.get_ticks_usec()-start_us',
                '\tprof_calls["'+key+'"]=prof_calls.get("'+key+'",0)+1']
            if returns: lines2.append('\treturn res')
            lines2.append(head.replace('func '+key,'func _timed_'+key))
            s=s.replace(head,'\n'.join(lines2))
        lines.append('\tprint("'+name+' ",preload("res://sim/'+name+'.gd").timing," ",preload("res://sim/'+name+'.gd").prof_calls)')
        f.write_text(s,encoding='utf-8')
    f=p/'tests/suite.gd'
    s=f.read_text(encoding='utf-8')
    s=s[:s.index('func check(')]+f'func _init():\n\tbench({count})\n\tquit()\n\n'+s[s.index('func bench('):]
    s+='\n'+'\n'.join(lines)+'\n\tprint(b.tactics.approach.audit())\n'
    f.write_text(s,encoding='utf-8')
    log=HERE/(tag+'.log')
    result=subprocess.run([str(GODOT),'--headless','--path',str(p),'--script','tests/suite.gd','--log-file',str(log),'--quit-after','4'],
        env=dict(os.environ,APPDATA=str(p)),stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=90,
        creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
    print(result.stdout.decode(errors='replace')[:2450])
    result.check_returncode()

if __name__=='__main__': build(sys.argv[1],int(sys.argv[2]))
