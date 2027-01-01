// The parent opens an inherited binary pipe for a single connection.
// The port is private. Neither a routing address nor JS source is a field.
import {readFileSync} from 'node:fs'
import {MessageChannel, receiveMessageOnPort} from 'node:worker_threads'
import {openCalculationPool} from './workers.mjs'
import {calculation} from './scalar.mjs'
import {runHandler} from 'wavelet-node/endpoint.mjs'
import {deliver} from './delivery.mjs'

const epoch = BigInt(process.argv[2])
const capacity = BigInt(process.argv[3])
if (capacity < 1n || capacity > 8n) throw Error('invalid local capacity')
const policy = new WebAssembly.Module(readFileSync('link.wasm'))
const allowed = calculation(policy, 'ReplyLink.window',
  'Bool Int Bool Int Int Int Int Int Int Int Int')
const fit = readFileSync('fit.wasm')
// A cancelled calculation permanently retires its worker slot. Each
// grant owns its own capacity, and we join before admitting a successor.
async function compute(input,budget,cancel) {
  const pool = await openCalculationPool(fit,
    'Fastener.fits','Bool Int Int Int Int Int Int')
  try {
    const value = await pool.submit(input,
      {timeoutMs:Number(budget),signal:cancel.signal})
    return value ? 1n : 0n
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

function open(serial, budget, input) {
  const {port1,port2} = new MessageChannel()
  const grant = {address:port1,state:new Int32Array(new SharedArrayBuffer(4))}
  const cancel = new AbortController()
  const job = {serial, grant, receiver:port2, cancel, until:tick()+budget}
  pending.set(serial,job)
  last = serial
  job.timer = setTimeout(() => release(job), Number(budget))
  job.answer = compute(input,budget,cancel).catch(() => undefined)
}

// The sender can cancel between admission and delivery. Treat completion
// as provisional until both endpoint owners allow a commit.
async function packet(data) {
  if (data.length !== 73) throw Error('invalid request size')
  const op = BigInt(data[0])
  const incoming = data.readBigInt64BE(1)
  const serial = data.readBigInt64BE(9)
  const budget = data.readBigInt64BE(17)
  const job = pending.get(serial)
  const valid = () => allowed(op, true, epoch, incoming, last, serial,
    pending.get(serial)?.serial ?? 0n,
    op === 1n ? budget : (job?.until ?? 0n)-tick(),
    BigInt(pending.size), capacity)
  if (!valid()) return reply(0,serial)
  if (op === 1n) {
    if (budget > 60000n) return reply(0,serial)
    const input = Array.from({length:6}, (_,i) => data.readBigInt64BE(25+8*i))
    await Promise.all(joining)
    open(serial,budget,input)
    return reply(1,serial)
  }
  if (op === 3n) {
    release(job)
    await job.answer
    return reply(3,serial)
  }
  const value = await job.answer
  try {
    if (value === undefined || pending.get(serial) !== job || !valid()) return reply(0,serial)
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
      if (buffer.readUInt16BE(0) !== 73) throw Error('invalid frame')
      if (buffer.length < 75) break
      await packet(buffer.subarray(2,75))
      buffer = buffer.subarray(75)
    }
  }
  if (buffer.length) throw Error('truncated frame')
} finally {
  for (const job of pending.values()) release(job)
  await Promise.all(joining)
}
