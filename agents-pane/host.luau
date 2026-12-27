--!strict
-- The list. Claude Code keeps each session's name and status in ~/.claude*/sessions/<pid>.json
-- and its transcript in ~/.claude*/projects/; a process's TERN_PANE says which pane it is in.

local HOME = tern.getenv("HOME") or ""
local TERN = "/Applications/Tern.app/Contents/MacOS/tern"
local RANK = { waiting = 1, idle = 2, busy = 3 }
local WORD = { waiting = "needs you", idle = "idle", busy = "working", agy = "agy" }
local TAIL = [[tail -c 400000 "$1"; echo; echo "SUBAGENTS $(find "${1%.jsonl}/subagents" -name '*.jsonl' -mmin -2 2>/dev/null | wc -l)"]]

type Act = { icon: string, text: string }
type Info = {
	model: string?,
	effort: string?,
	branch: string?,
	mode: string?,
	prompt: string?,
	reply: string?,
	question: string?,
	context: number?,
	cost: number?,
	added: number?,
	removed: number?,
	subagents: number,
	acts: { Act },
}
type Agent = { pane: number, name: string, status: string, detail: string, folder: string, since: number?, age: string, info: Info }
type Proc = { pane: number, program: string, command: string }

-- One line, cut between characters.
local function short(s: any, max: number): string
	local line = string.gsub(tostring(s or ""), "%s+", " ")
	local cut = utf8.offset(line, max + 1)
	return if cut and cut <= #line then string.sub(line, 1, cut - 1) .. "…" else line
end

local function act(name: string, input: any): Act
	local icon, what = "wrench", input.description or input.file_path or input.path or input.query or input.pattern or input.url or input.prompt or input.skill
	if name == "Bash" then
		icon, what = "terminal", input.description or input.command
	elseif name == "Read" then
		icon = "file"
	elseif name == "Edit" or name == "Write" then
		icon = "pen"
	elseif name == "Agent" or name == "SendMessage" then
		icon, what = "users", input.description or input.summary or input.to
	elseif name == "AskUserQuestion" then
		icon, what = "help", "Asked you a question"
	elseif name == "Skill" then
		icon = "sparkle"
	elseif string.find(name, "Web") or string.find(name, "hound") or string.find(name, "chrome") then
		icon = "globe"
	elseif string.find(name, "grep") or string.find(name, "find") or string.find(name, "search") then
		icon, what = "search", what or input.patterns and table.concat(input.patterns, ", ")
	end
	local tool = string.match(name, "__([^_].-)$") or name
	if what and input.file_path == what then
		what = string.match(what, "[^/]+$")
	end
	return { icon = icon, text = short(if what then `{tool} · {what}` else tool, 90) }
end

