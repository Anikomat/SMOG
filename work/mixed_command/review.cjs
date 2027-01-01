// One row per ordinary squad, including late purchases, passengers and survivors.
// Usage: node review.cjs DIR OFFICIAL.log [SECOND.log ...] [--follow LONG.log ...]
'use strict'
const fs = require('node:fs')
const path = require('node:path')
const assert = require('node:assert/strict')
const { maps, state, stage, n, sum, quiet, fired, lost, loadBatch, followUp } = require('./observations.cjs')
const [output, ...files] = process.argv.slice(2)
const followAt = files.indexOf('--follow')
const laterFiles = followAt < 0 ? [] : files.splice(followAt).slice(1)
assert(output && files.length, 'Usage: node review.cjs DIR OFFICIAL.log [SECOND.log ...] [--follow LONG.log ...]')
if (followAt >= 0) assert.equal(laterFiles.length, files.length, 'One follow-up file per seed')
const games = loadBatch(files)
const later = laterFiles.length ? loadBatch(laterFiles) : []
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
csv('在场未开火逐班复盘', [
  ['地图', '种子', '阵营', '集群ID', '班ID', '类型', '余员数', '观察结束状态', '最接近交火的阶段', '首次出现秒', '在场秒',
    '最近敌距米', '最小射程差米', '总路程米', '徒步路程米', '乘车秒', '等车秒', '乘车次数', '终点变化超150米次数',
    '未完令最长原地秒', '距命令末点米', '进楼班次', '到过据点范围', '发射过肩扛防空弹',
    ...(later.length ? ['后续结果', '距首次开火秒', '全灭时最后伤害类型', '全灭时最后来源代码'] : [])],
  ...games.flatMap(g => g.states.filter(quiet).map(r => [
    maps.get(g.map), g.seed, r.team, r.g, r.id, r.sku === 0 ? '步枪' : '机枪', r.survive,
    state[r.state], stage(r), r.born / 5, (r.last + 1 - r.born) / 5,
    r.closest === 100000 ? '' : r.closest, r.compatible ? r.range_gap : '', r.dist, r.foot_dist,
    r.passenger / 5, (r.time.pickup || 0) / 5, r.legs, r.change_goal, r.max_stop / 5, r.end_range < 0 ? '' : r.end_range,
    r.indoors, Number(r.capture > 0), Number(r.aa), ...(follow.get(r) || [])
  ]))
])
for (const field of [r => state[r.state], stage]) {
  console.table(Object.entries(Object.groupBy(survivors, field)).map(([name, a]) => ({name, squads: a.length})))
}
console.log('games', games.length, 'ordinary', rows.length, 'fired', n(rows, fired), 'hit', n(rows, r => r.hits),
  'silent loss', n(rows, lost), 'still on map', survivors.length, 'indoors', sum(rows, 'indoor_shots'), 'indoor hits', sum(rows, 'indoor_hits'))
