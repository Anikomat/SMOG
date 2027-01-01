"""Summarize held-out pairs, verifying match identity and balanced comparisons."""
from pathlib import Path
import sys, json, hashlib
from scale_fit import compare,load,save

def report(root):
    run=root/"run"
    trained=load(run/"learning.json")
    chosen=load(run/"selection.json")["epoch"]
    assets=root/"snapshot/assets"
    maps={m["id"]:m["title"] for m in load(assets/"battlefields.json")}
    names=("dispatch","formation","mission","economy")
    def decisions(records):
        return {k:sum(r[k]["samples"] for r in records) for k in names}
    selected=load(run/f"model{chosen:02d}.json")
    baseline=load(root/"baseline.json")
    stocks={k:load(root/"candidate"/(k+".json")) for k in ("validated_ai","formation_policy","air_policy")}
    for k in ("dispatch","mission"):
        assert stocks["validated_ai"][k]==selected[k]!=baseline[k]
    for k,model in [("formation",stocks["formation_policy"]),("economy",stocks["air_policy"]["economy"])]:
        assert selected[k]["weights"]==model["weights"]!=baseline[k]["weights"]
    data={}
    seeds=set()
    for tag in ("maps","long_maps","holdout","open_market"):
        d=run/tag
        rows=load(d/"rows.json")
        for i in range(0,len(rows),2):
            jobs=[]
            for j in (i,i+1):
                path=d/f"{j:03d}"
                assert load(path/"policy.json")==selected
                assert load(path/"out.json")["rows"]==[rows[j]] and rows[j]["native"]
                job=load(path/"jobs.json")[0]
                assert job.pop("side")==j%2
                if "decks" in job:assert job["decks"][0]==job["decks"][1]
                jobs.append(job)
            assert jobs[0]==jobs[1] and jobs[0]["seed"] not in seeds
            seeds.add(jobs[0]["seed"])
        data[tag]=rows
    for tag in ["train%02d"%i for i in range(1,7)]+["dev03","dev06"]:
        assert not seeds.intersection(r["seed"] for r in load(run/tag/"rows.json"))
    data["deck"]=data["maps"]+data["long_maps"]+data["holdout"]
    result={key:compare(rows) for key,rows in data.items()}
    result.update(epoch=chosen,decisions=decisions(trained),selected_decisions=decisions(trained[:chosen]),
                  finished=sum(r["winner"]>=0 for r in data["deck"]+data["open_market"]),
                  baseline_sha256={k:hashlib.sha256((assets/(k+".json")).read_bytes()).hexdigest() for k in stocks})
    save(root/"results.json",result)
    lines=["# SMOG 24 格编制 AI 复训","",f"第 {chosen} 轮入选。6 轮共 96 局双边 PPO 训练，累计 {sum(result['decisions'].values()):,} 条决策样本。入选版本训练了 {chosen*16} 局，使用前 {sum(result['selected_decisions'].values()):,} 条样本。第 3 轮和第 6 轮在相同的 8 组换边对局上选模，共 32 局。选模后冻结参数，另跑 40 组换边复测，共 80 局。","",
        "训练保留现有空战、班组战术和旧式编制搭配参数，更新出兵、编制选择、群指挥和经济模型。前 32 组复测使用固定卡组，每组双方使用相同的 24 格，另 8 组检查双方都不限制目录的表现。每组交换候选模型与原模型的出生侧，锁定地图、种子、初始资金和收入。","",
        "| 测试 | 组数 | 据点分差 | 综合分差 | 综合分差约 95% 区间 | 综合占优 / 落后 / 持平 | 战损折价差 |",
        "|---|---:|---:|---:|---:|---:|---:|"]
    for key,label in [("maps","八图 200 秒"),("long_maps","八图 360 秒"),("holdout","随机训练场留出 144 秒"),("deck","固定卡组合计"),("open_market","全目录八图 240 秒")]:
        r=result[key]
        q=r["quality"]
        low,high=q["interval"]
        lines.append(f"| {label} | {r['games']//2} | {r['scores']['diff']:+.2f} | {q['diff']:+.2f} | {low:+.2f} 至 {high:+.2f} | {' / '.join(map(str,q['wld']))} | {r['losses']['diff']:+.2f} |")
    lines+=["","差值均为候选减原版，先按出生侧配对再平均。战损折价越低越好。综合分计入据点、战备、欠补、战损、闲置资金、误伤及阵线拥挤。区间使用配对均值加减 1.96 倍标准误，小样本只作参考。",f"80 局复测中，{result['finished']} 局在截点前决出胜负。该表反映开局和中段表现，不能据此推断整局胜率。","","## 正式地图 360 秒对照","","| 地图 | 据点分差 | 综合分差 | 战损折价差 |","|---|---:|---:|---:|"]
    for i in range(0,16,2):
        pair=data["long_maps"][i:i+2]
        r=compare(pair)
        lines.append(f"| {maps[pair[0]['map']]} | {r['scores']['diff']:+.2f} | {r['quality']['diff']:+.2f} | {r['losses']['diff']:+.2f} |")
    lines+=["","每张图只有一组 360 秒对照。不同地图所用卡组也不同，不能单独归因于地图。","","[各轮记录](run/learning.json) · [候选选择](run/selection.json) · [分项结果](results.json) · [训练权重](SMOG-DeckAI.zip)"]
    (root/"复训报告.md").write_text("\n".join(lines)+"\n",encoding="utf8")
if __name__=="__main__":report(Path(sys.argv[1]))
