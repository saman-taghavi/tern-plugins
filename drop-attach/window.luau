--!strict
-- Tern splits the pane when a file lands near a terminal's edge. Paste the file's
-- full path instead, escaped the way macOS terminals do, so Claude Code attaches it.

local function escape(path: string): string
	return (string.gsub(path, "[ \t\\'\"()%[%]{}&;<>|?*!$`]", "\\%0"))
end

tern.route.open(function(req, cx)
	if req.origin ~= "drop" or req.how ~= "split" then
		return nil
	end
	local pane = cx.session:focused()
	if pane == nil then
		return nil
	end
	-- Fails on a pane with no program (a file or browser block): Tern then splits as usual.
	local ok = pcall(function()
		cx:run(pane, "\27[200~" .. escape(req.path) .. " \27[201~")
	end)
	return if ok then { handled = true } else nil
end)
