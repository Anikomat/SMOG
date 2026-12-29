"""Show the current game checkpoint alongside paired replay evidence."""
import json
from hashlib import sha256
from pathlib import Path

HOME = Path(__file__).resolve().parent
LIVE = HOME.parents[1] / "godot" / "assets" / "air_policy.json"


def read(path):
    return json.loads(path.read_text(encoding="utf-8")) if path.exists() else {}


def show():
    active = read(LIVE)
    report = read(HOME / "report.json")
    finals = read(HOME / "finals.json")
    neutral = read(HOME / "neutral-finals.json")
    audit = read(HOME / "audit.json")
    air = read(HOME.parent / "air" / "verification.json")
    econ = read(HOME / "verification.json")
    candidate = read(HOME / "run" / "candidate.json")
    print("历史实验  /  调速前的空域与联合经济")
    if not active:
        print("未找到当前权重。")
        return
    cfg = active.get("economy", {})
    print("本机在用  ", active.get("label", "规则"), " + ", cfg.get("label", "规则"),
          "    SHA256", sha256(LIVE.read_bytes()).hexdigest()[:16])
    if not report or cfg != candidate or not cfg:
        print("在用版本与最近实验不一致，暂不显示候选分数。")
        return
    print(f"经济训练 {report['training']} 场    筛选 {report['tuning']} 场    每组交换一次蓝红方")
    for key, name in [("validation", "对固定预算"), ("ablation", "对同权限中性参数")]:
        row = report[key]
        print(f"  {name}    综合分领先 {row['wins']}/{len(row['pairs'])} 组    "
              f"平均胜利点差 {row['vp']:+.2f}    平均综合分差 {row['margin']:+.2f}")
    for data, name in [(finals, "完整对局 · 固定预算"), (neutral, "完整对局 · 同权限中性参数")]:
        if data.get("candidateHash") != report["candidateHash"]:
            continue
        n = sum(x["winner"] == x["side"] for x in data["records"])
        print(f"  {name}    胜 {n}/{data['episodes']} 场    平均胜利点差 {data['vp']:+.2f}")
    if audit.get("candidateHash") == report["candidateHash"] and audit.get("records"):
        games = audit["records"]
        wins = sum(x["winner"] == x["side"] for x in games)
        print(f"  同权限分时复盘，含首批    胜 {wins}/{len(games)} 场    平均胜利点差 {audit['vp']:+.2f}")
        def difference(key, ticks=None):
            total = 0
            for game in games:
                frame = next((c for c in game["checkpoints"] if c["ticks"] == ticks), game["checkpoints"][-1])
                s, team = frame["sides"], game["side"]
                total += s[team][key] - s[1-team][key]
            return total / len(games)
        print("  每 5 分钟平均胜利点差   " + "   ".join(
            f"{difference('vp', t):+.2f}" for t in (1500, 3000, 4500, 6000, None)
        ))
        print(f"  每场平均支出差额    整班重建 ${difference('replacements'):+.2f}    维修补员 ${difference('upkeep'):+.2f}")
    if finals.get("candidateHash") == report["candidateHash"]:
        one, other = finals["candidate"], finals["baseline"]
        print("  每场平均支出    陆军采购    补损维护    空军采购与补机")
        for key, row in [("经济网络", one), ("固定规则", other)]:
            print(f"  {key}        ${row['land']:>7.0f}    ${row['service']:>7.0f}    ${row['air']:>7.0f}")
    if air.get("reproducible") and air.get("hash") == report["air"]:
        print(f"空域指派    任务分领先 {air['pairedWins']}/{air['episodes']//2} 组    "
              f"平均任务分差 {air['margin']:+.2f}")
    if econ.get("reproduced") and econ.get("hash") == report["candidateHash"]:
        print(f"已复现经济回测 {econ['episodes']} 场    最大对账差额 ${econ['maxLedgerError']:.5f}")
    print("短局统计按任务和战力评分，不能当作整局胜率。")
    print("详细记录", HOME)


if __name__ == "__main__":
    show()
    print("\n下方为此前陆军网络的训练记录。\n")
