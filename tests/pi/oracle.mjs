// Independent event-order semantics. No ports, shared memory, compiled
// modules, adapter result codes, or replay implementation here.
const lanes = ['a', 'b']

// M = private name move. D = public resolve. C = public cancel.
// Only M < D constrains an order. C is enabled even before M.
function* orders(pending, order = []) {
  if (!pending.length) yield order
  for (const event of pending) {
    if (event[0] === 'D' && pending.includes('M' + event[1])) continue
    yield* orders(pending.filter(e => e !== event), [...order, event])
  }
}

export function* schedules(relay) {
  const events = lanes.flatMap(l => (relay ? ['M', 'D', 'C'] : ['D', 'C'])
    .map(action => action + l))
  for (const answerA of [false, true]) {
    for (const answerB of [false, true]) {
      for (const order of orders(events)) {
        yield { order, answer: { a: answerA, b: answerB } }
      }
    }
  }
}

// A public resolve wins precisely when it precedes cancellation on its
// own name. This declarative criterion also predicts hidden move success.
export function predict({ order, answer }, values) {
  return order.map((event, index) => {
    const [op, l] = event
    const rival = (op === 'C' ? 'D' : 'C') + l
    const won = index < order.indexOf(rival)
    const outputs = op === 'D' && won && answer[l] ? [values[l]] : []
    return { event, won, outputs }
  })
}

// Hide restriction, route, freshness identifiers, internal transfer and
// receipts. A reply is observed as its offset from the request payload.
// Include all finite prefixes, with cancellation acknowledgments and
// empty resolves visible, so silence cannot stand for a lost message.
export function observe(language, trace, values, answer) {
  const visible = []
  language.add('[]')
  for (const { event, won, outputs } of trace) {
    const [op, l] = event
    if (op === 'M') continue
    const action = op === 'C' ? 'cancel' : answer[l] ? 'reply' : 'drop'
    visible.push([l, action, won, ...outputs.map(value => String(value - values[l]))])
    language.add(JSON.stringify(visible))
  }
}
