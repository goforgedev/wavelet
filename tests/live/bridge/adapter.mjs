// The parent opens an inherited binary pipe for a single connection.
// The port is private. Neither a routing address nor JS source is a field.
import {readFileSync} from 'node:fs'
import {MessageChannel, receiveMessageOnPort} from 'node:worker_threads'
import {openCalculationPool} from './workers.mjs'
import {calculation, calculationSet} from './scalar.mjs'
import {runHandler} from 'wavelet-node/endpoint.mjs'
import {deliver} from './delivery.mjs'

const epoch = BigInt(process.argv[2])
const capacity = BigInt(process.argv[3])
if (capacity < 1n || capacity > 8n) throw Error('invalid local capacity')
const policy = new WebAssembly.Module(readFileSync('link.wasm'))
const allowed = calculation(policy, 'ReplyLink.window',
  'Bool Int Bool Int Int Int Int Int Int Int Int')
const poll = calculation(new WebAssembly.Module(readFileSync('poll.wasm')),
  'ReplyLink.poll','Int Bool Bool Bool')
const word = calculation(new WebAssembly.Module(readFileSync('word.wasm')),
  'ReplyLink.word','Bool Int Int')
// Trusted deployment inputs. Packets never supply the manifest, path,
// signature or module. A miss must fail before admission consumes a serial.
const resolve = await calculationSet(process.argv.slice(4).map(dir => {
  const {files,entry,signature} = JSON.parse(readFileSync(dir + '/manifest.json'))
  const file = 'public/' + dir + '.wasm'
  const expected = files.find(f => f.file === file).sha256
  return {expected, name:entry, signature, bytes:readFileSync(dir + '/' + file)}
}))

function decode(data, signature) {
  const types = signature.split(' ').slice(1)
  if (types.length > 255 || data.length !== 57 + types.length * 8) return
  const args = []
  for (const [i,type] of types.entries()) {
    const v = data.readBigInt64BE(57 + i * 8)
    const tag = {Int:0n, Bool:1n, Char:2n}[type]
    if (!word(tag,v)) return
    args.push(type === 'Int' ? v : type === 'Bool' ? v === 1n :
      String.fromCodePoint(Number(v)))
  }
  return args
}
// A cancelled calculation permanently retires its worker slot. Each
// grant owns its own capacity, and we join before admitting a successor.
async function compute({bytes,name,signature},input,budget,cancel) {
  const pool = await openCalculationPool(bytes,name,signature)
  try {
    const value = await pool.submit(input,
      {timeoutMs:Number(budget),signal:cancel.signal})
    if (typeof value === 'string') return BigInt(value.codePointAt(0))
    return BigInt(value)
  } finally {
    await pool.close()
  }
}
const joining = new Set()
const tick = () => process.hrtime.bigint() / 1000000n
let last = 0n
const pending = new Map()

function reply(kind, serial, value=0n) {
  const out = Buffer.alloc(27)
  out.writeUInt16BE(25)
  out[2] = kind
  out.writeBigInt64BE(epoch,3)
  out.writeBigInt64BE(serial,11)
  out.writeBigInt64BE(value,19)
  process.stdout.write(out)
}

function release(job) {
  if (pending.get(job.serial) !== job) return
  pending.delete(job.serial)
  joining.add(job.answer)
  job.answer.then(() => joining.delete(job.answer))
  clearTimeout(job.timer)
  Atomics.compareExchange(job.grant.state,0,0,2)
  job.cancel.abort()
  job.receiver.close()
  job.grant.address.close()
}

function open(serial, budget, target, input) {
  const {port1,port2} = new MessageChannel()
  const grant = {address:port1,state:new Int32Array(new SharedArrayBuffer(4))}
  const cancel = new AbortController()
  const job = {serial, grant, receiver:port2, cancel, until:tick()+budget}
  pending.set(serial,job)
  last = serial
  job.timer = setTimeout(() => release(job), Number(budget))
  job.finished = false
  job.answer = compute(target,input,budget,cancel).catch(() => undefined)
  job.answer.then(value => {
    job.value = value
    job.finished = true
  })
}

// The sender can cancel between admission and delivery. Treat completion
// as provisional until both endpoint owners allow a commit.
async function packet(data) {
  const op = BigInt(data[0])
  const incoming = data.readBigInt64BE(1)
  const serial = data.readBigInt64BE(9)
  const budget = data.readBigInt64BE(17)
  const job = pending.get(serial)
  const valid = () => allowed(op, true, epoch, incoming, last, serial,
    pending.get(serial)?.serial ?? 0n,
    op === 1n ? budget : (job?.until ?? 0n)-tick(),
    BigInt(pending.size), capacity)
  if (!valid() || (op !== 1n && data.length !== 25)) return reply(0,serial)
  if (op === 1n) {
    if (budget > 60000n) return reply(0,serial)
    const target = resolve(data.subarray(25,57).toString('hex'))
    const input = target && decode(data,target.signature)
    if (!input) return reply(0,serial)
    await Promise.all(joining)
    open(serial,budget,target,input)
    return reply(1,serial)
  }
  if (op === 3n) {
    release(job)
    await job.answer
    return reply(3,serial)
  }
  const value = job.value
  const decision = poll(valid(),job.finished,value !== undefined)
  if (decision === 4n) return reply(4,serial)
  try {
    if (decision !== 2n) return reply(0,serial)
    const sent = runHandler(job.grant, null, () => deliver(value))
    const result = receiveMessageOnPort(job.receiver)
    if (!sent || result?.message !== value || !valid()) return reply(0,serial)
    reply(2,serial,result.message)
  } finally {
    release(job)
  }
}

let buffer = Buffer.alloc(0)
try {
  for await (const part of process.stdin) {
    buffer = Buffer.concat([buffer, part])
    while (buffer.length >= 2) {
      const size = buffer.readUInt16BE(0)
      if (size < 25 || size > 57 + 255 * 8) throw Error('invalid frame')
      if (buffer.length < size+2) break
      await packet(buffer.subarray(2,size+2))
      buffer = buffer.subarray(size+2)
    }
  }
  if (buffer.length) throw Error('truncated frame')
} finally {
  for (const job of pending.values()) release(job)
  await Promise.all(joining)
}
