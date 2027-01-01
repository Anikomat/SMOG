"""Compare two air/support policies with sides swapped. Training is opt-in."""
import argparse
import json
import os
import random
from concurrent.futures import ThreadPoolExecutor
from copy import deepcopy
from pathlib import Path
from worker import D, G, MAPS, SCENARIOS, SUPPORT, play_air, prepare, write_json

def baseline():
    path = G/'assets/air_policy.json'
    return {'air_policy': json.loads(path.read_text(encoding='utf-8-sig')),
            'support': deepcopy(SUPPORT)}

def step(model, direction, weight):
    new = deepcopy(model)
    for head, vec in direction.items():
        coeff = new[head]['weights']
        bounds = [(1.2, 3.5), (.4, .99)] if head == 'support' else [(-8., 8.)]*len(coeff)
        for i, (delta, (lo, hi)) in enumerate(zip(vec, bounds, strict=True)):
            coeff[i] = min(hi, max(lo, coeff[i]+weight*delta))
    return new

def pair(pool, workers, opts, scenario, first, second):
    sides = ((first, second), (second, first))
    tasks = [pool.submit(play_air, d, *scenario, *policies, opts.timeout)
             for d, policies in zip(workers, sides)]
    rows = [task.result() for task in tasks]
    # Subtract the same map's reverse match to cancel fixed spawn advantages.
    margin = sum(row['score'][i]-row['score'][1-i] for i, row in enumerate(rows))*.5
    hits = {k:sum(side[k] for r in rows for side in r['hits']) for k in ('air','support','exposed')}
    changed = any(a['targets']!=b['targets'] for a,b in zip(rows[0]['metrics'],rows[1]['metrics']))
    choices = any(a['choices']!=b['choices'] for a,b in zip(rows[0]['metrics'],rows[1]['metrics']))
    credit = sum(r['metrics'][i]['interception_credit']-r['metrics'][1-i]['interception_credit']
                 for i,r in enumerate(rows))*.5
    return {'margin':margin, 'net_margin':margin-credit, 'hits':hits,
            'changed_targets':changed, 'changed_choices':choices, 'games':rows}

def coverage(rows):
    return {'pairs':len(rows), 'games':2*len(rows),
            'seeds':[r['games'][0]['seed'] for r in rows],
            'maps':{m:sum(r['games'][0]['map']==m for r in rows) for m in MAPS},
            'calls':{k:sum(r['hits'][k] for r in rows) for k in ('air','support','exposed')},
            'changed_choices':sum(r['changed_choices'] for r in rows),
            'changed_targets':sum(r['changed_targets'] for r in rows),
            'changed_net':sum(abs(r['net_margin'])>1.e-8 for r in rows)}

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--scenario', choices=SCENARIOS, default='support')
    parser.add_argument('--map', choices=MAPS)
    parser.add_argument('--seed', type=int, default=940600)
    parser.add_argument('--ticks', type=int, default=150)
    parser.add_argument('--timeout', type=int, default=900)
    parser.add_argument('--rounds', type=int, default=0, help='paired perturbations before held-out evaluation')
    parser.add_argument('--pairs', type=int, default=1, help='held-out side-swapped comparisons')
    parser.add_argument('--head', choices=('air','support','both'))
    parser.add_argument('--candidate', type=Path, help='joint or air-support JSON')
    parser.add_argument('--output', type=Path)
    opts = parser.parse_args()
    if not opts.head: opts.head='air' if opts.scenario in ('air','patrol','intermittent') else 'both'
    if opts.rounds<0 or opts.pairs<1 or opts.ticks<1 or opts.timeout<1 or opts.seed<0:
        parser.error('Expected nonnegative rounds and seed, and positive pairs, ticks and timeout')
    if not (G/'tests/frontage_score.gd').is_file():
        parser.error('Missing frontage_score.gd')
    out = (opts.output or D/'pools'/f'air_run_{os.getpid()}').resolve()
    out.mkdir(parents=True, exist_ok=False)
    workers = [prepare(f'air_{i}',parent=out) for i in range(2)]
    base = baseline()
    write_json(out/'baseline.json',base)
    current = deepcopy(base)
    if opts.candidate:
        cfg = json.loads(opts.candidate.read_text(encoding='utf-8-sig'))
        if cfg.get('schema')=='air-sector-3': cfg = {'air_policy':cfg}
        if cfg.get('schema')=='support-1': cfg = {'support':cfg}
        for key in current:
            if key not in cfg: continue
            if cfg[key].get('schema',current[key]['schema'])!=current[key]['schema']:
                parser.error(f'Incompatible schema for {key}')
            current[key]['weights'] = cfg[key]['weights']
        if not current.keys() & cfg.keys():
            parser.error('Candidate must include air_policy or support')
    rng = random.Random(opts.seed)
    training,heldout=[],[]
    with ThreadPoolExecutor(max_workers=2) as pool:
        for i in range(opts.rounds+opts.pairs):
            train = i<opts.rounds
            j = i if train else i-opts.rounds
            key = opts.map or MAPS[(j+j//4)%len(MAPS)]
            seed = opts.seed+j+(1000000 if opts.rounds and not train else 0)
            scenario = (key,seed,opts.ticks,opts.scenario)
            if train:
                # Separate perturbations so unrelated air outcomes cannot
                # move support weights. Rotate the order across DEFCON cycles.
                head = opts.head if opts.head!='both' else ('support','air')[(j+j//4+j//8)%2]
                if head=='air':
                    weights = current['air_policy']['weights']
                    delta = [rng.gauss(0.,.06) for _ in weights]
                    if opts.scenario in ('patrol','intermittent'):
                        # Contrast the two legal fighter task inputs of the
                        # frozen 21x8x1 air-sector-3 network.
                        for h in range(8):
                            bias = rng.uniform(.45,1.)*(1. if weights[176+h]>0 else -1.)
                            delta[h*22]-=bias
                            delta[h*22+1]+=bias
                    direction = {'air_policy':delta}
                else:
                    direction = {'support':[rng.gauss(0.,.35),rng.gauss(0.,.12)]}
                result = pair(pool, workers, opts, scenario, step(current,direction,1.), step(current,direction,-1.))
                result['head'] = head
                if not result['hits'][head]: direction.clear()
                if head=='air' and not result['changed_choices']: direction.clear()
                if 'support' in direction:
                    if not result['hits']['exposed']: direction['support'][0] = 0.
                    if not result['changed_targets']: direction.clear()
                if abs(result['net_margin'])>1.e-8:
                    current = step(current,direction,.23*max(-1.,min(1.,result['net_margin']/45.)))
                training.append(result)
                write_json(out/'candidate.json',current)
                write_json(out/'support_policy.json',current['support'])
                write_json(out/'air_policy.json',current['air_policy'])
            else:
                result = pair(pool, workers, opts, scenario, current, base)
                heldout.append(result)
            label = 'train' if train else 'eval'
            write_json(out/f'{label}_{j:04}.json',result)
            print(label, j, scenario, result['margin'], result['hits'], flush=True)
    guard={'scenario':opts.scenario,'ticks':opts.ticks,'head':opts.head,'baseline':'baseline.json',
           'training':coverage(training),'evaluation':coverage(heldout),
           'mean_margin':sum(r['margin'] for r in heldout)/len(heldout),
           'mean_net_margin':sum(r['net_margin'] for r in heldout)/len(heldout),
           'published':False}
    write_json(out/'guard.json',guard)
    print(out)

if __name__=='__main__':
    main()
