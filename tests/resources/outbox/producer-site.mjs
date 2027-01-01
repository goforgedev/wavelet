import {reserveRequest, recover, settle, confirmedThrough,
  Dispatch_stream, Dispatch_id, Dispatch_amount} from './producer.mjs'
import {close} from 'outbox-fixture/producer-store.mjs'

const generation = BigInt(process.argv[4])
process.on('message', ([op, ...args]) => {
  if (op === 'stop') {
    close()
    process.disconnect()
  } else if (op === 'prefix') {
    process.send({slot: [args[0], confirmedThrough(generation, args[0])]})
  } else if (op === 'scan') {
    const r = recover(generation)
    process.send({slot: [Dispatch_stream(r), Dispatch_id(r), Dispatch_amount(r)]})
  } else if (op === 'settle') {
    process.send({slot: settle(generation, ...args)})
  } else if (op === 'reserve') {
    process.send({slot: reserveRequest(generation, ...args)})
  } else {
    throw Error('unexpected producer message')
  }
})
