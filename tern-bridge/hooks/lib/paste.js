// Tern types a dropped file as a shell-quoted path, shortened with ~ or relative to the pane's folder
// (~/'Desktop/My shot.png' ). Claude Code only attaches images pasted as full paths.

// Words of a line quoted the way Tern does it (single quotes, backslashes); null when a quote stays open.
export function shellWords(text) {
  const words = []
  let word = null
  let quoted = false
  for (let i = 0; i < text.length; i++) {
    const ch = text[i]
    if (quoted) {
      if (ch === "'") quoted = false
      else word += ch
    } else if (ch === "'") {
      quoted = true
      word = word || ''
    } else if (ch === '\\' && i + 1 < text.length) word = (word || '') + text[++i]
    else if (ch === ' ') {
      if (word !== null) words.push(word)
      word = null
    } else word = (word || '') + ch
  }
  if (quoted) return null
  if (word !== null) words.push(word)
  return words
}

// Full paths of the dropped files; null when there is nothing to expand (already full paths, or not paths).
export function fullPaths(text, home, cwd) {
  const words = shellWords(text)
  if (!words || words.length === 0 || words.every((w) => w.startsWith('/'))) return null
  return words.map((w) => (w.startsWith('/') ? w : w.startsWith('~/') ? home + w.slice(1) : cwd.replace(/\/$/, '') + '/' + w))
}

export const escapePath = (path) => path.replace(/[ \t\\'"()[\]{}&;<>|?*!$`]/g, '\\$&')
