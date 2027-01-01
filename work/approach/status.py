"""Print the playable policy, measured trade-offs and replay provenance."""
from verify import *

def show():
    print('行军、掩护与射界')
    fit=read(HERE/'fit.json')
    fresh=read(HERE/'unseen.json')
    print(f"路径模型    {fit['scenes']} 个配对场景，留出 {fit['held']} 个，另测 {fresh['scenes']} 个新场景")
    exp=fresh['experiments']
    print(f"暴露风险预测误差    仅看落点 {exp['endpoints']['mse']['risk']:.5f}    加入沿途信息 {exp['all']['mse']['risk']:.5f}")
    data=read(HERE/'comparison.json')
    print('固定部署    4 张地图，32 对短局，每局 4 分钟')
    for item in data['fixed']['all']['rows']:
        if item['key'] in ['moving_with_fire_pct','stationary_fire_pct','member_cover_pct','uncovered','tight']:
            print(f"  {item['name']}    {item['old']:.2f}% → {item['new']:.2f}%")
    r=data['matches']
    print(f"完整对局    新版胜 {sum(q['wins'] for q in r)}/{len(r)*2} 局，换边领先 {sum(q['delta']>0 for q in r)}/{len(r)} 组，平均分差 {mean(q['delta'] for q in r):+.2f}")
    print('操作提示    选中战斗群后按住 C 看协同，在友军身上按住 C 后移动鼠标测距。')
    if (HERE/'verified.json').exists():
        record=read(HERE/'verified.json')
        valid=signature()==record['signature'] and sha(ROOT/'godot/assets/approach.json')==record['model']
        valid=valid and all(sha(HERE/'runs'/tag/'report.json')==digest for tag,digest in record['sets'].items())
        if valid:
            print(f"当前模拟、权重和结果与复测一致。复跑 {record['fields']} 场固定部署，核对 {record['matched']} 局的第 5 分钟。")
            if (HERE/'complete.json').is_file():
                full=read(HERE/'complete.json')
                match=full['signature']==record['signature'] and full['model']==record['model']
                match=match and set(full['sets'])=={'long6','new16','final16'}
                for tag,item in full['sets'].items():
                    result=HERE/'replay/complete'/tag/'report.json'
                    match=match and not item['differences'] and item['archive']==record['sets'][tag] and result.is_file() and sha(result)==item['live']
                if match: print(f"已复跑到终局    {full['stats']['complete']} 局，共 {full['ticks']:,} 个模拟步，结果一致。")
        else: print('模拟规则、模型或记录已变化，以上是历史回测。')
    report = ROOT/'outputs/行军与掩护回测.html'
    if report.is_file():
        print('同步播放和逐图结果', report)

if __name__=='__main__':
    try: show()
    except (KeyError,ValueError,OSError) as err: print('缺少可用的训练记录',err)
