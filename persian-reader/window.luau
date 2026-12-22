--!strict
-- Opens the reader beside a Claude pane when Claude's mod runs `tern open <pane>.json`.

local KIND = "persian-reader.reader"
local DIR = (tern.getenv("HOME") or "") .. "/.cache/tern-persian"
tern.fs.mkdir(DIR)

local function file_of(pane: number): string
	return DIR .. "/" .. string.format("%d", pane) .. ".json"
end

-- Claude pane → its reader, kept across reloads.
local function readers(): { [string]: number }
	return tern.kv.get("readers") or {}
end

local function reader_of(cx, claude: number): number?
	local pane = readers()[string.format("%d", claude)]
	return if pane and cx.session:pane(pane) then pane else nil
end

local function show(cx, claude: number)
	local pane = cx:new_block(KIND, { file_of(claude) }, "default", { focus = false, target = claude, dir = "right", ratio = 0.42 })
	if pane then
		local all = readers()
		all[string.format("%d", claude)] = pane
		tern.kv.set("readers", all)
	end
end

tern.route.open(function(req, cx)
	if req.origin ~= "cli" then
		return nil
	end
	local id = string.match(req.path, "/%.cache/tern%-persian/(%d+)%.json$")
	local claude = id and tonumber(id)
	if not claude then
		return nil
	end
	if reader_of(cx, claude) then
		cx.hosts:send(nil, { path = file_of(claude) })
	elseif cx.session:pane(claude) then
		show(cx, claude)
	end
	return { handled = true }
end)

tern.command({
	id = "toggle",
	title = "Show/hide Persian reader",
	keys = { "cmd+alt+r" },
	run = function(cx)
		local pane = cx.session:focused()
		if not pane then
			return
		end
		for claude, reader in readers() do
			if reader == pane then
				pane = tonumber(claude) :: number
			end
		end
		local reader = reader_of(cx, pane)
		if reader then
			cx.layout:close(reader)
		elseif tern.fs.exists(file_of(pane)) then
			show(cx, pane)
		else
			cx:toast("info", "No Persian in this pane's chat yet")
		end
	end,
})

tern.on("pane_closed", function(ev, cx)
	local all = readers()
	local key = string.format("%d", ev.pane)
	if all[key] then
		if cx.session:pane(all[key]) then
			cx.layout:close(all[key])
		end
		all[key] = nil
		tern.kv.set("readers", all)
	end
	if tern.fs.exists(file_of(ev.pane)) then
		tern.fs.remove(file_of(ev.pane))
	end
end)
