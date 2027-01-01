"""Split shared parameters in a prepared training worker only.

arena.gd sets Count.foe before constructing Battle. Other drivers leave
it at -1 and retain their usual shared policies, including play_air.
"""
import shutil


def freeze(d, G):
    if d.resolve() == G.resolve() or not (d/'counts.gd').is_file():
        raise ValueError('Expected an instrumented worker, not a game project')
    for name in ('ground_pace', 'group_policy', 'rotation_net'):
        shutil.copyfile(G/'assets'/f'{name}.json', d/f'{name}_ref.json')

    def patch(file, *changes):
        path = d/file
        src = path.read_text(encoding='utf-8-sig')
        for old, new, *expected in changes:
            count = expected[0] if expected else 1
            if src.count(old) != count:
                raise RuntimeError(f'{file}: expected {count} opponent sites for {old!r}')
            src = src.replace(old, new)
        path.write_text(src, encoding='utf-8')

    counts = 'preload("res://counts.gd")'
    patch('counts.gd', ('static func mark(k:String):',
          'static var foe:=-1\nstatic func mark(k:String,team:=-1):\n\tif team>=0 and team==foe: return'))

    # Read references outside assets/, which the per-game installer replaces.
    # All callers pass their own unit/team. No mutable "current team" context
    # can leak from one native batch or steering call into the next.
    for name, field, kind in [('ground_pace', 'policy', 'Dictionary'), ('group_policy', 'rows', 'Array')]:
        original = f'static var {field}:=read_policy()'
        patch(f'sim/{name}.gd', (original, original+f'''
static var reference:=read_policy("res://{name}_ref.json")
static func for_team(team:int) -> {kind}:
	return reference if team>=0 and team=={counts}.foe else {field}
'''))

    pace_mark = ('.mark("ground_pace")', '.mark("ground_pace",u.team)')
    patch('sim/ground_pace.gd',
          ('foot_pace(pace:int)', 'foot_pace(pace:int,team:=-1)'),
          ('policy.cautious', 'for_team(team).cautious'),
          ('policy.bound', 'for_team(team).bound'),
          *[(f'policy.{key}', f'for_team(u.team).{key}') for key in
            ('deadband', 'release', 'follow', 'memory', 'accel', 'brake')],
          pace_mark)
    patch('sim/drive.gd', ('Pace.policy.', 'Pace.for_team(u.team).', 2), pace_mark)
    patch('sim/group_policy.gd',
          ('interval(density:int)', 'interval(density:int,team:=-1)'),
          ('.mark("group_policy")', '.mark("group_policy",team)'),
          ('return rows[3+density]', 'return for_team(team)[3+density]'))
    group = ('Policy.rows[', 'Policy.for_team(g.team)[')
    interval = ('.interval(g.density)', '.interval(g.density,g.team)')
    patch('sim/unit_motion.gd', group, interval,
          ('GroundPace.policy.rejoin', 'GroundPace.for_team(u.team).rejoin'),
          ('foot_pace(u.pace)', 'foot_pace(u.pace,u.team)'))
    patch('sim/order_progress.gd', (*group, 2))
    patch('sim/reinforcements.gd', group)
    patch('sim/spearhead.gd', interval)

    # Independent network, scratch arrays and call count. Only learner
    # decisions contribute to b.rotation.net.calls in the joint arena.
    patch('sim/rotation.gd',
          ('var net:=Neural.new()', 'var net:=Neural.new()\nvar opponent_net:Neural'),
          ('\tavailable=net.load_model()', f'''	if {counts}.foe>=0:
		opponent_net=Neural.new()
		if not opponent_net.load_model("res://rotation_net_ref.json"):
			push_error("Cannot load opponent rotation policy")
	available=net.load_model()'''),
          ('net.decide(b,g,candidates', f'(opponent_net if g.team=={counts}.foe else net).decide(b,g,candidates'))
    # Scripted opposition normally requests fixed support directly. If it
    # builds a target picture, retain the project's default support weights.
    patch('sim/support_target.gd',
          ('weights=Count.support[team]', 'if team!=Count.foe: weights=Count.support[team]'),
          ('Count.mark("support")', 'Count.mark("support",side)'))

    # Both air directors see the same observations at the production
    # decision point, before take-off and combat. The scripted side has a
    # fixed inventory, while purchasing remains a learner decision.
    patch('sim/airspace.gd',
          ('if not b.pilot[t] or b.time<next_react[t]: continue',
           f'if (not b.pilot[t] and t!={counts}.foe) or b.time<next_react[t]: continue'),
          ('director.decide(b,self,t)', f'director.decide(b,self,t,t!={counts}.foe)'))
