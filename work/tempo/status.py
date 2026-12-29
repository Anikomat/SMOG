"""Print only measured results and identify which checkpoint is installed."""
from assess import HERE, LIVE, REPORT, read, rules, models, digest

def show():
    print('调速时的历史训练与验证')
    for name in ['ground','posture','air','rotation','economy']:
        if not (HERE/name/'report.json').exists():
            print('新一轮结果尚未齐全。')
            return
    def get(name): return read(HERE/name/'report.json')
    ground, posture, rotation, air, econ=map(get,['ground','posture','rotation','air','economy'])
    r=ground['maps']
    print(f"地面联合策略    训练 {ground['training']} 场    正式地图短局平均胜利点差 {r['margin']:+.2f}")
    if (HERE/'specialists/report.json').exists():
        s=get('specialists')
        print(f"分层小步更新    筛选 {s['tuning']} 场    正式地图短局平均胜利点差 {s['maps']['margin']:+.2f}")
    print(f"站位与掩护      {posture['validation']} 个留出样本    平均绝对误差 {posture['before']:.5f} → {posture['after']:.5f}")
    print(f"轮换补员        训练 {rotation['training']} 场    同场景得分 {rotation['before']['score']:.2f} → {rotation['after']['score']:.2f}")
    print(f"空军            训练和筛选 {air['train']} 场    对现役综合分领先 {air['validation']['wins']}/{len(air['validation']['pairs'])} 组")
    print(f"经济            训练和筛选 {econ['training']+econ['tuning']} 场    对现役综合分领先 {econ['vsLive']['wins']}/{len(econ['vsLive']['pairs'])} 组")
    live=models(LIVE)
    if not REPORT.exists():
        print('完整对局验证尚未结束。')
        return
    print()
    manifest=HERE/'checkpoint.json'
    if manifest.exists():
        m=read(manifest)
        if m['live']==live and m['rules']==rules(): print("已验收",m['label'])
    base=read(REPORT)
    histories=[('站位与掩护',REPORT,HERE/'verified.json'),('出兵与编制',HERE/'matches-mobilization.json',HERE/'verified-mobilization.json')]
    print('调速时的四份基础权重仍在使用。' if live==base['old'] else '当前基础权重与旧实验有差异。')
    print('同图同种子换边，完整对局从候选方视角统计')
    for title,path,verified in histories:
        if not path.exists(): continue
        report=read(path)
        print(title, '  规则一致' if report['rules']==rules() else '  旧规则')
        for name,key in [('1.00× 收入','standard'),('0.75× 收入','reduced'),('合计       ','total')]:
            v=report[key]
            print(f"  {name}    {v['wins']} 胜 / {v['games']} 局    平均胜利点差 {v['vp']:+.2f}")
        if verified.exists():
            v=read(verified)
            if v['live']==live and v['rules']==rules() and v.get('report')==digest(path):
                print('双向重放和游戏加载检查通过。')
    print('详细记录',HERE)

if __name__=='__main__': show()