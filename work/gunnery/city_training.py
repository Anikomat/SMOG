"""Paired retraining and a holdout against the actual shipped policy.
The local candidate stays outside the live assets until reviewed.
"""
import sys
import run

def main():
    run.HERE = run.HERE / "city_shots"
    run.SPLITS = {"train": (22710000, 32760), "dev": (23150000, 4200), "test": (24290000, 8400)}
    import fit
    if "--reuse" not in sys.argv:
        jobs = [(part, start+i, min(count-i, 1260))
                for part, (start, count) in run.SPLITS.items() for i in range(0, count, 1260)]
        logs = run.batch(run.collect, jobs, 4)
        for part in run.SPLITS:
            run.write(run.HERE/"data"/(part+".json"), [row for row in logs if row[0]==part])
    fit.fit()
    fit.verify()
    candidate = run.read(run.HERE/"candidate.json")
    candidate["run"] = "city-01"
    run.write(run.HERE/"candidate.json", candidate)
    parent = run.read(run.GAME/"assets/mobile_fire.json")
    data = fit.prepare("test")
    policies = {}
    for key, model in [("current", parent), ("candidate", candidate)]:
        prediction = fit.predict(fit.decode(model), data[0])[0]
        a = fit.choose(prediction, data[2], model["margin"])
        policies[key] = fit.stats(data, a)
    policies["split"] = {s:len(run.dataset(s)) for s in run.SPLITS}
    run.write(run.HERE/"comparison.json", policies)
    for key in ("current", "candidate"):
        report=policies[key]
        print(key, report["n"],report["utility"],report["travel"],report["by_role"]["infantry"])
if __name__=="__main__":
    main()
