"""Combine the predeclared, paired live-policy holdouts. Never deploy a model."""
import argparse
import hashlib
import io
import json
import subprocess
import tarfile
from pathlib import Path
from statistics import mean

from episodes import GAME, LOCAL
from city_compare import PRESETS, passes, rules_digest

SEEDS = (337021, 338021, 339021)
RESIDUAL_SEEDS = (341021, 342021, 343021)


def review(blocks, seeds=SEEDS):
    """Report [challenger, incumbent] means; each pair swaps starting sides."""
    if tuple(b['seed'] for b in blocks) != seeds:
        raise ValueError('Unexpected, incomplete or repeated seed blocks')
    if any(b['games'] != 16 or len(b['pairs']) != 8 or b['hashes'] != blocks[0]['hashes']
           for b in blocks):
        raise ValueError('Mismatched matches, maps, policies or game rules')
    pairs = [p for b in blocks for p in b['pairs']]
    total = {k: [mean(b['mean'][k][s] for b in blocks) for s in (0, 1)]
             for k in ('scores', 'loss', 'power', 'guns', 'tk', 'points', 'short')}
    moscow = [b['pairs'][0] for b in blocks]
    # Set before the last three blocks. Do not tune on rejected holdouts.
    checks = {
        'two_blocks': sum(bool(b['passed']) for b in blocks) >= 2,
        'mean_score': mean(pairs) > 0,
        'moscow': mean(moscow) >= 0,
        'loss': total['loss'][0] <= 1.08 * total['loss'][1],
        'friendly': total['tk'][0] <= total['tk'][1] + 1,
        'short': all(b['mean']['short'] == [0, 0] for b in blocks)
    }
    return dict(games=2*len(pairs), mean=total, moscow_deltas=moscow,
                paired_score_delta=mean(pairs),
                paired_sign_counts=[sum(p > 0 for p in pairs), sum(p == 0 for p in pairs),
                                    sum(p < 0 for p in pairs)],
                checks=checks, passed=all(checks.values()))


CITY_SOURCE = '82956125261d22f35e030d8b2aa2b54183282aab'


def archived_inputs():
    """Read the original run inputs from Git, without replacing the working tree."""
    paths = ['godot/sim/*.gd', 'godot/assets/*.json',
             'godot/tests/formation_arena.gd', 'godot/tests/arenas.gd']
    try:
        pack = subprocess.check_output(['git', 'archive', '--format=tar', CITY_SOURCE, *paths],
                                       cwd=GAME.parent, stderr=subprocess.PIPE)
    except (FileNotFoundError, subprocess.CalledProcessError) as exc:
        raise SystemExit(f'Archive verification needs Git and commit {CITY_SOURCE} in this checkout.') from exc
    with tarfile.open(fileobj=io.BytesIO(pack), mode='r:') as tar:
        return {item.name.removeprefix('godot/'): tar.extractfile(item).read()
                for item in tar if item.isfile() and item.name.startswith('godot/')}


def verify(record, *, archive=None):
    """Recompute the screens from the published summaries, without private run directories."""
    if record['schema'] != 'SMOG-city-1':
        raise ValueError('Unknown validation format')
    fingerprints = record['baseline_sha256']
    for name in ('formation_policy', 'validated_ai', 'fire_selection', 'mobile_fire', 'ground_pace'):
        path = f'assets/{name}.json'
        data = (GAME / path).read_bytes() if archive is None else archive[path]
        if hashlib.sha256(data).hexdigest() != fingerprints[name]:
            raise ValueError(f'Input {name} does not match the evaluated policy')
    # The raw run hash includes all input bytes. Git normalizes .gd scripts
    # on checkout. Reconstruct their recorded endings, leaving JSON untouched.
    rules = rules_digest(record['crlf_scripts'], archive=archive)
    form = record['formation']
    parent = form['residual']
    final = parent['presets']
    if (tuple(final['maps']) != PRESETS or final['seed'] != 347021
            or final['hashes'] != parent['screen']['blocks'][0]['hashes']
            or parent['parent']['sha256'] != fingerprints['formation_policy']):
        raise ValueError('Confirmation maps, seed or frozen model changed')
    blocks = [form['first'], record['joint']['live'], final]
    for trial, seeds in ((form['expanded'], SEEDS), (parent['screen'], RESIDUAL_SEEDS)):
        if review(trial['blocks'], seeds) != trial['result']:
            raise ValueError('Stored multi-seed decision is inconsistent')
        blocks.extend(trial['blocks'])
    for block in blocks:
        hashes = block['hashes']
        avg, pairs = block['mean'], block['pairs']
        if (hashes['rules_and_maps'] != rules or hashes['baseline'] != fingerprints['validated_ai']
                or hashes['basekit'] != fingerprints['formation_policy'] or block['games'] != 16
                or abs(mean(pairs) - (avg['scores'][0] - avg['scores'][1])) > 1.e-7
                or block['passed'] != passes(pairs, avg, block is final)):
            raise ValueError(f"Rules, scores or selection mismatch for seed {block['seed']}")
    if form['selected'] != 'baseline' or final['passed']:
        raise ValueError('Unexpected promotion for archived city trials')
    return f"Verified 5 policies, rules and maps, {len(blocks)} paired blocks ({16*len(blocks)} games)"


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, default=LOCAL)
    parser.add_argument('--residual', action='store_true', help='evaluate a new policy on fresh seeds')
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument('--verify-archive', action='store_true', help='check the original inputs from Git commit 8295612')
    mode.add_argument('--verify', action='store_true', help='check the published record against this checkout')
    args = parser.parse_args()
    if args.verify or args.verify_archive:
        archive = archived_inputs() if args.verify_archive else None
        print('Inputs:', CITY_SOURCE if args.verify_archive else 'current checkout')
        path = Path(__file__).with_name('validation-city.json')
        print(verify(json.loads(path.read_text(encoding='utf8')), archive=archive))
        raise SystemExit(0)
    prefix, seeds = ('city_parent', RESIDUAL_SEEDS) if args.residual else ('city_pack', SEEDS)
    data = []
    for seed in seeds:
        folder = args.root / f'{prefix}_trial_{seed}'
        manifest = json.loads((folder / 'run.json').read_text(encoding='utf8'))
        report = json.loads((folder / 'report.json').read_text(encoding='utf8'))
        if manifest != {'seed': seed, 'hashes': report['hashes']} or 'kit' not in report['hashes']:
            raise ValueError(f'Unfinished or mismatched run {folder.name}')
        data.append(report)
    result = review(data, seeds)
    (args.root / f'{prefix}_review.json').write_text(
        json.dumps(dict(blocks=data, result=result), allow_nan=False, indent=2) + '\n', encoding='utf8')
    print(result)
