// node work/mixed_command/finance.cjs <tag> [map,seed,cash,income,minutes ...]
'use strict'
const { collect } = require('./collection.cjs')
const [tag = 'audits', ...specs] = process.argv.slice(2)
if (!/^[a-z0-9_-]+$/.test(tag)) throw Error('Check tag')
const defaults = ['plains,711,2160,1,15', 'freight,712,2160,0.1,15', 'west,713,2160,0,15', 'moscow,714,2160,0.25,15']
const jobs = (specs.length ? specs : defaults).flatMap(s => {
  if (!/^[a-z_]+,\d+,\d+,\d+(?:\.\d+)?,\d+$/.test(s)) throw Error(s)
  const [map, seed, ...values] = s.split(',')
  return ['auto', 'hold'].map(mode => {
    const args = [map, seed, mode, ...values]
    return { file: args.join('-') + '.jsonl', args, count: 1 }
  })
})
collect(tag, 'finance', jobs).catch(error => { console.error(error); process.exitCode = 1 })
