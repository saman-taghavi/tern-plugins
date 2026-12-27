--!strict
-- Draws the panel from { agents, at, loaded }.

local WORD = { waiting = "needs you", idle = "idle", busy = "working", agy = "agy" }

local function add(ui, key: string, parent: string, tag: string, class: string, text: string?)
	ui.el(key, parent, tag)
	ui.classes(key, class)
	if text then
		ui.text(key, text)
	end
end

local function line(ui, key: string, parent: string, class: string, icon: string, text: string)
	add(ui, key, parent, "div", class)
	add(ui, key .. "i", key, "span", "ico")
	ui.icon(key .. "i", icon)
	add(ui, key .. "t", key, "span", "txt", text)
end

local function card(ui, i: number, agent: any, on: boolean)
	local k = `card{i}`
	local info = agent.info
	add(ui, k, "list", "div", `card {agent.status}{if on then " on" else ""}`)
	ui.bind(k, "click")
	add(ui, k .. "top", k, "div", "top")
	add(ui, k .. "num", k .. "top", "span", "num", tostring(i))
	add(ui, k .. "app", k .. "top", "span", "ico")
	ui.icon(k .. "app", if agent.status == "agy" then "sparkle" else "app-claude")
	add(ui, k .. "name", k .. "top", "span", "name", agent.name)
	add(ui, k .. "pill", k .. "top", "span", "pill", WORD[agent.status] or agent.status)

	add(ui, k .. "chips", k, "div", "chips")
	local n = 0
	local function chip(icon: string, text: string?)
		if text and text ~= "" then
			n += 1
			line(ui, `{k}chip{n}`, k .. "chips", "chip", icon, text)
		end
	end
	chip("cpu", info.model and (if info.effort then `{info.model} · {info.effort}` else info.model))
	chip("folder", agent.folder)
	chip("branch", if info.branch ~= "HEAD" then info.branch else nil)
	chip("clock", agent.age)
	chip("gauge", info.context and `{info.context // 1000}k`)
	chip("diff", if info.added and (info.added > 0 or info.removed > 0) then `+{info.added} −{info.removed}` else nil)
	chip("chart", info.cost and string.format("$%.2f", info.cost))
	chip("users", if info.subagents > 0 then `{info.subagents} running` else nil)
	chip("shield", info.mode)

	if info.prompt then
		line(ui, k .. "prompt", k, "row prompt", "user", info.prompt)
	end
	if agent.status == "waiting" then
		line(ui, k .. "ask", k, "row ask", "bell", info.question or agent.detail)
	end
	if agent.status ~= "idle" and #info.acts > 0 then
		add(ui, k .. "acts", k, "div", "acts")
		for j, a in info.acts do
			line(ui, `{k}act{j}`, k .. "acts", if j == 1 and agent.status == "busy" then "row act now" else "row act", a.icon, a.text)
		end
	elseif info.reply then
		line(ui, k .. "reply", k, "row", "message", info.reply)
	end
end

local drawn = false

local function draw(ui, model: any)
	if drawn then
		ui.remove("head")
		ui.remove("list")
	end
	drawn = true
	local count = { waiting = 0, busy = 0, idle = 0, agy = 0 }
	for _, agent in model.agents do
		if count[agent.status] then
			count[agent.status] += 1
		end
	end
	add(ui, "head", "panel", "div", "head")
	add(ui, "title", "head", "span", "title", "Agents")
	line(ui, "c1", "head", "chip waiting", "bell", `{count.waiting} need you`)
	line(ui, "c2", "head", "chip busy", "activity", `{count.busy} working`)
	line(ui, "c3", "head", "chip idle", "check", `{count.idle} idle`)
	line(ui, "c4", "head", "chip", "sparkle", `{count.agy} agy`)
	add(ui, "hint", "head", "span", "hint", "1–9 / ⏎ jump · ↑↓ move · esc close")
	add(ui, "list", "panel", "div", "list")
	for i, agent in model.agents do
		card(ui, i, agent, i == model.at)
	end
	if #model.agents == 0 then
		add(ui, "empty", "list", "div", "empty", if model.loaded then "No agents running" else "Looking…")
	else
		ui.scroll_into_view(`card{model.at}`, "nearest")
	end
end

return {
	mount = function(ui, model)
		add(ui, "wrap", "", "div", "wrap")
		add(ui, "veil", "wrap", "div", "veil")
		ui.bind("veil", "click")
		add(ui, "panel", "wrap", "div", "panel")
		ui.attr("panel", "tabindex", "0")
		ui.bind("panel", "keydown")
		draw(ui, model)
		-- A layer is what takes the keys from the terminal and keeps them until it closes.
		ui.layer("wrap", "modal", { focus = "panel" })
	end,
	update = draw,
}
