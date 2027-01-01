// Probe the synchronous host boundary even after exceptions.
import assert from 'node:assert/strict'
import {acceptHeader} from 'wavelet-node/host.mjs'

assert.equal(acceptHeader('startup'), 'startup')
export function serve(method, path) {
    queueMicrotask(() => assert.equal(acceptHeader('outside'), 'outside', 'deferred Accept leaked'))
    if (path === '/skip') return 'null'
    const value = acceptHeader('missing')
    if (path === '/throw') throw new Error('intentional')
    if (path === '/invalid') return 'invalid'
    return JSON.stringify(value)
}
