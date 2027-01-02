"""Offline regression tests for the SMOG self-play estimator."""
import copy
import json
import unittest

import numpy as np
import field_fit as fit


def example():
    rng = np.random.default_rng(29)
    output = []
    for k in range(1, 7):
        for i, m in enumerate(fit.MAPS):
            rows = []
            purchases = []
            for head, dim in fit.WIDTHS.items():
                for j in range(10):
                    x = np.zeros((2, dim))
                    x[1, 0] = 1.
                    c = int(rng.integers(2))
                    stats = {key: 0 for key in fit.STATS}
                    for key in ["first", "early", "fire", "hit", "room", "inside", "alive"]:
                        stats[key] = c
                    if head == "gate":
                        purchases.append([101 + j, 0, c, j, 123])
                    rows.append(dict(head=head, ids=[-1, 10] if head == "window" else [0, 1],
                                     team=0, group=j, adopted=True, features=x.tolist(), choice=c,
                                     prob=[.5, .5], prior=[0., 0.], tick=101 + j, count=1,
                                     age=450 if head == "window" else 1000, outcome=stats))
            output.append(dict(map=m, round=k, seed=7811151+1009*(k-1)+37*i, squads=2, fire=1,
                               room=1, time=4500, winner=-1, rows=rows, purchases=purchases, unpaid=0))
    return output


def pack(games):
    return ("\n".join(json.dumps(m) for m in games) + "\n").encode()


class FieldTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.games = example()

    def test_policy_derivative(self):
        # Unequal probabilities and a rarely chosen alternative expose
        # missing importance weights that a uniform example cannot.
        x = np.array([[.1, .6], [.3, -.5], [.95, .65]])
        logits = np.array([1.6, .25, -.25])
        base = fit.softmax(logits)
        p = .8 * base + .2 / len(x)
        item = dict(x=x, prior=logits, p=p, c=2)
        gain = -.8
        gradient, fisher = fit.score_terms(item, gain)
        eps = 1.e-5
        def objective(z):
            return gain * fit.softmax(logits + x @ z)[2] / p[2]
        expected = [(objective(d) - objective(-d)) / (2 * eps) for d in eps * np.eye(2)]
        np.testing.assert_allclose(gradient, expected, atol=1e-9)
        np.testing.assert_allclose(fisher, x.T @ (np.diag(base) - np.outer(base, base)) @ x, atol=1e-10)
        shifted, invariant = fit.score_terms(dict(item, x=x+[.3, .1]), gain)
        np.testing.assert_allclose(shifted, gradient, atol=1e-10)
        np.testing.assert_allclose(invariant, fisher, atol=1e-10)

    def test_reward(self):
        neutral = {key: 0 for key in fit.STATS}
        for head in fit.WIDTHS:
            self.assertEqual(fit.reward(head, dict(neutral, drop=1)), 0.)
            self.assertGreater(fit.reward(head, dict(neutral, fire=1, hit=1, room=1, inside=1)),
                               fit.reward(head, dict(neutral, fire=1, hit=1)))
            self.assertLess(fit.reward(head, dict(neutral, lost=1)), 0.)

    def test_arm_and_holdout(self):
        model, detail = fit.fit(pack(self.games))
        for key, width in fit.WIDTHS.items():
            self.assertEqual(width, len(model[key]))
            self.assertGreater(model[key][0], 0)
            self.assertEqual(model[key][1:], [0] * (width-1))
            self.assertEqual(detail[key]['validation']['different'], 80)
            self.assertEqual(detail[key]['train'], 400)
        changed = copy.deepcopy(self.games)
        for game in changed[-8:]:
            for row in game['rows']:
                row['outcome']['control'] = 1 - 2 * row['choice']
        other, _ = fit.fit(pack(changed))
        self.assertEqual(model, other)

    def test_window_log(self):
        data = copy.deepcopy(self.games[:1])
        windows = [a for a in data[0]["rows"] if a["head"] == "window"]
        for i, row in enumerate(windows):
            row["features"][1][1] = i % 2
        summary = fit.window_results(data)
        for key in ("ready", "watch"):
            self.assertEqual(sum(g["n"] for g in summary[key].values()), 5)
            for arm, result in summary[key].items():
                self.assertEqual(result["inside"], result["n"] if arm == "post" else 0)

    def test_paid_entrance(self):
        # A retry, an identical group ID on the other team, or a repeated
        # learning label cannot spend a transaction twice.
        old = copy.deepcopy(self.games[0])
        old.pop("purchases")
        with self.assertRaisesRegex(ValueError, "payment log"):
            next(fit.read(pack([old])))
        for i, replacement in enumerate([81, 1, 2, 70, 0]):
            g = copy.deepcopy(self.games[0])
            g['purchases'][0][i] = replacement
            with self.assertRaises(ValueError):
                next(fit.read(pack([g])))
        g = copy.deepcopy(self.games[0])
        g['rows'].append(g['rows'][0])
        with self.assertRaises(ValueError):
            next(fit.read(pack([g])))
        g = copy.deepcopy(self.games[0])
        g['rows'][0]['outcome']['first_away'] = 1.
        with self.assertRaises(ValueError):
            next(fit.read(pack([g])))

    def test_inconsistent_outcomes(self):
        for change in ({"fire": 0, "first": 1}, {"fire": 1, "lost": 1}, {"inside": 1, "hit": 0},
                       {"control": -2}, {"retask": 8}, {"close": -1}, {"first": 0, "early": .5}):
            game = copy.deepcopy(self.games[0])
            game["rows"][0]["outcome"].update(change)
            with self.assertRaises(ValueError):
                next(fit.read(pack([game])))

    def test_bad_sample(self):
        for field, value in [('prob', [.1, .9]), ('features', []), ('prior', [-1., 0.]), ('choice', 4),
                             ('tick', -1), ('age', 20), ('head', 'other')]:
            game = copy.deepcopy(self.games[0])
            game['rows'][0][field] = value
            with self.assertRaises(ValueError):
                next(fit.read(pack([game])))
        for group in [self.games[:-1], self.games + self.games[0:1]]:
            with self.assertRaises(ValueError):
                list(fit.read(pack(group)))


if __name__ == '__main__':
    unittest.main()
