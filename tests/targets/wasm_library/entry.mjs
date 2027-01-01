// Trusted host. Neither a filename nor a grant handle reaches the guest.
import {parentPort} from 'node:worker_threads'
import {readFile} from 'node:fs/promises'
import {read} from './source.mjs'
import {calculation} from './scalar.mjs'

const bytes = await readFile(new URL('./scale.wasm', import.meta.url))
const run = calculation(await WebAssembly.compile(bytes), 'Symbols.scale', 'Int Int')
const text = read('amount', '')
if (!/^(0|-?[1-9][0-9]{0,18})$/.test(text)) throw Error('missing or invalid amount')
parentPort.postMessage({result: run(BigInt(text))})
