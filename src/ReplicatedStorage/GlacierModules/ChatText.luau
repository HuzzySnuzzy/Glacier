-- ModuleScript: ChatText
-- Parent: ReplicatedStorage
--
-- THE ^ CODES of Glacier chat, as Call of Duty had them: a caret and a digit
-- colours what follows, a caret and a letter animates it.
--
--   ^0 black   ^1 red    ^2 green   ^3 yellow   ^4 blue
--   ^5 cyan    ^6 pink   ^7 white   ^8 the sender's team colour   ^9 grey
--   ^#rrggbb   any colour, by its hex ("^#ff9640" orange): a name in its
--              own colour (Zombies' soldiers)
--
--   ^R rainbow   ^W wave   ^S shake   ^P pulse   ^B blink
--   ^T typewriter (types itself out)        ^N back to plain
--
-- Effects stack (^R^W is a rainbow wave) until ^N. A colour ends a rainbow.
-- ^^ is a caret. Letters are either case. Anything else after a caret is
-- left as typed, so "^_^" is still "^_^".
--
-- Pure Lua, no Roblox types: the chat (Player/Chat) turns the colour keys
-- into Color3s, and tools/test_chattext.lua runs this as it is.

local ChatText = {}

ChatText.COLOURS = {
	["0"] = { 0, 0, 0 },       ["1"] = { 255, 80, 80 },    ["2"] = { 110, 230, 110 },
	["3"] = { 255, 230, 90 },  ["4"] = { 90, 140, 255 },   ["5"] = { 90, 230, 240 },
	["6"] = { 240, 110, 220 }, ["7"] = { 255, 255, 255 },  ["9"] = { 165, 170, 178 },
	-- "8" is the sender's team colour: the chat fills it in.
}

ChatText.EFFECTS = { r = "rainbow", w = "wave", s = "shake", p = "pulse", b = "blink", t = "type" }

local function copy(set)
	local out = {}
	for k, v in pairs(set) do out[k] = v end
	return out
end

local function hasAny(set)
	return next(set) ~= nil
end

-- text -> runs: { { text = "...", colour = "1".."9" or nil, effects = { rainbow = true, ... } or nil } }
-- level: 2 colours and effects (default), 1 colours only, 0 no codes at all
-- (they are taken out and the text shown plain).
function ChatText.Parse(text, level)
	text = tostring(text or "")
	level = level == nil and 2 or level
	local runs = {}
	local colour, effects = nil, {}
	local buf = {}

	local function flush()
		if #buf == 0 then return end
		local run = { text = table.concat(buf), colour = colour }
		if hasAny(effects) then run.effects = copy(effects) end
		-- Joined onto the run before when nothing about it changed.
		local last = runs[#runs]
		local same = last and last.colour == run.colour
			and ((last.effects == nil and run.effects == nil)
				or (last.effects and run.effects and ChatText.SameEffects(last.effects, run.effects)))
		if same then
			last.text = last.text .. run.text
		else
			table.insert(runs, run)
		end
		buf = {}
	end

	local i, n = 1, #text
	while i <= n do
		local ch = text:sub(i, i)
		if ch == "^" and i < n then
			local code = text:sub(i + 1, i + 1)
			local lower = code:lower()
			if code == "^" then
				table.insert(buf, "^")
				i += 2
			elseif ChatText.COLOURS[code] or code == "8" then
				flush()
				if level >= 1 then
					colour = code
					effects.rainbow = nil
				end
				i += 2
			elseif code == "#" and text:sub(i + 2, i + 7):match("^%x%x%x%x%x%x$") then
				-- ^#rrggbb: any colour.
				flush()
				if level >= 1 then
					colour = "#" .. text:sub(i + 2, i + 7):lower()
					effects.rainbow = nil
				end
				i += 8
			elseif ChatText.EFFECTS[lower] then
				flush()
				if level >= 2 then effects[ChatText.EFFECTS[lower]] = true end
				i += 2
			elseif lower == "n" then
				flush()
				colour, effects = nil, {}
				i += 2
			else
				table.insert(buf, ch)
				i += 1
			end
		else
			table.insert(buf, ch)
			i += 1
		end
	end
	flush()
	return runs
end

function ChatText.SameEffects(a, b)
	for k in pairs(a) do if not b[k] then return false end end
	for k in pairs(b) do if not a[k] then return false end end
	return true
end

-- The words alone, codes taken out: for the console, logs, and length checks.
function ChatText.Strip(text)
	local out = {}
	for _, run in ipairs(ChatText.Parse(text, 0)) do table.insert(out, run.text) end
	return table.concat(out)
end

-- Rich text a sender's message arrives in (Roblox escapes < > & in what
-- players type; its own system lines can carry <font> tags) back to plain
-- characters. The chat never shows text as rich text, so nothing a player
-- types can style or break a line.
function ChatText.Plain(text)
	text = tostring(text or "")
	text = text:gsub("<[^<>]->", "")
	text = text:gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&quot;", "\""):gsub("&apos;", "'")
	text = text:gsub("&#(%d+);", function(d)
		local c = tonumber(d)
		return (c and c >= 32 and c < 127) and string.char(c) or ""
	end)
	text = text:gsub("&amp;", "&")
	return text
end

return ChatText
