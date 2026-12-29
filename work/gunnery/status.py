"""Display exactly what is installed and what the local experiments measured."""
from run import HERE, GAME, ROOT, read
import hashlib

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def sources():
    models=['mobile_fire','validated_ai','approach','air_policy','rotation_net','doctrine','scenario']
    files=[GAME/'assets'/(k+'.json') for k in models]
    files+=sorted((GAME/'sim').glob('*.gd'))
    files+=[GAME/'tests'/(k+'.gd') for k in ['fire_drill','fire_replay','fire_match','economy_arena','stability']]
    files+=[HERE/k for k in ['fit.py','run.py','matches.py','joint_fit.py','live.py','replay.py','replay.json','test.json','runs/tournament/report.json','runs/production/report.json','ground/report.json','cost.json','retention.json']]
    return {str(p.relative_to(ROOT).as_posix()):sha(p) for p in files}

def show():
    print('行进间射击')
    if not (GAME/'assets/mobile_fire.json').exists():
        print('当前没有射击网络，游戏仍结算每件武器的运动精度。')
        return
    w=read(GAME/'assets/mobile_fire.json')
    print('当前射击网络   %s    第 %s 轮    启动参数 --no-fire-pace 可关闭决策' % (w.get('run','?'),w.get('epoch','?')))
    a=read(HERE/'replay.json')
    print(f"独立靶场   {a['n']:,} 组    立即开火 {a['base']:.2%}    模型 {a['hits']:.2%}    每次机会平均多等 {a['delay']:.2f} 秒")
    print(f"动作       直接开火、减速、短停 {a['actions']}    短窗口前进量保留 {a['travel']:.1%}")
    t=read(HERE/'runs/tournament/report.json')['stats']
    print(f"四图换边   胜 {t['wins']}/{t['complete']}    平均分差 {t['vp']:+.1f}    换边组领先 {sum(d>0 for d in t['margins'])}/{len(t['margins'])}")
    g=read(HERE/'ground/report.json')
    cmd=read(GAME/'assets/validated_ai.json')
    print(f"联合训练   {g['training']} 场    验证分差 {g['validation']['margin']:+.2f}    当前指挥模型 {cmd['run']} / {cmd['round']}")
    if (HERE/'verified.json').exists():
        try: valid=sources()==read(HERE/'verified.json')['sources']
        except FileNotFoundError: valid=False
        print("回测记录   "+("和本次验证的模拟代码、模型及报告一致。" if valid else "代码、模型或数据有变化。以上结果为该轮历史记录。"))
    print('报告       outputs\\行进间射击\\训练回测.html')

if __name__=='__main__': show()
