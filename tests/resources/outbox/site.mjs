import {admit, receive, acknowledge, releasePrefix, collectPrefix} from './session.mjs'
import {close, pending, floorOf} from 'outbox-fixture/store.mjs'

const sender = process.argv[2] === 'sender'
const generation = BigInt(process.argv[4])
process.on('message', ([op, s, i, ...args]) => {
  if (op === 'stop') {
    close()
    process.disconnect()
  } else if (sender && op === 'admit') {
    process.send(admit(generation, s, i, ...args))
  } else if (sender && op === 'read') {
    process.send([s, i, pending(s, i)])
  } else if (sender && op === 'ack') {
    process.send(acknowledge(generation, s, i, ...args))
  } else if (sender && op === 'release') {
    process.send(releasePrefix(generation, s, i, ...args))
  } else if (sender && op === 'cutoff') {
    process.send([s, floorOf(s)])
  } else if (!sender && op === 'collect') {
    process.send(collectPrefix(s, i))
  } else if (!sender && op === 'deliver') {
    const status = receive(s, i, ...args)
    // Only committed results and exact replays can leave as receipts.
    const receipt = ['applied', 'replay'].includes(status) ? [s, i, ...args] : []
    process.send({status, receipt})
  } else {
    throw Error('wrong operation for site')
  }
})
