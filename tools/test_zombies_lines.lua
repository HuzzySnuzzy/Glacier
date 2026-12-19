-- tools/test_zombies_lines.lua: the Zombies pack's four (Gamemodes/Zombies/
-- Cast and Lines) outside Roblox -- every one of them has something for
-- every moment the game sets off, banter is between two of them, {name}
-- only where there is a name to put in, and -- the lines swear, the pack is
-- 18+ -- with Bleep Swearing on (Bleep) not one swear is left showing, and
-- nothing that isn't one gets bleeped. Run by tools/check_place.py; prints
-- FAIL: lines.
--
--   lua5.1 tools/test_zombies_lines.lua <repo root>

local root = arg[1] or "."
local dir = root .. "/src/ServerStorage/Packs/Zombies/Gamemodes/Zombies/"

-- (Cast's colours are Roblox's.)
Color3 = { fromRGB = function(r, g, b) return { r, g, b } end }
local Cast = dofile(dir .. "Cast.luau")
local Lines = dofile(dir .. "Lines.luau")
local Bleep = dofile(dir .. "Bleep.luau")

local fails = 0
local function check(cond, what)
	if not cond then
		fails = fails + 1
		print("FAIL: " .. what)
	end
end

local MOMENTS = {
	"intro", "round_start", "round_end", "kill", "headshot", "melee_kill", "multikill", "crawler",
	"last_zombie", "hurt_low", "downed", "teammate_down", "revived", "reviving", "box_good", "box_bad",
	"box_special", "box_move", "upgrade", "wallbuy", "door", "power", "trap", "teleport", "egg", "idle",
	"gameover", "deny_points",
}
local PERKS = { "any", "ironhide", "quickhands", "rapidround", "fleetfoot", "thirdhand", "secondwind" }
local POWERUPS = { "fullreload", "onehit", "doublepay", "blast", "boardsup", "bargain" }
local NAMED = { teammate_down = true, revived = true, reviving = true }

-- Still showing after Bleep, these would be a swear it missed: anywhere in
-- a word (STEMS), or the whole word (WORDS).
local STEMS = { "fuck", "shit", "bitch", "cunt", "bastard", "bollock", "wank", "twat", "piss", "damn", "goddam",
	"dickhead", "asshole", "arsehole", "vaffancul", "cazz", "merda", "stronz", "minchia", "faen", "helvete", "dritt",
	"scheiss", "verdamm", "arschloch", "kacke", "godverdom", "verdomm", "klootzak" }
local WORDS = { "ass", "arse", "hell", "crap", "dick", "tit", "tits", "prick", "turd", "bugger", "arsch", "kut", "lul", "zak" }

-- And these are not swears: Bleep leaves them alone.
local CLEAN = "Hello, shell, class, pass, assume, scrap, title, Dickens, Hellas, Mississippi, cocktail, assassin, lull, zakat, mistake."
check(Bleep.Text(CLEAN) == CLEAN, "Bleep bleeps words that aren't swears: " .. Bleep.Text(CLEAN))
check(Bleep.Text("Fuckin' oath, ya bastard. Holy shit! Faen. Vaffanculo!") == "#@$%' oath, ya #@$%. Holy #@$%! #@$%. #@$%!",
	"Bleep bleeps a line: " .. Bleep.Text("Fuckin' oath, ya bastard. Holy shit! Faen. Vaffanculo!"))

local function textOf(line)
	if type(line) == "table" then return line.text end
	return line
end

