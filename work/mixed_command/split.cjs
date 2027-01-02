// Split a single serial collection into the per-seed inputs of review.cjs.
'use strict'
const fs = require('node:fs')
const path = require('node:path')
const assert = require('node:assert/strict')
const { maps, mapSeed, loadBatch, followUp } = require('./observations.cjs')
const [file, out, ids = '-1,270101', fields = [...maps.keys()].join(',')] = process.argv.slice(2)
const required = new Set(fields.split(','))
const seeds = ids.split(',').map(Number)
assert(required.size && [...required].every(k => maps.has(k)))
assert.equal(seeds.length, new Set(seeds).size)
assert(seeds.every(k => k === -1 || (Number.isInteger(k) && k > 0)))
const groups = new Map(seeds.map(n => [n, []]))
const log = fs.readFileSync(file, 'utf8').replace(/^\uFEFF/, '')
assert(!/^(?:SCRIPT )?ERROR:/m.test(log), 'Engine errors in the source log')
for (const l of log.split(/\r?\n/)) {
  if (!/^(DATA|T4500) /.test(l)) continue
  const g = JSON.parse(l.slice(l.indexOf(' ') + 1))
  assert(required.has(g.map), 'Unexpected map ' + g.map)
  const id = groups.has(g.seed) ? g.seed : -1
  assert(groups.has(id) && (id !== -1 || g.seed === mapSeed(g.map)), 'Unexpected seed ' + g.seed)
  if (l.startsWith('DATA')) assert(g.time === 9000 || (g.winner >= 0 && g.time < 9000), 'Incomplete round')
  groups.get(id).push(l)
}
fs.mkdirSync(out, { recursive: true })
const files = []
for (const [seed, lines] of groups) {
  const destination = path.join(out, (seed > 0 ? String(seed) : 'default') + '.log')
  if (path.resolve(file) === path.resolve(destination)) throw Error('Would overwrite source log')
  fs.writeFileSync(destination, lines.join('\n') + '\n', 'utf8')
  files.push(destination)
}
const early = loadBatch(files.map(f => f + '#4500'), required)
const final = loadBatch(files, required)
followUp(early, final)
console.log('Verified', final.length, 'continuous matches in', files.length, 'seed files')
