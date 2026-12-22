--!strict
-- The reader block. Its argument is the JSON file Claude's mod writes after each turn:
-- { parts = { { you = boolean, text = string } } }

local Text = require("./text")
local ui = tern.ui

type State = { path: string, parts: { { you: boolean, text: string } } }
local open: { [number]: { state: State, cx: any } } = {}

local function load(path: string)
	local ok, data = pcall(function()
		return tern.json.decode(tern.fs.read(path))
	end)
	return if ok and data and data.parts then data.parts else {}
end

tern.block.define("reader", {
	font = "sans",
	init = function(cx, args)
		local state: State = { path = args[1] or "", parts = load(args[1] or "") }
		open[cx.pane] = { state = state, cx = cx }
		return state
	end,
	view = function(state)
		local nodes = {}
		for _, part in state.parts do
			local runs = {}
			for _, run in Text.runs(part.text) do
				local node = ui.md(run.text, { icons = true })
				local p: { [string]: any } = node.p or {}
				p.role = if run.rtl then "fa.rtl" else "fa.ltr"
				node.p = p
				table.insert(runs, node)
			end
			table.insert(nodes, ui.node("col", { role = if part.you then "fa.you" else "fa.claude" }, runs))
		end
		return { main = ui.node("col", { role = "fa.page" }, nodes) }
	end,
	unmount = function(_state, cx)
		open[cx.pane] = nil
	end,
})

-- The window half says a file changed.
tern.on("message", function(ev)
	for _, block in open do
		if block.state.path == ev.data.path then
			block.state.parts = load(ev.data.path)
			block.cx:render()
		end
	end
	return true
end)
