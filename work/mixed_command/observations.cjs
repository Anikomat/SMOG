// Shared validation for the CSV and the interactive after-action report.
'use strict'
const fs = require('node:fs')
const assert = require('node:assert/strict')
const presets = require('../../godot/assets/battlefields.json')
const maps = new Map(presets.map(m => [m.id, m.title]))
const seeds = new Map()
function mapSeed(id) {
  if (!seeds.has(id)) {
    const { folder } = presets.find(m => m.id === id)
    const source = folder ? folder + '/map.json' : 'scenario.json'
    // Same default as MapCatalog.load_map for a map without an authored seed.
    seeds.set(id, require('../../godot/assets/' + source).seed ?? 74219)
  }
  return seeds.get(id)
}

const state = {
  carrier_move: '装甲车行驶', carrier_stop: '装甲车停留', car_move: '随班车行驶', car_stop: '随班车停留',
  advance: '徒步推进', march: '徒步行军', pickup: '等待接载', arrived: '到达落点', hold: '原地防守',
  staged: '集结', cover: '卧倒或避险', house: '驻楼', to_house: '前往建筑', waiting: '短停',
  stuck: '重试路线', rejoin: '归队', retreat: '撤退', service: '轮换', exit: '撤回裁撤'
}
const stageIndex = r => r.sighted ? 6 : r.aboard_lane ? 5 : r.reachable ? 4 :
  r.compatible ? 3 : r.reported ? 2 : r.near ? 1 : 0
const stages = ['1610 米内没有地面目标样本', '附近有敌但无报告', '无合适武器', '有可用武器但未进入射程',
  '进入射程但班中心射界受阻', '仅在车上有射界', '离车时班中心有射界']
const stage = r => stages[stageIndex(r)]
const n = (rows, f) => rows.filter(f).length
const sum = (rows, key) => rows.reduce((s, r) => s + r[key], 0)
const quiet = r => r.status === 'quiet'
const fired = r => r.status === 'fired'
const lost = r => r.status === 'dead'
function loadBatch(files, required = maps) {
  const games = []
  const keys = new Set()
  for (const file of files) {
    // A single continuous run can supply both observations. Do not
    // substitute the final state of a game still running at the cutoff.
    const checkpoint = /^(.*\.log)#([1-9]\d*)$/.exec(file)
    const end = checkpoint ? Number(checkpoint[2]) : null
    const lines = fs.readFileSync(checkpoint ? checkpoint[1] : file, 'utf8').replace(/^\uFEFF/, '').split(/\r?\n/)
    const batch = []
    for (const line of lines) {
      if (line.startsWith('DATA ')) {
        const game = JSON.parse(line.slice(5))
        if (!end || game.time === end || (game.time < end && game.winner >= 0)) batch.push(game)
      } else if (end && line.startsWith('T' + end + ' ')) {
        const game = JSON.parse(line.slice(line.indexOf(' ') + 1))
        assert.equal(game.time, end, file)
        batch.push(game)
      }
    }
    assert.deepEqual(batch.map(o => o.map).sort(), [...required.keys()].sort(), file)
    for (const game of batch) {
      const key = game.map + '/' + game.seed
      assert(!keys.has(key), 'Duplicate map and seed ' + key)
      keys.add(key)
      assert(Number.isInteger(game.seed) && Number.isInteger(game.time) && game.time > 0, key)
      const a = game.states
      assert.equal(a.length, game.rifle, key)
      assert.equal(new Set(a.map(r => r.id)).size, a.length, key)
      assert.equal(n(a, fired), game.ordinary_fire, key)
      assert.equal(n(a, r => r.hits), game.ordinary_hit, key)
      assert.equal(n(a, lost), game.ordinary_silent, key)
      for (const r of a) {
        assert([r.id, r.g, r.team, r.survive].every(Number.isInteger), key)
        assert([0, 6].includes(r.sku) && ['dead', 'quiet', 'gone', 'fired'].includes(r.status), key)
        assert([r.born, r.first, r.last].every(Number.isInteger), key)
        assert(0 <= r.born && r.born <= r.last && r.last <= game.time, key)
        assert.equal(r.first >= 0, fired(r), key)
        assert(r.first === -1 || (r.first >= r.born && r.first <= game.time), key)
        assert(!r.hits || fired(r), key)
        assert.equal(r.survive === 0 && !fired(r), lost(r), key)
        if (quiet(r)) {
          assert(r.last === game.time && r.survive > 0 && Object.hasOwn(state, r.state), key)
          assert([r.born, r.closest, r.range_gap, r.foot_dist, r.passenger, r.time.pickup ?? 0].every(Number.isFinite), key)
        }
        assert(Number.isInteger(r.indoor_shots) && Number.isInteger(r.indoor_hits), key)
        assert(r.indoor_shots >= r.indoor_hits && r.indoor_hits >= 0, key)
        assert((!r.indoor_hits || r.hits) && (!r.indoor_shots || fired(r)), key)
        if (Object.hasOwn(r, 'retask')) {
          assert([r.retask, r.rapid, r.switch_role, r.return_flag, r.hunt_shift].every(x => Number.isInteger(x) && x >= 0), key)
          assert(r.rapid <= r.retask && r.switch_role + r.return_flag <= r.retask && r.retask <= Math.max(0, r.orders - 1), key)
          assert(r.hunt_shift <= r.change_goal, key)
        }
        assert(typeof r.aa === 'boolean' && Number.isInteger(r.legs) && Number.isInteger(r.change_goal), key)
      }
      games.push(game)
    }
  }
  const length = Math.max(...games.map(g => g.time))
  assert(games.every(g => g.time === length || g.winner >= 0), 'Mixed observation windows')
  return games
}

function followUp(games, later) {
  const outcomes = new Map()
  assert.equal(later.length, games.length)
  for (const g of games) {
    const next = later.find(o => o.map === g.map && o.seed === g.seed)
    assert(next && next.time >= g.time, 'No matching later observation for ' + g.map + '/' + g.seed)
    const byId = new Map(next.states.map(r => [r.id, r]))
    for (const r of g.states) {
      const x = byId.get(r.id)
      assert(x && x.born === r.born && x.g === r.g && x.team === r.team && x.sku === r.sku, 'Different squad history')
      assert.equal(x.first <= g.time ? x.first : -1, r.first, 'Different firing history')
      for (const metric of ['change_goal', 'indoor_shots', 'indoor_hits', 'retask', 'rapid', 'switch_role', 'return_flag', 'hunt_shift']) {
        if (Object.hasOwn(r, metric)) assert(x[metric] >= r[metric], 'Inconsistent histories for ' + metric)
      }
      if (quiet(r)) outcomes.set(r, { next: x, wait: fired(x) ? (x.first - g.time) / 5 : null })
    }
  }
  return outcomes
}

module.exports = { maps, mapSeed, state, stage, stageIndex, n, sum, quiet, fired, lost, loadBatch, followUp }