-- Reads the end of a transcript, newest line first.
local function digest(out: string): Info
	local info: Info = { subagents = tonumber(string.match(out, "SUBAGENTS%s+(%d+)%s*$")) or 0, acts = {} }
	local lines = string.split(out, "\n")
	for i = #lines, 1, -1 do
		local line = lines[i]
		local kind = string.find(line, '"type":"assistant"', 1, true) and "assistant"
			or string.find(line, '"type":"last-prompt"', 1, true) and not info.prompt and "prompt"
			or string.find(line, '"type":"cost-state"', 1, true) and not info.cost and "cost"
			or string.find(line, '"type":"permission-mode"', 1, true) and not info.mode and "mode"
		if kind and (kind ~= "assistant" or #info.acts < 3 or not info.reply) then
			local ok, d = pcall(tern.json.decode, line)
			if not ok then
				continue
			end
			if d.type == "last-prompt" and d.lastPrompt then
				info.prompt = short(d.lastPrompt, 140)
			elseif d.type == "cost-state" then
				info.cost, info.added, info.removed = d.totalCostUSD, d.totalLinesAdded, d.totalLinesRemoved
			elseif d.type == "permission-mode" then
				info.mode = d.permissionMode
			elseif d.type == "assistant" and not d.isSidechain and d.message then
				local m = d.message
				if not info.model and m.model and m.model ~= "<synthetic>" then
					info.model = string.gsub(m.model, "^claude%-", "")
					info.effort, info.branch = d.effort, d.gitBranch
					local u = m.usage
					if u then
						info.context = (u.input_tokens or 0) + (u.cache_read_input_tokens or 0) + (u.cache_creation_input_tokens or 0)
					end
				end
				for j = #m.content, 1, -1 do
					local c = m.content[j]
					if c.type == "tool_use" then
						if #info.acts == 0 and c.name == "AskUserQuestion" and c.input.questions then
							info.question = short(c.input.questions[1].question, 200)
						end
						if #info.acts < 3 then
							table.insert(info.acts, act(c.name, c.input))
						end
					elseif c.type == "text" and not info.reply then
						info.reply = short(c.text, 180)
					end
				end
			end
		end
	end
	return info
end

local function sessions(): { [number]: any }
	local found = {}
	for _, dir in tern.fs.list(HOME) do
		local root = HOME .. "/" .. dir
		if string.sub(dir, 1, 7) == ".claude" and tern.fs.exists(root .. "/sessions") then
			for _, file in tern.fs.list(root .. "/sessions") do
				local pid = tonumber(string.match(file, "^(%d+)%.json$"))
				if pid then
					-- A session may be rewriting its file.
					local ok, data = pcall(function()
						return tern.json.decode(tern.fs.read(root .. "/sessions/" .. file))
					end)
					if ok then
						data.transcript = `{root}/projects/{string.gsub(data.cwd or "", "[^%w]", "-")}/{data.sessionId}.jsonl`
						found[pid] = data
					end
				end
			end
		end
	end
	return found
end

-- A process never changes pane, so each pid is looked up only once.
local panes: { [number]: Proc | false } = {}

-- Looks up the pane of any pid not seen before, then calls done.
local function locate(pids: { number }, done: () -> ())
	local new = {}
	for _, pid in pids do
		if panes[pid] == nil then
			table.insert(new, string.format("%d", pid))
		end
	end
	if #new == 0 then
		done()
		return
	end
	tern.process.run({ "/bin/ps", "eww", "-o", "pid=,command=", "-p", table.concat(new, ",") }, function(ps)
		for line in string.gmatch(ps.stdout, "[^\n]+") do
			local pid, command = string.match(line, "^%s*(%d+)%s+(.*)$")
			if pid then
				local pane = tonumber(string.match(command, "%sTERN_PANE=(%d+)"))
				local program = string.match(string.match(command, "^%S+") or "", "[^/]+$") or ""
				panes[tonumber(pid) :: number] = if pane then { pane = pane, program = program, command = command } else false
			end
		end
		done()
	end)
end

-- How long the agent has been in its status.
local function age(since: number?): string
	if not since then
		return ""
	end
	local s = math.max(os.time() - since // 1000, 0)
	return if s < 60 then "now" elseif s < 3600 then `{s // 60}m` elseif s < 86400 then `{s // 3600}h` else `{s // 86400}d`
end

local function collect(claude: { [number]: any }, pids: { number }, titles: { [number]: string }): { Agent }
	local by_pane: { [number]: Agent } = {}
	for _, pid in pids do
		local at, s = panes[pid], claude[pid]
		if at and titles[at.pane] then
			local pane = at.pane
			if s then
				by_pane[pane] = {
					pane = pane,
					name = s.name or titles[pane],
					status = s.status or "idle",
					detail = s.waitingFor or "",
					folder = string.match(s.cwd or "", "[^/]+/?$") or "",
					since = s.statusUpdatedAt,
					age = age(s.statusUpdatedAt),
					info = s.info or { subagents = 0, acts = {} },
				}
			elseif at.program == "agy" and not by_pane[pane] then
				local info: Info = { subagents = 0, acts = {} }
				info.model = string.match(at.command, "%-%-model[ =](%S+)")
				info.effort = string.match(at.command, "%-%-effort[ =](%S+)")
				by_pane[pane] = { pane = pane, name = titles[pane], status = "agy", detail = "", folder = "", since = nil, age = "", info = info }
			end
		end
	end
	local list = {}
	for _, agent in by_pane do
		table.insert(list, agent)
	end
	table.sort(list, function(a, b)
		local x, y = RANK[a.status] or 4, RANK[b.status] or 4
		if x ~= y then
			return x < y
		end
		return a.pane < b.pane
	end)
	return list
end

local function gather(done: ({ Agent }) -> ())
	tern.process.run({ TERN, "ls", "--json" }, function(ls)
		local titles = {}
		for _, session in tern.json.decode(ls.stdout).sessions do
			for _, tab in session.tabs do
				for _, block in tab.blocks do
					titles[block.id] = tab.name or block.title
				end
			end
		end
		tern.process.run({ "/usr/bin/pgrep", "-x", "agy" }, function(agy)
			local claude, pids = sessions(), {}
			for pid in claude do
				table.insert(pids, pid)
			end
			for pid in string.gmatch(agy.stdout, "%d+") do
				table.insert(pids, tonumber(pid) :: number)
			end
			locate(pids, function()
				-- Read the transcripts of the sessions that are in a pane, one after another.
				local queue = {}
				for pid, s in claude do
					if panes[pid] then
						table.insert(queue, s)
					end
				end
				local function read(i: number)
					local s = queue[i]
					if s then
						tern.process.run({ "/bin/sh", "-c", TAIL, "sh", s.transcript }, function(r)
							s.info = digest(r.stdout)
							read(i + 1)
						end)
					else
						done(collect(claude, pids, titles))
					end
				end
				read(1)
			end)
		end)
	end)
end

tern.on("message", function(ev)
	if ev.data.focus then
		tern.process.run({ TERN, "focus", string.format("%d", ev.data.focus) }, function() end)
		return true
	end
	gather(function(agents)
		ev:reply(tern.json.array(agents))
	end)
	return nil
end)
