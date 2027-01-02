// One row per ordinary squad, including late purchases, passengers and survivors.
// Usage: node review.cjs DIR OFFICIAL.log [SECOND.log ...] [--follow LONG.log ...]
'use strict'
const fs = require('node:fs')
const path = require('node:path')
const assert = require('node:assert/strict')
const { maps: allMaps, state, stage, n, sum, quiet, fired, lost, loadBatch, followUp } = require('./observations.cjs')
const [output, ...files] = process.argv.slice(2)
const scope = files[0]?.startsWith('--maps=') ? files.shift().slice(7).split(',') : [...allMaps.keys()]
const maps = new Map(scope.map(id => [id, allMaps.get(id)]))
assert(scope.length && maps.size === scope.length && scope.every(id => allMaps.has(id)), 'Unknown or duplicate maps')
const followAt = files.indexOf('--follow')
const laterFiles = followAt < 0 ? [] : files.splice(followAt).slice(1)
assert(output && files.length, 'Usage: node review.cjs DIR OFFICIAL.log [SECOND.log ...] [--follow LONG.log ...]')
if (followAt >= 0) assert.equal(laterFiles.length, files.length, 'One follow-up file per seed')
const games = loadBatch(files, maps)
const later = laterFiles.length ? loadBatch(laterFiles, maps) : []
const follow = new Map()
const outcome = r => fired(r) ? (r.hits ? '已开火并命中' : '已开火未命中') :
  lost(r) ? '未开火全灭' : quiet(r) ? '仍在场未开火' : '离场未开火'
if (later.length) {
  for (const [r, { next: x, wait }] of followUp(games, later)) {
    follow.set(r, [outcome(x), wait ?? '', lost(x) ? x.weapon : '', lost(x) ? x.origin : ''])
  }
}
const rows = games.flatMap(g => g.states)
const survivors = rows.filter(quiet)
function csv(name, table) {
  const cell = v => '"' + String(v).replaceAll('"', '""') + '"'
  const lines = table.map(r => r.map(cell).join(',')).join('\r\n')
  fs.writeFileSync(path.join(output, name + '.csv'), '\uFEFF' + lines + '\r\n')
}
function score(label, seed, duration, a) {
  const count = n(a, fired)
  return [label, seed, duration, a.length, count, (count * 100 / a.length).toFixed(2) + '%',
    n(a, r => r.hits), n(a, lost), n(a, quiet), n(a, r => r.status === 'gone'),
    sum(a, 'indoors'), n(a, r => r.indoor_shots), sum(a, 'indoor_shots'), sum(a, 'indoor_hits')]
}
fs.mkdirSync(output, {recursive: true})
csv('战局汇总', [
  ['地图', '种子', '观察秒数', '普通班', '开火班', '开火率', '命中班', '未开火全灭', '在场未开火', '离场未开火',
    '进楼班次', '从楼内开火的班', '楼内发射', '楼内命中'],
  ...games.map(g => score(maps.get(g.map), g.seed, g.time / 5, g.states)),
  score('合计', '', '', rows)
])
if (rows.every(r => Number.isInteger(r.retask))) {
  const orders = (a, map, seed) => {
    const minutes = (sum(a, 'last') - sum(a, 'born') + a.length) / 300
    return [map, seed, a.length, minutes.toFixed(2), sum(a, 'change_goal'), sum(a, 'hunt_shift'),
      sum(a, 'retask'), sum(a, 'rapid'), sum(a, 'switch_role'), sum(a, 'return_flag'),
      (100 * sum(a, 'rapid') / minutes).toFixed(2), n(a, r => quiet(r) && r.change_goal >= 2),
      n(a, r => r.capture), n(a, r => r.indoors), n(a, r => r.indoor_shots), sum(a, 'indoor_hits')]
  }
  csv('改派与驻楼', [
    ['地图', '种子', '普通班', '在场班分钟', '末点变化超150米', '其中死斗', 'AI改派', '30秒内改派', '主攻与外围互换',
      '60秒内改回原据点', '每100班分钟的30秒内改派', '未开火仍在场且末点大改至少两次的班', '进过据点的班', '进楼班', '楼内开火班', '楼内命中'],
    ...games.map(g => orders(g.states, maps.get(g.map), g.seed)),
    ...[...maps].map(([id, name]) => orders(games.filter(g => g.map === id).flatMap(g => g.states), name, '合计')),
    orders(rows, '全部战场', '合计')
  ])
}
csv('在场未开火逐班复盘', [
  ['地图', '种子', '阵营', '集群ID', '班ID', '类型', '余员数', '观察结束状态', '最接近交火的阶段', '首次出现秒', '在场秒',
    '最近敌距米', '最小射程差米', '总路程米', '徒步路程米', '乘车秒', '等车秒', '乘车次数', '终点变化超150米次数',
    '未完令最长原地秒', '距命令末点米', '进楼班次', '到过据点范围', '发射过肩扛防空弹', 'AI改派', '30秒内改派', '主攻与外围互换', '60秒内改回原据点', '死斗末点变化超150米',
    ...(later.length ? ['后续结果', '距首次开火秒', '全灭时最后伤害类型', '全灭时最后来源代码'] : [])],
  ...games.flatMap(g => g.states.filter(quiet).map(r => [
    maps.get(g.map), g.seed, r.team, r.g, r.id, r.sku === 0 ? '步枪' : '机枪', r.survive,
    state[r.state], stage(r), r.born / 5, (r.last + 1 - r.born) / 5,
    r.closest === 100000 ? '' : r.closest, r.compatible ? r.range_gap : '', r.dist, r.foot_dist,
    r.passenger / 5, (r.time.pickup || 0) / 5, r.legs, r.change_goal, r.max_stop / 5, r.end_range < 0 ? '' : r.end_range,
    r.indoors, Number(r.capture > 0), Number(r.aa), r.retask ?? '', r.rapid ?? '', r.switch_role ?? '', r.return_flag ?? '',
    r.hunt_shift ?? '', ...(follow.get(r) || [])
  ]))
])
for (const field of [r => state[r.state], stage]) {
  console.table(Object.entries(Object.groupBy(survivors, field)).map(([name, a]) => ({name, squads: a.length})))
}
console.log('games', games.length, 'ordinary', rows.length, 'fired', n(rows, fired), 'hit', n(rows, r => r.hits),
  'silent loss', n(rows, lost), 'still on map', survivors.length, 'indoors', sum(rows, 'indoor_shots'), 'indoor hits', sum(rows, 'indoor_hits'))
