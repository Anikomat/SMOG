"""Read a frozen verification record. Only --seal records an inspected build."""
import hashlib
import sys
from lab import HERE, ROOT, GAME, read, write

MODEL = GAME/'assets/firing_positions.json'
OUT = ROOT/'outputs/射击阵地'
SEAL = HERE/'verified.json'


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def sources():
    files = [GAME/'project.godot', ROOT/'启动.cmd']
    files += sorted((GAME/'sim').glob('*.gd'))
    files += sorted((GAME/'assets').rglob('*.json'))
    files += [GAME/'view'/(n+'.gd') for n in ('main', 'coordination', 'fire_readout')]
    files += [GAME/'tests'/(n+'.gd') for n in (
        'economy_arena', 'site_measure', 'site_match', 'site_field', 'site_drill', 'fire_positions',
        'position_view', 'position_switch', 'position_reel', 'position_choices', 'position_modes', 'plan_waves', 'traverse_bench', 'suite')]
    files += [HERE/n for n in (
        'lab.py', 'fit.py', 'calibrate.py', 'duel.py', 'freeze.py', 'confirm.py', 'cost.py', 'report.py',
        'template.html', 'movie.py', 'selection.json', 'frozen.json', 'fit.json', 'test.json',
        'replay.json', 'movie.json', 'parity.json', 'cost.json', 'runs/tournament/report.json',
        'runs/release/report.json', 'runs/both/report.json', 'runs/reproduce/4/result.json',
        'runs/reproduce/5/result.json', 'regression.py', 'recheck.py', 'profile_sim.py', 'measure.py', 'modes.py', 'check.cjs', 'reproduce_model.py', 'retrained.json',
        'performance/whole_games.json', 'details.json')]
    files += [HERE/'performance'/f'{kind}{size}.json' for kind in ('original','proposal') for size in (200,1000,2000)]
    files += [OUT/f'{name}.png' for name in ('坦克短停','反坦克手','行进换位','炮塔选位','单兵选位','移动射击')]
    files += [OUT/n for n in ('训练回测.html', '回测数据.json', '选位对照.mp4')]
    return {p.relative_to(ROOT).as_posix(): sha(p) for p in files}


