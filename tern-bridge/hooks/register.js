import { fullPaths, escapePath } from './lib/paste.js'
import { turnParts, hasPersian } from './lib/turn.js'

let env = null // the same for the whole session
let before = '' // the last message when the turn began

const read = async ($) =>
  (env ||= {
    home: (await $.env.get('HOME')) || '',
    pane: (await $.env.get('TERN_PANE')) || '',
    tern: (await $.env.get('TERN_EXE')) || '',
  })

async function sendToReader($, answer) {
  const { home, pane, tern } = await read($)
  if (!pane || !tern) return
  const rows = await $.session.messages({ last: 400 })
  const parts = turnParts(Array.isArray(rows) ? rows : [], before, answer)
  if (!parts.some((p) => hasPersian(p.text))) return
  const file = home + '/.cache/tern-persian/' + pane + '.json'
  await $.fs.write(file, JSON.stringify({ parts }))
  await $.process.run([tern, 'open', file], { timeoutMs: 10000 })
}

export function register(on) {
  // Tern types a dropped image as a short quoted path. Paste its full path back through Tern, which Claude Code attaches.
  on('prompt.edit', { inputText: /\.(png|jpe?g|gif|webp)'? $/i }, async ($, e, next) => {
    const { home, pane, tern } = await read($)
    const paths = pane && tern ? fullPaths(e.inputText, home, await $.session.cwd()) : null
    if (!paths) return next(e)
    for (const p of paths) if (!(await $.fs.exists(p))) return next(e)
    $.process
      .run([tern, 'send', pane, 'paste', paths.map(escapePath).join(' ') + ' '], { timeoutMs: 5000 })
      .then((r) => r.exitCode === 0 || $.prompt.fill({ text: e.inputText, mode: 'insert' }))
      .catch(() => $.prompt.fill({ text: e.inputText, mode: 'insert' }))
    return { text: e.text, cursor: e.cursor }
  }).catch(($, e, next) => next(e))

  // A turn with Persian in it goes to the Tern plugin persian-reader.
  on('turn.start', async ($, e, next) => {
    if (!e.agentId) {
      const rows = await $.session.messages({ last: 1 })
      before = (Array.isArray(rows) && rows.length && rows[0].uuid) || ''
    }
    return next(e)
  }).catch(($, e, next) => next(e))

  on('turn.complete', async ($, e, next) => {
    if (!e.agentId) sendToReader($, e.answer).catch(() => {})
    return next(e)
  })
}
