--!strict
-- ⌥ twice (or ⌥⌘A) floats the Agents panel over the window, or closes it. It belongs to no tab.

local ID = "agents"
local seen = ""
local shown, timer, agents, at, loaded, last_alt = false, nil :: any, {} :: { any }, 1, false, 0

local function model()
	return { agents = agents, at = at, loaded = loaded }
end

local function close()
	shown = false
	if timer then
		timer:cancel()
	end
	tern.ui.unmount(ID)
end

local function poll(cx)
	cx.hosts:send(nil, {}):next(function(list, err)
		if shown and not err then
			agents, loaded = list, true
			at = math.clamp(at, 1, math.max(#agents, 1))
			-- Redraw only on a change, so hover and scroll stay put.
			local now = tern.json.encode(tern.json.array(agents))
			if now ~= seen then
				seen = now
				tern.ui.update(ID, model())
			end
		end
	end)
	timer = tern.timer(2000, function(next_cx)
		if shown then
			poll(next_cx)
		end
	end)
end

local function jump(i: number, cx)
	local agent = agents[i]
	if agent then
		close()
		cx.hosts:send(nil, { focus = agent.pane })
	end
end

local function event(ev, cx)
	local key = ev.value
	if ev.ev == "click" then
		local i = tonumber(string.match(ev.key, "^card(%d+)$"))
		if i then
			jump(i, cx)
		elseif ev.key == "veil" then
			close()
		end
	elseif ev.ev == "keydown" then
		if key == "Alt" then
			if tern.now() - last_alt < 500 then
				close()
			end
			last_alt = tern.now()
		elseif tonumber(key) then
			jump(tonumber(key) :: number, cx)
		elseif key == "Enter" then
			jump(at, cx)
		elseif key == "Escape" or key == "q" then
			close()
		elseif key == "ArrowUp" or key == "ArrowLeft" or key == "k" then
			at = math.max(at - 1, 1)
			tern.ui.update(ID, model())
		elseif key == "ArrowDown" or key == "ArrowRight" or key == "j" then
			at = math.min(at + 1, math.max(#agents, 1))
			tern.ui.update(ID, model())
		end
	end
end

tern.command({
	id = "toggle",
	title = "Show/hide Agents",
	keys = { "alt>alt", "cmd+alt+a" },
	run = function(cx)
		if shown then
			close()
			return
		end
		shown, last_alt, seen = true, 0, ""
		tern.ui.mount(ID, {
			slot = "overlay.modal",
			model = model(),
			event = event,
			closed = function()
				shown = false
			end,
		})
		poll(cx)
	end,
})
