// ES boundary for the existing textarea. Keep the edit state in Wavelet.
import * as E from './editor.mjs'

function position(text, i) {
  if (i > 0 && text.codePointAt(i - 1) > 65535) i--
  return BigInt(Array.from(text.slice(0, i)).length)
}

function paint(field, next) {
  const text = E.source(next)
  const chars = Array.from(text)
  const offset = i => chars.slice(0, Number(i)).join('').length
  const a = offset(E.anchor(next))
  const b = offset(E.caret(next))
  const { scrollTop, scrollLeft } = field
  if (field.value !== text) field.value = text
  field.setSelectionRange(Math.min(a,b), Math.max(a,b),
    a > b ? 'backward' : 'forward')
  field.scrollTop = scrollTop
  field.scrollLeft = scrollLeft
}

export function connectEditor(field, editorInput, run) {
  let session = E.openDraft(field.value)
  const events = new AbortController()
  function handle(event) {
    if (field.readOnly || field.disabled) return
    const text = field.value
    const a = position(text, field.selectionStart)
    const b = position(text, field.selectionEnd)
    const back = field.selectionDirection === 'backward'
    const next = E.update(session, text, back ? b : a, back ? a : b,
      event.type, event.key ?? event.inputType ?? '',
      !!(event.ctrlKey || event.metaKey), !!event.shiftKey,
      !!(event.isComposing || event.altKey || !event.cancelable))
    const action = E.Session_action(next)
    if (action) event.preventDefault()
    if (action === 'edit') {
      if (field.maxLength >= 0 && E.source(next).length > field.maxLength) {
        return
      }
      paint(field, next)
    }
    const changed = E.source(session) !== E.source(next)
    session = next
    if (changed) editorInput()
    if (action === 'run') run()
  }
  for (const type of ['beforeinput','input','select','pointerup',
    'keyup','keydown','compositionstart','compositionend']) {
    field.addEventListener(type, handle, { signal: events.signal })
  }
  return {
    reset() { session = E.openDraft(field.value) },
    dispose() { events.abort() }
  }
}
