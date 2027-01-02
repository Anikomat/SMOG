// One process per collection, even for a multi-map sweep. On Windows use
// the engine directly, so cancellation cannot orphan the console's child.
'use strict'
const assert = require('node:assert/strict')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const { spawn } = require('node:child_process')
const { once } = require('node:events')
const { createInterface } = require('node:readline')

async function parse(log, jobs) {
  const source = createInterface({ input: fs.createReadStream(log, 'utf8'), crlfDelay: Infinity })
  const records = []
  for await (const line of source) {
    if (/^(?:SCRIPT ERROR:|ERROR:|WARNING:|FAIL )/i.test(line)) throw Error(line.slice(0, 400))
    if (line.startsWith('JOB ')) {
      assert.equal(line, 'JOB ' + records.length, 'Out-of-order job')
      records.push([])
    } else if (line.startsWith('DATA ')) {
      assert(records.length > 0, 'Missing job header')
      const json = line.slice(5)
      JSON.parse(json)
      records.at(-1).push(json)
    }
  }
  assert.equal(records.length, jobs.length, 'Incomplete collection')
  jobs.forEach(({ count }, i) => assert.equal(records[i].length, count, 'Incomplete job ' + i))
  return records
}

async function collect(tag, name, jobs) {
  const lock = path.join(__dirname, '.simulation.lock')
  let handle
  try {
    handle = fs.openSync(lock, 'wx')
  } catch (err) {
    if (!['EEXIST', 'EACCES', 'EBUSY', 'EPERM'].includes(err.code)) throw err
    throw Error('Another infantry collection is active or the folder cannot be locked')
  }
  const unlock = () => {
    if (handle === undefined) return
    fs.closeSync(handle)
    handle = undefined
    fs.unlinkSync(lock)
  }
  process.once('exit', unlock)
  try {
    fs.writeFileSync(handle, String(process.pid))
    return await runBatch(tag, name, jobs)
  } finally {
    process.removeListener('exit', unlock)
    unlock()
  }
}

async function runBatch(tag, name, jobs) {
  const dir = path.join(__dirname, tag)
  const log = path.join(dir, 'collection.log')
  const heartbeat = path.join(dir, '.owner-' + process.pid + '-' + Date.now())
  fs.mkdirSync(dir, {recursive: true})
  assert(new Set(jobs.map(j => j.file)).size === jobs.length, 'Duplicate experiment')
  const binary = process.env.GODOT || path.resolve('work/engine/Godot_v4.5.1-stable_win64.exe')
  const engine = process.platform === 'win32' ? binary.replace(/_console\.exe$/i, '.exe') : binary
  const args = ['--headless', '--single-threaded-scene', '--path', 'godot', '--log-file', log,
    '--script', path.join(__dirname, name + '.gd'), '--', '--batch', ...jobs.map(j => j.args.join(',')), '--sim-serial', '--heartbeat=' + heartbeat]
  if (jobs.some(j => j.args.includes('--adaptive'))) args.push('--adaptive')
  fs.writeFileSync(heartbeat, String(process.pid), {flag: 'wx'})
  let child
  try {
    child = spawn(engine, args, {windowsHide: true, stdio: ['ignore', 'ignore', 'inherit']})
  } catch (err) {
    fs.unlinkSync(heartbeat)
    throw err
  }
  const stop = () => { if (child.pid && child.exitCode === null && !child.killed) child.kill() }
  const pulse = setInterval(() => {
    const now = new Date()
    try { fs.utimesSync(heartbeat, now, now) } catch { stop() }
  }, 5000)
  const signals = ['SIGINT', 'SIGTERM', 'SIGHUP', 'exit']
  for (const signal of signals) process.once(signal, stop)
  try {
    if (child.pid) {
      try { os.setPriority(child.pid, os.constants.priority.PRIORITY_LOW) }
      catch (err) { if (err.code !== 'ESRCH') throw err }
    }
    const [code] = await once(child, 'close')
    if (code !== 0 || child.killed) throw Error('Collection stopped, see ' + log)
  } finally {
    stop()
    for (const signal of signals) process.removeListener(signal, stop)
    clearInterval(pulse)
    fs.rmSync(heartbeat, {force: true})
  }
  const records = await parse(log, jobs)
  for (const [index, {file}] of jobs.entries()) {
    fs.writeFileSync(path.join(dir, file), records[index].join('\n') + '\n')
    console.log(index + 1, '/', jobs.length, file, records[index].length)
  }
}
module.exports = { collect, parse }
