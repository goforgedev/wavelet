import { parentPort, workerData } from 'node:worker_threads'
import { dispatch } from './service.mjs'
import * as host from 'wavelet-node/endpoint.mjs'
import assert from 'node:assert/strict'

const { previous, next } = workerData
previous.on('message', grant => {
  parentPort.postMessage('arrived')
  parentPort.once('message', op => {
    const result = host.runHandler(grant, next, () => dispatch(op))
    // Even a raw old alias cannot transfer the reply address again.
    if (op === 1n && result) {
      assert.throws(() => parentPort.postMessage('leak', [grant.address]),
        { name: 'DataCloneError' })
    }
    assert.equal(dispatch(2n), false)
    assert.equal(host.claimEndpoint(), '')
    parentPort.postMessage(result)
  })
})
