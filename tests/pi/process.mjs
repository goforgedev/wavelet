import { parentPort, workerData } from 'node:worker_threads'
import * as agent from './agent.mjs'
import { admit, offers, run } from 'wavelet-node/inbox.mjs'

const { previous, next } = workerData
function receive(grant) {
  admit(grant)
  parentPort.postMessage({ arrived: grant.id })
}
previous?.on('message', receive)
parentPort.on('message', ({ grant, items }) => {
  if (grant) receive(grant)
  else parentPort.postMessage({ results: run(agent, next, items ?? offers()) })
})
