import * as C from '/course.mjs'

export const goals = Array.from({length:Number(C.count())}, (_, i) => {
  const card = C.lesson(BigInt(i))
  return {
    slug:C.Card_slug(card), title:C.Card_title(card),
    hint:C.Card_hint(card), mission:C.Card_mission(card),
    old:C.Card_old(card), replacement:C.Card_replacement(card),
    insight:C.Card_insight(card)
  }
})
export function first() {
  const slug = new URLSearchParams(location.search).get('lesson')
  return Math.max(0, goals.findIndex(g => g.slug === slug))
}
export function done(g) {
  try {return localStorage.getItem('explore.done.' + g.slug) === 'yes'}
  catch {return false}
}

export function challenge({state, run, problems, Turtle}) {
  const box = document.getElementById('challenge')
  box.innerHTML = [
    '<div class="brief"><strong></strong><p></p>',
    '<p role="status"></p></div>',
    '<div class="actions"><button id="hint">Hint</button>',
    '<button class="check">Check my code</button>',
    '<a id="next" hidden>Next lesson →</a></div>'
  ].join('')
  const [task, response] = box.querySelectorAll('p')
  const next = box.querySelector('#next')
  function update() {
    const i = state().lesson
    box.classList.remove('passed')
    box.querySelector('strong').textContent = 'Your challenge'
    task.textContent = goals[i].mission
    response.textContent = ''
    next.hidden = !done(goals[i])
    next.href = goals[i+1] ? '/logo?lesson=' + goals[i+1].slug : '/#logo'
    next.textContent = goals[i+1] ? 'Next lesson →' : 'Review lessons →'
  }
  box.addEventListener('refresh', update)
  update()
  box.querySelector('#hint').onclick = () => {
    response.textContent = goals[state().lesson].hint
  }
  function fields(e) {
    return [e.op, BigInt(e.id), BigInt(Math.round(e.v * 1000000))]
  }
  function describe(e) {
    return e.op + (e.op === 'color' ? '' : ' ' + Number(e.v.toFixed(3)))
  }
  box.querySelector('.check').onclick = () => {
    const {lesson, code, target} = state()
    const goal = goals[lesson]
    const answer = goal.start.replace(goal.old, goal.replacement)
    if (answer === goal.start) throw Error('No goal for ' + goal.slug)
    let trial = C.startTrial(goal.slug)
    while (C.Trial_status(trial) === 'checking') {
      const seed = Number(C.Trial_seed(trial))
      const wanted = Turtle.trace(answer, target, seed)
      let actual
      try {
        actual = Turtle.trace(code, target, seed)
      } catch (error) {
        problems(error)
        response.textContent = error.message
        return
      }
      const values = e => e ? fields(e) : ['',0n,0n]
      while (C.Trial_status(trial) === 'checking' &&
             C.Trial_seed(trial) === BigInt(seed)) {
        const i = Number(C.Trial_step(trial))
        const a = actual[i], b = wanted[i]
        trial = C.observe(trial, !!a, !!b, ...values(a), ...values(b))
        const status = C.Trial_status(trial)
        if (status === 'short') {
          response.textContent = 'You stopped after ' + i +
            ' actions. Try ' + describe(b) + ' next.'
          return
        }
        if (status === 'long') {
          response.textContent = 'You finished in ' + i + ' actions. Can you stop there?'
          return
        }
        if (status === 'different') {
          response.textContent = 'Look at line ' + a.line + '. At action ' +
            (i+1) + ' the goal uses ' + describe(b) + ' with turtle ' + b.id + '. Try Step.'
          return
        }
      }
    }
    if (C.Trial_status(trial) !== 'passed') throw Error('Unknown challenge result')
    run(true)
    box.classList.add('passed')
    box.querySelector('strong').textContent = 'You did it!'
    response.textContent = goal.insight
    next.hidden = false
    try {localStorage.setItem('explore.done.' + goal.slug,'yes')}
    catch {response.textContent += ' Progress is only available on this page.'}
  }
}