def seal():
    from duel import aggregate
    from report import data
    if not __debug__:
        raise RuntimeError('Run with assertions enabled.')
    a = read(HERE/'selection.json')
    assert sha(MODEL) == a['sha256'] == sha(HERE/'frozen.json')
    repeat=read(HERE/'retrained.json')
    assert repeat['match'] and repeat['parameters']==865 and repeat['sha256']==a['sha256']
    assert read(MODEL)['run'] == a['run'] and read(MODEL)['epoch'] == a['epoch']
    report = data()
    assert read(OUT/'回测数据.json') == report
    final = read(HERE/'runs/release/report.json')
    assert final == aggregate(final['rows'])
    checked=read(HERE/'performance/whole_games.json')
    assert checked['complete']==20 and checked['exact_new_replays']==[4,5]
    for path in ('release','both'):
        original=read(HERE/f'performance/prior/runs/{path}/report.json')
        now=read(HERE/f'runs/{path}/report.json')
        if path=='release':
            original,now=original['rows'],now['rows']
        diff=[i for i,(x,y) in enumerate(zip(original,now,strict=True)) if x!=y]
        assert diff==checked['differences'][path]
    assert all(r['minCash'] >= 0 and max(s['ledger'] for s in r['stats']) <= .01 for r in final['rows'])
    double = read(HERE/'runs/both/report.json')
    assert all(r['run'] == a['run'] and r['winner'] in (0,1) and min(map(sum, r['orders'])) > 0 for r in double)
    for i in (4, 5):
        assert read(HERE/f'runs/reproduce/{i}/result.json') == final['rows'][i]
    assert [row['enabled'] for row in read(HERE/'cost.json')['passes']] == [False]*5 + [True]*10 + [False]*5
    p = report['drills']
    assert p['n'] == read(HERE/'test.json')['n'] and p['discrepancies'] == p['rollout_mismatches'] == 0
    log = HERE/'logs'
    tests = sorted(log.glob('shipped-*.log')) + sorted(log.glob('ls-release-*.log'))
    assert len(tests) >= 34
    assert all((log/(n+'.log')) in tests for n in ('shipped-plan_waves','shipped-position_choices','ls-release-site-demo-vulkan-position_switch'))
    required = {'final-rules': '15158 checks 0 failures', 'combined': 'BUNDLE PASS',
                'full-traverse': '671748 failures 0', 'switch-off': 'POSITION SWITCH 0 failures'}
    tests += [log/(n+'.log') for n in required]
    for path in tests:
        text = path.read_text(encoding='utf-8-sig')
        assert 'ERROR:' not in text and 'FAIL ' not in text and 'SCRIPT ERROR' not in text, path
        if path.stem == 'shipped-approach_exercise':
            assert 'handoffs' in text and 'Vehicle support volleys' in text
        elif path.stem in required:
            assert required[path.stem] in text
        else:
            assert any(q in text.lower() for q in ('failures 0', '0 failures', 'errors 0', 'mismatches 0')), path
    d3d=log/'ls-review-dx12-d3d12-position_switch.log'
    for path in (d3d,log/'ls-release-site-demo-vulkan-position_switch.log'):
        assert 'POSITION SWITCH 76 checks 0 failures' in path.read_text('utf-8-sig')
    tests.append(d3d)
    for tag in ['ordinary','previous','pace','both_off','trial','missing','bad_header']:
        path=log/f'startup_{tag}.log'
        assert 'CONFIG 0 failures' in path.read_text('utf-8-sig'),tag
        tests.append(path)
    for n in ['射击阵地演练-3D','河谷前线-3D','炮塔演练-3D','风暴渡口-3D','河谷前线-Vulkan','河谷前线-DX12']:
        path=log/(n+'.log')
        text=path.read_text(encoding='utf-8-sig')
        assert 'ERROR:' not in text and 'SCRIPT ERROR' not in text, n
        if n.endswith('-3D'): assert 'FIELD3D active' in text
        if n=='射击阵地演练-3D': assert 'POSITION exercise 0' in text and a['run'] in text
        tests.append(path)
    write(SEAL, dict(model=a['run'], sha256=sha(MODEL), sources=sources(),
                     logs={p.name:sha(p) for p in tests}, replayed=[4,5]))


def show():
    print('射击阵地')
    if not MODEL.is_file():
        print('缺少选位权重。游戏将沿用原有移动和射击时机。')
        return
    w = read(MODEL)
    print('当前选位网络   %s    第 %s 轮    --no-fire-sites 可单独关闭选位' % (w.get('run','?'), w.get('epoch','?')))
    valid = False
    if SEAL.is_file():
        try:
            rec = read(SEAL)
            valid = rec['sources'] == sources()
        except (FileNotFoundError, KeyError, ValueError):
            pass
    print('回测记录   '+('与验证过的代码、模型及报告一致。' if valid else '当前文件与验收记录尚未核对一致。以下为历史数据。'))
    p = read(HERE/'replay.json')
    print(f"三秒接敌   {p['n']:,} 组    首发命中场景 {p['base']['hits']:.2%} → {p['new']['hits']:.2%}    前进量保留 {p['progress']:.1%}")
    print(f"换位       {p['chosen']:,} 次    其中 {p['rolls']:,} 次不停    平均损失生命值 {p['base']['wounds']:.2%} → {p['new']['wounds']:.2%}")
    s = read(HERE/'runs/release/report.json')['stats']
    print(f"四图换边   胜 {s['wins']}/{s['complete']}    平均分差 {s['vp']:+.1f}    换边组领先 {s['ahead']}/{len(s['margins'])}    平均战损差 ${s['loss']:+,.1f}")
    print(r'报告       outputs\射击阵地\训练回测.html')


if __name__ == '__main__':
    if '--seal' in sys.argv:
        seal()
    try:
        show()
    except (FileNotFoundError, ValueError, KeyError, TypeError, AttributeError) as e:
        print('当前权重或本地报告不完整，无法显示全部统计。', e)
