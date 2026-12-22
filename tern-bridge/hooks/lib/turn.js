// What a turn said, for the Persian reader in Tern: the user's messages and all of Claude's text, tool calls left out.
const NOISE = /<(system-reminder|task-notification|local-command-[a-z]+|command-[a-z]+)>[\s\S]*?<\/\1>/g

const clean = (text) => String(text || '').replace(NOISE, '').trim()
const isPrompt = (m) => m.role === 'user' && !(m.toolResults && m.toolResults.length)

// `rows` are the newest messages, `before` the uuid of the last one when the turn began (it may be the prompt itself).
export function turnParts(rows, before, answer) {
  let i = rows.findIndex((m) => before && m.uuid === before)
  if (i < 0) i = rows.findLastIndex((m) => isPrompt(m) && clean(m.text))
  else if (!isPrompt(rows[i])) i += 1
  const parts = rows
    .slice(Math.max(0, i))
    .filter((m) => m.role === 'assistant' || isPrompt(m))
    .map((m) => ({ you: m.role === 'user', text: clean(m.text) }))
    .filter((p) => p.text)
  const last = clean(answer)
  if (last && !parts.some((p) => !p.you && p.text === last)) parts.push({ you: false, text: last })
  return parts
}

export const hasPersian = (text) => /[؀-ۿݐ-ݿﭐ-﷿ﹰ-﻿]/.test(String(text || ''))