local function checkText(who, where, text, named)
	check(type(text) == "string" and #text > 0, ("%s %s: a line with no text"):format(who, where))
	if type(text) ~= "string" then return end
	local lower = string.lower(Bleep.Text(text))
	for _, stem in ipairs(STEMS) do
		check(not string.find(lower, stem, 1, true), ("%s %s: \"%s\" still says %s with bleeping on -- add it to Bleep"):format(who, where, text, stem))
	end
	for _, word in ipairs(WORDS) do
		check(not string.find(lower, "%f[%a]" .. word .. "%f[%A]"), ("%s %s: \"%s\" still says %s with bleeping on -- add it to Bleep"):format(who, where, text, word))
	end
	if not named then
		check(not string.find(text, "{name}", 1, true), ("%s %s: {name} where there is no name: \"%s\""):format(who, where, text))
	end
end

local function checkList(who, where, list, named, least)
	check(type(list) == "table" and #list >= (least or 1), ("%s has %s lines for %s (needs %d)"):format(who, type(list) == "table" and #list or 0, where, least or 1))
	if type(list) ~= "table" then return end
	local seen = {}
	for _, line in ipairs(list) do
		local text = textOf(line)
		checkText(who, where, text, named)
		check(not seen[text], ("%s %s: \"%s\" twice"):format(who, where, tostring(text)))
		seen[tostring(text)] = true
		if type(line) == "table" then
			for _, field in ipairs({ "sound", "clean" }) do
				local v = line[field]
				if v ~= nil then
					local n = tonumber(v)
					check(n ~= nil and n > 0 and n == math.floor(n), ("%s %s: %s is not an asset id: \"%s\""):format(who, where, field, tostring(text)))
				end
			end
			check(line.clean == nil or line.sound ~= nil, ("%s %s: a clean take with no recording: \"%s\""):format(who, where, tostring(text)))
		end
	end
end

local ids = {}
check(#Cast == 4, "four in the cast")
for _, c in ipairs(Cast) do
	ids[c.id] = true
	check(type(c.name) == "string" and type(c.full) == "string", c.id .. " has a name and a full name")
	local mine = Lines[c.id]
	check(type(mine) == "table", c.id .. " has lines")
	if type(mine) == "table" then
		for _, moment in ipairs(MOMENTS) do
			-- The often ones need plenty, so nothing comes round again soon.
			local least = (moment == "kill") and 6 or ((moment == "round_start" or moment == "headshot") and 4 or 2)
			checkList(c.id, moment, mine[moment], NAMED[moment], least)
		end
		check(type(mine.perk) == "table", c.id .. " has perk lines")
		for _, perk in ipairs(PERKS) do
			checkList(c.id, "perk." .. perk, mine.perk and mine.perk[perk], false, perk == "any" and 3 or 1)
		end
		check(type(mine.powerup) == "table", c.id .. " has power-up lines")
		for _, id in ipairs(POWERUPS) do
			checkList(c.id, "powerup." .. id, mine.powerup and mine.powerup[id], false, 1)
		end
		checkList(c.id, "special.ice", mine.special and mine.special.ice, false, 2)
	end
end

-- Banter: two of the four each time, each pair with a few.
local pairsSeen = {}
check(type(Lines.banter) == "table" and #Lines.banter > 0, "there is banter")
for i, ex in ipairs(Lines.banter or {}) do
	local who, count = {}, 0
	check(#ex >= 2, ("banter %d has at least two lines"):format(i))
	for _, step in ipairs(ex) do
		check(ids[step[1]] ~= nil, ("banter %d: %s is not one of the four"):format(i, tostring(step[1])))
		checkText("banter " .. i, tostring(step[1]), step[2], false)
		if not who[step[1]] then who[step[1]] = true count = count + 1 end
	end
	check(count == 2, ("banter %d is between two of them (it has %d)"):format(i, count))
	local names = {}
	for id in pairs(who) do table.insert(names, id) end
	table.sort(names)
	local key = table.concat(names, "|")
	pairsSeen[key] = (pairsSeen[key] or 0) + 1
end
for a in pairs(ids) do
	for b in pairs(ids) do
		if a < b then
			check((pairsSeen[a .. "|" .. b] or 0) >= 2, ("%s and %s have at least two exchanges"):format(a, b))
		end
	end
end

print(("zombies lines: %d cast, %d banter -- %d failures"):format(#Cast, #(Lines.banter or {}), fails))
