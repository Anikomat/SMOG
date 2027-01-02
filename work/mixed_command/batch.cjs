// Run a legacy controlled experiment from the project root.
'use strict'
const { collect } = require('./collection.cjs')
const [tag = 'study', start = '6201', seeds = '8', maps = '01234', packs = '23',
  modes = '0123456789', limit = '180', trace = ''] = process.argv.slice(2)
const jobs = []
const study = trace === 'adaptive' ? 'control' : ['contact', 'control', 'assault'].includes(trace) ? trace : 'study'
if (!/^[a-z0-9_-]+$/.test(tag) || ![start, seeds, maps, packs, modes, limit].every(x => /^\d+$/.test(x)) ||
    +seeds < 1 || +limit < 1 || !['', 'trace', 'input', 'contact', 'control', 'adaptive', 'assault'].includes(trace)) {
  throw Error('Check arguments')
}
for (const p of packs) for (const m of maps) for (const s of '01') {
  const args = [p, start, seeds, limit, m, s, modes]
  if (['trace', 'input', 'adaptive'].includes(trace)) args.push('--' + trace)
  jobs.push({ file: [p, m, s].join('-') + '.jsonl', args, count: modes.length * Number(seeds) })
}
collect(tag, study, jobs).catch(error => { console.error(error); process.exitCode = 1 })
