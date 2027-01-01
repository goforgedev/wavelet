import {reserveRequest} from './producer.mjs'
import {close} from 'outbox-fixture/producer-store.mjs'

const generation = BigInt(process.argv[4])
process.on('message', ([op, ...args]) => {
  if (op === 'stop') {
    close()
    process.disconnect()
  } else if (op === 'reserve') {
    process.send({slot: reserveRequest(generation, ...args)})
  } else {
    throw Error('unexpected producer message')
  }
})
