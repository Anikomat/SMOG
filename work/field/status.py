"""Display the scale benchmark, held-out results and replay provenance."""
from verify import HERE, ROOT, read, signature, digest


def show():
    print('地图尺度与班组选位（上一轮）')
    def report(name):
        return read(HERE / name / 'report.json')

    before = report('original')['stats']
    after = report('normal')['stats']
    print('扩图时的默认版    旷野平原和霜脊盆地 20 × 20 km，西城和东湖 10 × 10 km，模型尺寸为原来的 72%')
    print('固定命令    4 张地图，12 对短局，统计同群一线班组')
    print(f"平均最近间距  {before['gap']:.2f} → {after['gap']:.2f} 地图单位    过近占比  {before['tight']:.2f}% → {after['tight']:.2f}%")
    print(f"首次开火      {before['first']:.1f} → {after['first']:.1f} 战局秒    空旷未交火暴露  {before['exposed']:.2f}% → {after['exposed']:.2f}%")
    fit = read(HERE / 'arrival/fit.json')
    a = fit['ablation']
    print(f"选位试验    训练 {fit['train']} 条，留出 {fit['held']} 条，暴露预测均方误差 {a['basic']['exposure_mse']:.4f} → {a['full']['exposure_mse']:.4f}")
    fixed = report('reserved/fixed')
    d = report('reserved/duel')
    print('独立固定命令  16 对短局，默认版与试验版对照')
    for key, name in [('tight', '过近占比'), ('cover_in_contact', '接敌掩护'), ('exposed', '空旷未交火暴露')]:
        print(f"  {name}   {fixed['control'][key]:.2f}% → {fixed['network'][key]:.2f}%")
    tied = d['pairs'].count(0)
    print(f"AI 换边    {d['ahead']} 组领先，{tied} 组持平，{len(d['pairs'])-d['ahead']-tied} 组落后，平均胜利点差 {d['vp']:+.2f}")
    print('上一轮的落点试验模型仅在「启动.cmd --siting-trial」中对双方启用。')
    receipt = HERE / 'verified.json'
    if receipt.exists():
        v = read(receipt)
        if v['signature'] == signature() and v['trial'] == digest(ROOT/'godot/assets/siting_trial.json'):
            print(f"当前规则与试验权重匹配，上次复跑 {v['replayed']} 局结果一致。")
        else:
            print('规则或权重已经变化，以上为历史结果。')
    print('详细记录', HERE)


if __name__ == '__main__':
    try:
        show()
    except FileNotFoundError as err:
        print('缺少回测记录', err.filename)
