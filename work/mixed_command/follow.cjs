// Build one self-contained desktop comparison from the two observation windows.
'use strict'
const fs = require('node:fs')
const path = require('node:path')
const assert = require('node:assert/strict')
const { maps, state, stageIndex, n, sum, quiet, loadBatch, followUp } = require('./observations.cjs')
const [output, ...files] = process.argv.slice(2)
assert.equal(files.length, 8, 'Expected old 15, old 30, new 15 and new 30, two logs each (map seed then 270101)')

const actions = [
  ['carrier_move', 'carrier_stop'], ['car_move', 'car_stop'], ['pickup'],
  ['advance', 'march'], ['house', 'to_house'], ['arrived', 'hold', 'staged']
]
const timeGroups = [
  [...actions[0], ...actions[1]], actions[2], actions[3], ['cover', ...actions[4]], actions[5]
]
const levels = ['附近未采到地面目标', '无报告', '武器不适用', '射程不足', '射界受阻', '乘车时有射界', '班中心有射界']

function gameSummary(g, follow) {
  const a = g.states
  const name = maps.get(g.map)
  const survivors = a.filter(quiet)
  const s = [g.rifle, g.ordinary_fire, g.ordinary_hit, g.ordinary_silent, survivors.length,
    sum(a, 'indoor_hits'), sum(a, 'indoor_shots'), n(a, r => r.indoor_shots)]
  const q = survivors.map(r => {
    const action = actions.findIndex(group => group.includes(r.state))
    const stage = stageIndex(r)
    const row = [name + ' / ' + g.seed, [r.team, r.g, r.id].join(' · '), r.sku ? '机枪' : '步枪',
      state[r.state], levels[stage], r.survive, r.closest >= 100000 ? null : r.closest,
      r.compatible ? r.range_gap : null, r.foot_dist, r.passenger / 5, (r.time.pickup || 0) / 5,
      (r.last - r.born + 1) / 5, r.change_goal, action < 0 ? actions.length : action, stage, r.id, r.g]
    if (follow) {
      const { next, wait } = follow.get(r)
      const outcome = next.status === 'fired' ? (next.hits ? 0 : 1) : next.status === 'dead' ? 2 : quiet(next) ? 3 : 4
      row.push(outcome, wait)
    } else row.push(null, null)
    const ticks = r.last - r.born + 1
    assert.equal(ticks, Object.values(r.time).reduce((sum, v) => sum + v, 0), 'Incomplete observation')
    const times = timeGroups.map(keys => keys.reduce((sum, k) => sum + (r.time[k] || 0), 0))
    times.push(ticks - times.reduce((sum, v) => sum + v, 0))
    row.push(times)
    return row
  })
  return { name, kind: Number(g.seed === 270101), s, q }
}

const rounds = [[], []]
let keys
for (let i = 0; i < files.length; i += 4) {
  const pair = [0, 2].map(offset => {
    const limit = offset === 0 ? 4500 : 9000
    const games = loadBatch(files.slice(i + offset, i + offset + 2))
    games.forEach((g, index) => {
      assert.equal(g.seed === 270101, index >= maps.size, 'Check order of seed files')
      assert(g.time === limit || (g.time < limit && g.winner >= 0), 'Unexpected observation window')
    })
    const sample = games.map(g => g.map + '/' + g.seed).sort()
    if (keys) assert.deepEqual(sample, keys, 'Different scenarios')
    keys = sample
    return games
  })
  const follow = followUp(...pair)
  rounds[0].push(pair[0].map(g => gameSummary(g, follow)))
  rounds[1].push(pair[1].map(g => gameSummary(g)))
}

const data = JSON.stringify({ names: [...maps.values()], rounds }).replaceAll('<', '\\u003c')
const template = fs.readFileSync(path.join(__dirname, 'participation.html.in'), 'utf8')
fs.mkdirSync(output, { recursive: true })
fs.writeFileSync(path.join(output, '步兵交火复盘.html'), template.replace('__DATA__', () => data))
console.log('Survivors without fire', rounds.map(pair => pair.map(batch => batch.reduce((n, g) => n + g.q.length, 0))))
