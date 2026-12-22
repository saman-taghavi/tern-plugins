--!strict
-- Splits Markdown into right-to-left and left-to-right runs, and pins the direction of
-- code and paths inside Persian lines. Tern lays out a whole Markdown node one way.

export type Run = { rtl: boolean, text: string }

local LRM = "\u{200E}"
local RLM = "\u{200F}"

local function is_persian(c: number): boolean
	return (c >= 0x0620 and c <= 0x064A)
		or (c >= 0x066E and c <= 0x06D5)
		or (c >= 0x06FA and c <= 0x06FF)
		or (c >= 0x0750 and c <= 0x077F)
		or (c >= 0xFB50 and c <= 0xFDFF)
		or (c >= 0xFE70 and c <= 0xFEFC)
end

local function is_latin(c: number): boolean
	return (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or (c >= 0xC0 and c <= 0x24F)
end

-- Words of each script, leaving out code and links.
local function count(text: string): (number, number)
	local prose = string.gsub(string.gsub(text, "`[^`\n]*`", " "), "%a+://%S+", " ")
	local persian, latin, last = 0, 0, ""
	for _, c in utf8.codes(prose) do
		local kind = if is_persian(c) then "p" elseif is_latin(c) then "l" else ""
		if kind == "p" and last ~= "p" then
			persian += 1
		elseif kind == "l" and last ~= "l" then
			latin += 1
		end
		if c ~= 0x200C then -- the half-space joins two parts of one word
			last = kind
		end
	end
	return persian, latin
end

-- An English sentence that quotes a Persian word stays left to right.
local function is_rtl(text: string): boolean
	local persian, latin = count(text)
	return persian > 0 and persian / (persian + latin) >= 0.3
end

local function fence_of(line: string): string?
	return string.match(line, "^%s*(```+)") or string.match(line, "^%s*(~~~+)")
end

-- Tern keeps a table's first column on the left whatever the direction.
local function mirror(row: string): string
	local cells: { string } = {}
	local body = string.gsub(string.match(row, "^%s*|(.-)|?%s*$") or "", "\\|", "\1")
	for _, cell in string.split(body, "|") do
		table.insert(cells, 1, (string.gsub(cell, "\1", "\\|")))
	end
	return "|" .. table.concat(cells, "|") .. "|"
end

local function pin(line: string, rtl: boolean): string
	local mark = string.match(line, "^%s*[#>%-%*%+]+%s+") or string.match(line, "^%s*%d+[%.%)]%s+") or string.match(line, "^%s*") or ""
	local body = string.sub(line, #mark + 1)
	if string.sub(body, 1, 1) == "|" then
		return if rtl then mirror(line) else line
	end
	if is_rtl(line) ~= rtl then
		local m = if rtl then LRM else RLM
		-- Only a line with words of its own has a direction to keep.
		local persian, latin = count(body)
		return if persian + latin > 0 then mark .. m .. body .. m else line
	end
	if rtl then
		body = string.gsub(body, "(`+)([^`]+)(`+)", LRM .. "%1%2%3" .. LRM)
		body = string.gsub(" " .. body, "([%s%(])([/~@#$%.%-]+%w)", "%1" .. LRM .. "%2")
		body = string.gsub(string.sub(body, 2), "(%w[/%+#]+)(%s)", "%1" .. LRM .. "%2")
	end
	return mark .. body
end

local M = {}

function M.runs(text: string): { Run }
	-- Blocks: split at blank lines outside code, keeping indented lines with their list.
	local blocks: { { lines: { string }, code: boolean } } = {}
	local cur: { string } = {}
	local fence: string? = nil
	local function flush(code: boolean)
		if #cur > 0 then
			table.insert(blocks, { lines = cur, code = code })
			cur = {}
		end
	end
	for _, line in string.split(string.gsub(text, "\r\n", "\n"), "\n") do
		local mark = fence_of(line)
		if fence then
			table.insert(cur, line)
			if mark and string.sub(mark, 1, #fence) == fence then
				if string.match(line, "^[`~]") then
					flush(true)
				end
				fence = nil
			end
		elseif mark then
			if string.match(line, "^[`~]") then
				flush(false)
			end
			fence = mark
			table.insert(cur, line)
		elseif string.match(line, "^%s*$") then
			flush(false)
		else
			local prev = blocks[#blocks]
			if #cur == 0 and prev and not prev.code and string.match(line, "^%s%s") then
				table.remove(blocks)
				cur = prev.lines
				table.insert(cur, "")
			end
			table.insert(cur, line)
		end
	end
	flush(fence ~= nil)

	local runs: { Run } = {}
	for _, block in blocks do
		local body = table.concat(block.lines, "\n")
		local rtl = not block.code and is_rtl(body)
		if not block.code then
			local inside = false
			for i, line in block.lines do
				if fence_of(line) then
					inside = not inside
				elseif not inside then
					block.lines[i] = pin(line, rtl)
				end
			end
			body = table.concat(block.lines, "\n")
		end
		local last = runs[#runs]
		if last and last.rtl == rtl then
			last.text ..= "\n\n" .. body
		else
			table.insert(runs, { rtl = rtl, text = body })
		end
	end
	return runs
end

return M
