--!strict
-- Draws the panel from { agents, at, loaded }: one section per status, the ones waiting for you first.

local SECTIONS = {
	{ id = "waiting", label = "Needs you" },
	{ id = "busy", label = "Working" },
	{ id = "idle", label = "Idle" },
}

local function add(ui, key: string, parent: string, class: string, text: string?)
	ui.el(key, parent, "div")
	ui.classes(key, class)
	if text then
		ui.text(key, text)
	end
end

local function icon(ui, key: string, parent: string, class: string, name: string)
	add(ui, key, parent, class)
	add(ui, key .. "i", key, "ico")
	ui.icon(key .. "i", name)
end

local function line(ui, key: string, parent: string, class: string, name: string, text: string)
	icon(ui, key, parent, class, name)
	add(ui, key .. "t", key, "txt", text)
end

local function card(ui, grid: string, i: number, agent: any, on: boolean)
	local k = `card{i}`
	local info = agent.info
	add(ui, k, grid, `card {agent.status}{if on then " on" else ""}`)
	ui.bind(k, "click")

	add(ui, k .. "top", k, "top")
	icon(ui, k .. "tile", k .. "top", "tile", if agent.app == "agy" then "sparkle" else "app-claude")
	add(ui, k .. "id", k .. "top", "id")
	add(ui, k .. "name", k .. "id", "name", agent.name)
	local sub = {}
	for _, part in { info.model or agent.app, info.effort, agent.folder, if info.branch ~= "HEAD" then info.branch else nil } do
		if part and part ~= "" then
			table.insert(sub, part)
		end
	end
	add(ui, k .. "sub", k .. "id", "sub", table.concat(sub, " · "))
	add(ui, k .. "side", k .. "top", "side")
	add(ui, k .. "num", k .. "side", "key", tostring(i))
	add(ui, k .. "age", k .. "side", "age", agent.age)

	if info.prompt then
		add(ui, k .. "prompt", k, "prompt", info.prompt)
	end
	if agent.status == "waiting" then
		line(ui, k .. "ask", k, "row ask", "bell", info.question or (if agent.detail ~= "" then agent.detail else "Waiting for your input"))
	end
	if agent.status == "busy" and #info.acts > 0 then
		add(ui, k .. "acts", k, "acts")
		for j, a in info.acts do
			line(ui, `{k}act{j}`, k .. "acts", if j == 1 then "row act now" else "row act", a.icon, a.text)
		end
	elseif info.reply then
		add(ui, k .. "reply", k, "reply", info.reply)
	elseif #info.acts > 0 then
		line(ui, k .. "last", k, "row act", info.acts[1].icon, info.acts[1].text)
	end

	local stats = {}
	local function stat(name: string, text: string?)
		if text then
			table.insert(stats, { name, text })
		end
	end
	stat("gauge", info.context and info.context > 0 and `{info.context // 1000}k` or nil)
	stat("users", if info.subagents > 0 then `{info.subagents}` else nil)
	stat("diff", if info.added and (info.added > 0 or info.removed > 0) then `+{info.added} −{info.removed}` else nil)
	stat("chart", info.cost and string.format("$%.2f", info.cost))
	stat("shield", info.mode)
	if #stats > 0 then
		add(ui, k .. "foot", k, "foot")
		for n, s in stats do
			line(ui, `{k}stat{n}`, k .. "foot", "stat", s[1], s[2])
		end
	end
end

local drawn: { string } = {}
local last_at = 0

local function draw(ui, model: any)
	for _, key in drawn do
		ui.remove(key)
	end
	drawn = { "head" }
	local group: { [string]: { number } } = { waiting = {}, busy = {}, idle = {} }
	for i, agent in model.agents do
		table.insert(group[agent.status] or group.idle, i)
	end

	-- The head stays above the scrolling body.
	add(ui, "head", "top", "head")
	add(ui, "title", "head", "title", "Agents")
	for n, section in SECTIONS do
		add(ui, `sum{n}`, "head", `sum {section.id}`)
		add(ui, `sum{n}d`, `sum{n}`, "dot")
		add(ui, `sum{n}n`, `sum{n}`, "count", tostring(#group[section.id]))
		add(ui, `sum{n}l`, `sum{n}`, "label", section.label)
	end
	add(ui, "hint", "head", "hint")
	for n, pair in { { "1–9", "jump" }, { "↑↓", "move" }, { "esc", "close" } } do
		add(ui, `h{n}k`, "hint", "key", pair[1])
		add(ui, `h{n}t`, "hint", "label", pair[2])
	end

	for _, section in SECTIONS do
		local list = group[section.id]
		if #list > 0 then
			local key = "s_" .. section.id
			table.insert(drawn, key)
			add(ui, key, "body", `section {section.id}`)
			add(ui, key .. "h", key, "heading")
			add(ui, key .. "d", key .. "h", "dot")
			add(ui, key .. "l", key .. "h", "label", section.label)
			add(ui, key .. "g", key, "grid")
			for _, i in list do
				card(ui, key .. "g", i, model.agents[i], i == model.at)
			end
		end
	end
	if #model.agents == 0 then
		table.insert(drawn, "empty")
		add(ui, "empty", "body", "empty", if model.loaded then "No agents running" else "Looking…")
	elseif model.at ~= last_at then
		last_at = model.at
		ui.scroll_into_view(`card{model.at}`, "nearest")
	end
end

return {
	mount = function(ui, model)
		drawn, last_at = {}, 0
		add(ui, "wrap", "", "wrap")
		add(ui, "veil", "wrap", "veil")
		ui.bind("veil", "click")
		add(ui, "panel", "wrap", "panel")
		ui.attr("panel", "tabindex", "0")
		ui.bind("panel", "keydown")
		add(ui, "top", "panel", "fixed")
		add(ui, "body", "panel", "body")
		draw(ui, model)
		-- A layer is what takes the keys from the terminal and keeps them until it closes.
		ui.layer("wrap", "modal", { focus = "panel" })
	end,
	update = draw,
}
