from pathlib import Path
import json
HOME=Path(__file__).resolve().parents[1]/"night"
s=json.loads((HOME/"status.json").read_text(encoding="utf8"))
print("历史实验 · 夜间训练")
print(s['started'].replace('T',' '),"至",s['until'].replace('T',' '))
print(f"最近更新 {s['updated'].replace('T',' ')}    {s['stage']}")
print(f"第 {s['round']} 轮    并行 {s['workers']}    训练 {s['trained']} 场    回测 {s['backtests']} 场")
print(f"已通过 {s['promotions']} 版    异常 {s['errors']} 次")
if "accepted_round" in s: print(f"该次训练采用第 {s['accepted_round']} 轮。")
else: print("该次训练保留基础模型。")
print()
def result(name,t):
    a,b=t["scores"]
    print(f"  {name}   {t['games']} 场   平均分 {a:.2f} / {b:.2f}   领先 {t['lead']}   持平 {t['tie']}   落后 {t['games']-t['lead']-t['tie']}")
history=HOME/"history.jsonl"
if history.exists():
    rows=[json.loads(line) for line in history.read_text(encoding="utf8").splitlines() if line.endswith("}")]
    for rec in [r for r in rows if r["run"]==s["directory"]][-6:]:
        print(f"第 {rec['round']} 轮", "已采用" if rec["accepted"] else "保留原模型")
        for key,name in [("screen","换边初筛"),("maps","实机地图"),("held","独立复测")]:
            if key in rec: result(name,rec[key])
print("各表左侧均为候选模型。按固定模拟时长比较分数。")
print("详细记录",HOME/s["directory"])
