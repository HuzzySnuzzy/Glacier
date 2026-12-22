-- tools/test_chattext.lua: ReplicatedStorage.GlacierModules.ChatText -- chat's ^ codes --
-- outside Roblox: colours (^#rrggbb too), effects stacking and resetting, ^^, codes it
-- does not know left as typed, the levels sv_chat_codes picks, and rich
-- text turned back into plain characters. Run by tools/check_place.py;
-- prints FAIL: lines.
--
--   lua5.1 tools/test_chattext.lua <repo root>

local root = arg[1] or "."

-- Luau's compound assignment, for Lua 5.1.
local function luau(src)
	src = src:gsub("([%a_][%w_%.]*)%s*([%+%-%*/])=%s*([^\n]*)", function(lhs, op, rest)
		local body, tail = rest:match("^(.-)(%s+end%s*)$")
		if not body then body, tail = rest, "" end
		return lhs .. " = " .. lhs .. " " .. op .. " (" .. body .. ")" .. tail
	end)
	return src
end

local f = assert(io.open(root .. "/src/ReplicatedStorage/GlacierModules/ChatText.luau"))
local CT = assert(loadstring(luau(f:read("*a")), "ChatText"))()
f:close()

local fails = 0
local function check(name, cond)
	if not cond then fails = fails + 1; print("FAIL: " .. name) end
end

-- plain text is one run, no colour
local r = CT.Parse("hello there")
check("plain", #r == 1 and r[1].text == "hello there" and r[1].colour == nil and r[1].effects == nil)

-- a colour splits the text
r = CT.Parse("hi ^1red ^7white")
check("colour runs", #r == 3 and r[1].text == "hi " and r[2].colour == "1" and r[2].text == "red "
	and r[3].colour == "7" and r[3].text == "white")

-- effects stack until ^N
r = CT.Parse("^R^Wboth^Nplain")
check("stack", #r == 2 and r[1].effects and r[1].effects.rainbow and r[1].effects.wave and r[1].text == "both")
check("reset", r[2].text == "plain" and r[2].effects == nil and r[2].colour == nil)

-- a colour ends a rainbow but keeps other effects
r = CT.Parse("^r^wa^2b")
check("colour ends rainbow", #r == 2 and r[2].colour == "2" and r[2].effects and r[2].effects.wave
	and not r[2].effects.rainbow)

-- ^^ is a caret; an unknown code stays as typed
check("caret", CT.Strip("2^^3") == "2^3")
check("unknown kept", CT.Strip("^_^ hi") == "^_^ hi")
check("trailing caret", CT.Strip("up^") == "up^")

-- ^8 is the team colour key
r = CT.Parse("^8team")
check("team colour", r[1].colour == "8")

-- levels: 1 drops effects, 0 drops colours too, codes never shown
r = CT.Parse("^1^Wx", 1)
check("level 1", #r == 1 and r[1].colour == "1" and r[1].effects == nil and r[1].text == "x")
r = CT.Parse("^1^Wx", 0)
check("level 0", #r == 1 and r[1].colour == nil and r[1].effects == nil and r[1].text == "x")

-- strip
check("strip", CT.Strip("^1Hello ^R^Wworld^N!") == "Hello world!")

-- rich text back to plain characters
check("plain escapes", CT.Plain("a &lt;b&gt; &amp; c") == "a <b> & c")
check("plain tags", CT.Plain("<font color='#ff0000'>sys</font>") == "sys")
check("plain amp order", CT.Plain("&amp;lt;") == "&lt;")

-- ^#rrggbb: any colour; too short or not hex is left as typed; off at level 0
r = CT.Parse("^5[GLCR] ^#FF9640Voss^7: hi")
check("hex colour", #r == 3 and r[2].colour == "#ff9640" and r[2].text == "Voss" and r[3].colour == "7")
check("hex bad kept", CT.Strip("^#12zz34 x") == "^#12zz34 x" and CT.Strip("^#12 x") == "^#12 x")
r = CT.Parse("^#00ff00green", 0)
check("hex off", #r == 1 and r[1].colour == nil and r[1].text == "green")
check("hex strip", CT.Strip("^#00ff00green") == "green")

-- same-style runs are joined
r = CT.Parse("^1a^1b")
check("joined", #r == 1 and r[1].text == "ab")

print(("chat text: %d failures"):format(fails))
