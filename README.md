# tern-plugins

Plugins for the [Tern](https://github.com/stencil-hq/tern) terminal that make it nicer to run [Claude Code](https://code.claude.com) in.

| Plugin | What it does |
| --- | --- |
| **drop-attach** | Drop a picture anywhere on the terminal and Claude Code attaches it as `[Image #1]`. Tern no longer opens it in a split or shows the "Open below" zone. That zone still shows when you move panes. |
| **agents-pane** | A floating panel of your running agents. Tap **⌥** twice (or **⌥⌘A**) to open it, `1`–`9` or a click to jump to one. Claude Code cards show status, model, context size, last prompt, recent tool calls, branch and cost; `agy` cards show status, model, context size, last prompt, reply and tool calls. |
| **persian-reader** | Tern's terminal can't draw right-to-left text. When a Claude Code turn has Persian or Arabic script in it, a pane opens beside the chat and shows the whole turn properly. **⌥⌘R** shows or hides it. |

<img src="docs/persian-reader.png" width="480" alt="The reader pane showing a Persian reply with lists, code and a table laid out right to left">

## Install

1. In a shell, add the Tern plugins you want:

   ```sh
   tern plugin install github.com/saman-taghavi/tern-plugins/agents-pane
   tern plugin install github.com/saman-taghavi/tern-plugins/drop-attach
   tern plugin install github.com/saman-taghavi/tern-plugins/persian-reader
   ```

2. In Claude Code, add the other half:

   ```text
   /plugin install tern-bridge --marketplace saman-taghavi/tern-plugins
   ```

3. Run `/reload-plugins` in any Claude Code session that was already open.

`tern-bridge` is a Claude Code mod. persian-reader needs it. drop-attach works without it near a pane's edge, but pictures dropped in the middle only attach with it.

## Good to know

- agents-pane is macOS only for now. It reads Claude Code's session files and transcripts under `~/.claude*` and `~/.gemini/antigravity-cli`, on your machine, and sends nothing anywhere.
- No model calls: the reader shows text Claude has already written, when the turn ends.
- The reader leaves out command output. A turn without Persian leaves the last one on screen.
- The turn is kept in `~/.cache/tern-persian/<pane>.json` until you close the Claude pane.
- With several panes open, a file dropped near an edge goes to the focused one.
- Built and tested on macOS with Tern 1.0.2 and Claude Code 2.1.355.

## Tests

```sh
(cd drop-attach && tern plugin test . --out /tmp/shots)
(cd persian-reader && tern plugin test . --out /tmp/shots)
claude plugin test tern-bridge
```

## License

MIT
