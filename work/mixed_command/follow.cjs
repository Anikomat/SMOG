// Build one self-contained desktop comparison from the two observation windows.
'use strict'
const fs = require('node:fs')
const path = require('node:path')
const assert = require('node:assert/strict')
const { maps: allMaps, mapSeed, state, stageIndex, n, sum, quiet, loadBatch, followUp } = require('./observations.cjs')
const [output, ...files] = process.argv.slice(2)
const scope = files[0]?.startsWith('--maps=') ? files.shift().slice(7).split(',') : [...allMaps.keys()]
const maps = new Map(scope.map(id => [id, allMaps.get(id)]))
assert(scope.length && maps.size === scope.length && scope.every(id => allMaps.has(id)), 'Unknown or duplicate maps')
const specified = files[0]?.startsWith('--seeds=') ? files.shift().slice(8).split(',').map(Number) : null
const width = files.length / 4
assert(Number.isInteger(width) && width >= 2, 'Expected equal batches for old 15, old 30, new 15 and new 30')
const seeds = specified ?? ['各图默认', 270101]
if (specified) assert(seeds.length === width && new Set(seeds).size === width && seeds.every(Number.isInteger), 'Unexpected seeds')

const actions = [
  ['carrier_move', 'carrier_stop'], ['car_move', 'car_stop'], ['pickup'],
  ['advance', 'march'], ['house', 'to_house'], ['arrived', 'hold', 'staged']
]
const timeGroups = [
  [...actions[0], ...actions[1]], actions[2], actions[3], ['cover', ...actions[4]], actions[5]
]
const levels = ['附近未采到地面目标', '无报告', '武器不适用', '射程不足', '射界受阻', '乘车时有射界', '班中心有射界']

function gameSummary(g, follow, kind) {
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
    row.push(times, r.rapid ?? null, r.return_flag ?? null, r.switch_role ?? null,
      r.indoors ?? null, r.indoor_pick ?? null, r.temp_pick ?? null, r.house_claim ?? null)
    return row
  })
  const orders = a.every(r => Number.isInteger(r.retask)) ? [
    sum(a, 'retask'), sum(a, 'rapid'), sum(a, 'return_flag'), sum(a, 'switch_role'),
    sum(a, 'last') - sum(a, 'born') + a.length, n(a, r => r.capture), n(a, r => r.indoors), sum(a, 'hunt_shift')
  ] : null
  // Fixed exposure from entry, irrespective of subsequent loss or withdrawal.
  // Counts at every minute share exactly the same denominator per curve.
  const cohorts = [5, 10].map(minutes => {
    const eligible = a.filter(r => g.time - r.born >= minutes * 300)
    const counts = Array.from({length: minutes}, (_, i) =>
      n(eligible, r => r.first >= r.born && r.first - r.born <= (i + 1) * 300))
    assert(counts.every((v, i) => v <= eligible.length && (!i || v >= counts[i - 1])))
    return [eligible.length, ...counts]
  })
  // A report and sufficient range do not imply an unobstructed shot.
  // Earlier fire is possible between two one-second observations.
  const close = a.filter(r => r.first_close >= 0)
  const exchange = close.filter(r => r.first >= 0)
  const later = exchange.filter(r => r.first >= r.first_close)
  const contact = {
    first: close.map(r => r.first_close - r.born),
    fire: a.filter(r => r.first >= 0).map(r => r.first - r.born),
    delay: later.map(r => r.first - r.first_close),
    early: exchange.length - later.length, hit: n(exchange, r => r.hits)
  }
  const survival = [n(a, r => r.survive === 0), n(a, r => r.survive > 0 && r.first >= 0),
    n(a, r => r.survive > 0 && r.hits), n(a, r => r.indoors && r.indoor_shots),
    n(a, r => r.indoors && !r.reachable), ...g.scores, g.winner]
  // A burst in a building still represents a single participating squad.
  // A fleeting shot can also fall between two lines of sight sampled at 1 Hz.
  let rooms = null
  if (a.every(r => ['indoors', 'indoor_pick', 'indoor_shots', 'indoor_hits', 'temp_pick', 'temp_shots']
    .every(k => Number.isInteger(r[k]) && r[k] >= 0))) {
    const entered = a.filter(r => r.indoors || r.indoor_shots)
    rooms = [entered.length, n(entered, r => !r.indoor_pick && !r.indoor_shots),
      n(entered, r => r.indoor_pick && !r.indoor_shots), n(entered, r => r.indoor_shots && !r.indoor_hits),
      n(entered, r => r.indoor_hits), n(entered, r => r.temp_pick || r.temp_shots),
      n(entered, r => r.temp_shots), n(entered, quiet), n(entered, r => r.status === 'dead')]
    assert.equal(rooms[0], rooms[1] + rooms[2] + rooms[3] + rooms[4])
    assert.equal(s[7], rooms[3] + rooms[4])
    assert(rooms[6] <= rooms[5] && rooms[6] <= s[7])
  }
  return { name, kind, seed: g.seed, seconds: g.time / 5, s, q, orders, cohorts, contact, survival, rooms }
}

