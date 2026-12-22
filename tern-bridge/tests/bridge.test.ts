import { expect, test } from 'claude-code/testing'
import { fullPaths, escapePath } from '../hooks/lib/paste.js'
import { turnParts, hasPersian } from '../hooks/lib/turn.js'

test('a dropped path is unquoted and made absolute', () => {
  expect(fullPaths("~/'Desktop/My shot.png' ", '/h', '/w')).toEqual(['/h/Desktop/My shot.png'])
  expect(fullPaths("~/a.png 'sub dir/b.png' /x/c.png ", '/h', '/w/')).toEqual(['/h/a.png', '/w/sub dir/b.png', '/x/c.png'])
  expect(fullPaths('/x/c.png ', '/h', '/w')).toBe(null)
  expect(fullPaths("don't open.png ", '/h', '/w')).toBe(null)
  expect(escapePath("/h/My (1) it's.png")).toBe("/h/My\\ \\(1\\)\\ it\\'s.png")
})

test('a turn is its prompt and all of Claude text, without tool results or system notes', () => {
  const rows: any[] = [
    { uuid: '1', role: 'assistant', text: 'old answer', toolUses: [] },
    { uuid: '2', role: 'user', text: 'سلام <system-reminder>x</system-reminder>', toolUses: [] },
    { uuid: '3', role: 'assistant', text: 'اول', toolUses: [{}] },
    { uuid: '4', role: 'user', text: 'result', toolUses: [], toolResults: [{}] },
    { uuid: '5', role: 'assistant', text: 'دوم', toolUses: [] },
  ]
  const all = [{ you: true, text: 'سلام' }, { you: false, text: 'اول' }, { you: false, text: 'دوم' }]
  expect(turnParts(rows, '1', 'دوم')).toEqual(all)
  expect(turnParts(rows, '2', 'دوم')).toEqual(all)
  expect(turnParts(rows.slice(0, 4), '1', 'دوم')).toEqual(all)
  expect(hasPersian('سلام')).toBe(true)
  expect(hasPersian('hello')).toBe(false)
})

const run = async ($: any, on: any, text: string) => {
  const calls: any = { files: [], argvs: [] }
  const env: any = { HOME: '/h', TERN_PANE: '7', TERN_EXE: '/tern' }
  on('turn.complete', () => ({ text: '' }))
  on('env.get', ($: any, e: any) => ({ value: env[e.name] }))
  on('session.messages', () => ({ value: [{ uuid: 'a', role: 'user', text: 'hi', toolUses: [] }, { uuid: 'b', role: 'assistant', text, toolUses: [] }] }))
  on('fs.write', ($: any, e: any) => {
    calls.files.push(e.path)
    return { value: undefined }
  })
  on('process.run', ($: any, e: any) => {
    calls.argvs.push([...e.argv])
    return { value: { exitCode: 0, stdout: '', stderr: '', isStdoutTruncated: false, isStderrTruncated: false } }
  })
  await $.turn.complete({ answer: text, durationMs: 1, isAborted: false, turnId: 't', reason: 'answer' })
  await new Promise((r) => setTimeout(r, 30))
  return calls
}

test('a Persian reply is written for the pane and Tern is told', async ($, on) => {
  const file = '/h/.cache/tern-persian/7.json'
  expect(await run($, on, 'سلام')).toEqual({ files: [file], argvs: [['/tern', 'open', file]] })
})

test('nothing is sent without Persian', async ($, on) => {
  expect(await run($, on, 'hello')).toEqual({ files: [], argvs: [] })
})