// Match the clock too. A quicker win prevents later reinforcements from
// arriving, so additionally truncate *both* ledgers at the earlier result.
// Only births and first fire have the timestamps needed for this comparison.
const rounds = [[], []]
const timing = new WeakMap()
let keys
for (let i = 0; i < files.length; i += 2 * width) {
  const pair = [0, width].map(offset => {
    const limit = offset === 0 ? 4500 : 9000
    const games = loadBatch(files.slice(i + offset, i + offset + width), maps)
    games.forEach((g, index) => {
      const kind = Math.floor(index / maps.size)
      if (!specified && kind === 0) assert.equal(g.seed, mapSeed(g.map), 'Pass the map seeds first')
      else {
        seeds[kind] ??= g.seed
        assert.equal(g.seed, seeds[kind], 'Use one seed for all maps in each additional file, in the same order')
      }
      assert(g.time === limit || (g.time < limit && g.winner >= 0), 'Unexpected observation window')
    })
    const sample = games.map(g => g.map + '/' + g.seed).sort()
    if (keys) assert.deepEqual(sample, keys, 'Different scenarios')
    keys = sample
    return games
  })
  const follow = followUp(...pair)
  for (const [index, batch] of pair.entries()) {
    rounds[index].push(batch.map((g, j) => {
      const result = gameSummary(g, index ? null : follow, Math.floor(j / maps.size))
      timing.set(result, g.states.map(r => [r.born, r.first]))
      return result
    }))
  }
}

const key = g => g.name + '/' + g.seed
for (const [before, after] of rounds) {
  const lookup = new Map(after.map(g => [key(g), g]))
  for (const x of before) {
    const y = lookup.get(key(x))
    const stop = Math.round(5 * Math.min(x.seconds, y.seconds))
    for (const g of [x, y]) {
      const seen = timing.get(g).filter(([entry]) => entry <= stop)
      g.matched = [stop / 5, seen.length, n(seen, ([, fire]) => fire >= 0 && fire <= stop)]
      if (g.seconds === stop / 5) assert.deepEqual(g.matched.slice(1), g.s.slice(0, 2))
      timing.delete(g)
    }
  }
}

// Keep the paired games visible. Two pooled percentages can change just
// because one opening produced more reinforcements in a fast victory.
function secondsOfMedian(ticks) {
  if (!ticks.length) return ''
  const a = ticks.slice().sort((x, y) => x - y)
  return (a[Math.floor(a.length / 2)] + a[Math.floor((a.length - 1) / 2)]) / 10
}

function csvComparison() {
  const headings = ['对局秒数', '入场班', '开火班', '开火率', '命中班', '未开火全灭班', '在场未开火班',
    '进过据点的班', '进楼班', '楼内开火班', '楼内发射', '楼内命中', '改派', '30秒内改派',
    '每100班分钟的30秒内改派', '60秒内改回原据点', '主攻与外围互换',
    ...[5, 10].flatMap(m => [`可观察${m}分钟的入场班`, `入场后${m}分钟内开火班`, `入场后${m}分钟内开火率`])]
  headings.push('射程内有报告的班', '其中开过火', '其中命中过', '入场到首次射程内报告中位秒数',
    '入场到首发中位秒数', '射程内报告后首次开火班', '其中30秒内首发班', '报告后首发中位秒数', '首发早于首次射程内报告班')
  headings.push('全灭班', '开火后尚有成员存活', '命中后尚有成员存活', '进楼且有楼内射击', '进楼且未采到射程内报告',
    '阵营0得分', '阵营1得分', '胜方编号（-1未决）')
  headings.push('进楼未采到室内射界且未在楼内开火', '进楼采到室内射界但未在楼内开火',
    '楼内开火无命中班', '楼内命中班', '临时进楼班', '临时驻楼开火班', '进楼后仍在场且从未开火班', '进楼后从未开火全灭班')
  const values = ({ seconds, s, orders: a, cohorts, contact: c, survival, rooms, matched: m }) => [
    seconds, s[0], s[1], s[0] ? (100 * s[1] / s[0]).toFixed(2) + '%' : '',
    ...s.slice(2, 5), a?.[5], a?.[6], s[7], s[6], s[5], a?.[0], a?.[1],
    a?.[4] ? (30000 * a[1] / a[4]).toFixed(2) : '', a?.[2], a?.[3],
    ...cohorts.flatMap(row => [row[0], row.at(-1), row[0] ? (100 * row.at(-1) / row[0]).toFixed(2) + '%' : '']),
    c.first.length, c.delay.length + c.early, c.hit, secondsOfMedian(c.first), secondsOfMedian(c.fire),
    c.delay.length, n(c.delay, ticks => ticks <= 150), secondsOfMedian(c.delay), c.early, ...survival,
    ...(rooms ? rooms.slice(1) : Array(8).fill(null)),
    m[1], m[2], m[1] ? (100 * m[2] / m[1]).toFixed(2) + '%' : ''
  ]
  headings.push('共同截止前入场班', '共同截止前开火班', '共同截止前开火率')
  const rows = [['观察上限（分钟）', '地图', '种子', '开火率变化（百分点）', '共同截止秒数',
    ...headings.flatMap(name => [name + ' · 改动前', name + ' · 发布版'])]]
  for (const [i, [before, after]] of rounds.entries()) {
    const lookup = new Map(after.map(g => [key(g), g]))
    for (const x of before) {
      const y = lookup.get(key(x))
      const delta = x.s[0] && y.s[0] ? (100 * (y.s[1] / y.s[0] - x.s[1] / x.s[0])).toFixed(2) : ''
      const a = values(x), b = values(y)
      assert.equal(a.length, headings.length)
      assert.equal(b.length, headings.length)
      rows.push([15 * (i + 1), x.name, x.seed, delta, x.matched[0], ...a.flatMap((v, k) => [v, b[k]])])
    }
  }
  const quote = v => '"' + String(v ?? '').replaceAll('"', '""') + '"'
  return '\uFEFF' + rows.map(row => row.map(quote).join(',')).join('\r\n') + '\r\n'
}

const orders = rounds.every(pair => pair.every(batch => batch.every(g => g.orders)))
const data = JSON.stringify({ names: [...maps.values()], rounds, orders, seeds, grouped: !specified && seeds.length > 2 }).replaceAll('<', '\\u003c')
const template = fs.readFileSync(path.join(__dirname, 'participation.html.in'), 'utf8')
fs.mkdirSync(output, { recursive: true })
fs.writeFileSync(path.join(output, '两版逐局对照.csv'), csvComparison())
fs.writeFileSync(path.join(output, '步兵交火复盘.html'), template.replace('__DATA__', () => data))
console.log('Survivors without fire', rounds.map(pair => pair.map(batch => batch.reduce((n, g) => n + g.q.length, 0))))
