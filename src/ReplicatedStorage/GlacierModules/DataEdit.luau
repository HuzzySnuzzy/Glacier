-- ModuleScript: DataEdit
-- WHAT A DEVELOPER CAN CHANGE IN A PLAYER'S SAVE (the mod menu's DATA pages;
-- docs/SAVES.md, "Changing someone's save"). Only the rules of it, on plain
-- tables: DataServer finds the save, whichever server has it, and checks who
-- is asking.
--
--   DataEdit.Section(what)                      the part of a save it is in
--   DataEdit.Clean(section, s, lib)             that part, put right
--   DataEdit.Do(what, s, key, value, lib)       true and what it is now, or
--                                               false and why not
--   DataEdit.View(data, lib)                    what the pages show
--
-- `lib` is the game: { Career, Cards, WeaponXP, gun(name) -> class, sold;
-- camo(name) -> name; guns() -> every gun there is; sold(kind) -> every gun
-- ("gun") or camo ("camo") with a price }.
--
-- Plain Lua (tools/test_dataedit.lua).

local DataEdit = {}

local MOST = 1e9            -- credits or Essence changed at once

local function number(v)
	v = tonumber(v)
	if not v or v ~= v then return nil end
	return math.max(-MOST, math.min(math.floor(v), MOST))
end

local OPS = {}
local function op(what, section, run) OPS[what] = { section = section, run = run } end

--=====================================================================
-- RANK, PRESTIGE, CREDITS
--=====================================================================

-- At the start of a rank; past the last one, at its end: ready to prestige.
local function toRank(c, rank, Career)
	c.xp = 0
	for r = 1, math.min(rank, Career.Ranks() + 1) - 1 do c.xp = c.xp + Career.Need(c.prestige, r) end
	c.total = math.max(c.total, c.xp)
end

local function standing(c, Career)
	local rank, _, _, full = Career.Rank(c.xp, c.prestige)
	return ("prestige %d, rank %d (%s)%s"):format(c.prestige, rank, Career.RankName(c.prestige, rank), full and ", full" or "")
end

op("rank", "career", function(c, _, v, lib)
	v = number(v)
	if not v or v < 1 or v > lib.Career.Ranks() + 1 then return false, "there is no such rank" end
	toRank(c, v, lib.Career)
	return true, standing(c, lib.Career)
end)

-- (The rank they had, from its start: a later prestige's ranks take longer.)
op("prestige", "career", function(c, _, v, lib)
	v = number(v)
	if not v or v < 0 or v > lib.Career.Prestiges() then return false, "there is no such prestige" end
	local rank = lib.Career.Rank(c.xp, c.prestige)
	c.prestige = v
	toRank(c, rank, lib.Career)
	return true, standing(c, lib.Career)
end)

op("xp", "career", function(c, _, v, lib)
	v = number(v)
	if not v then return false, "how much?" end
	lib.Career.AddXP(c, v)
	return true, standing(c, lib.Career)
end)

local function credits(c, lib) return lib.Career.Words(c.credits) .. " credits" end

op("credits", "career", function(c, _, v, lib)
	v = number(v)
	if not v then return false, "how many?" end
	lib.Career.AddCredits(c, v)
	return true, credits(c, lib)
end)

op("creditsSet", "career", function(c, _, v, lib)
	v = number(v)
	if not v then return false, "how many?" end
	c.credits, c.part = math.max(v, 0), 0
	return true, credits(c, lib)
end)

op("tag", "career", function(c)
	c.tag = ""
	return true, "no clan tag"
end)

--=====================================================================
-- WHAT THEY HAVE BOUGHT
--=====================================================================

local LISTS = { gun = "guns", camo = "camos" }

local function owns(kind)
	return function(c, key, v, lib)
		local name, sold = lib[kind](key)
		if not name or not sold then return false, "that is not for sale" end
		c[LISTS[kind]][name] = v == true or nil
		return true, name .. (v == true and ": theirs" or ": theirs no more")
	end
end
op("gun", "career", owns("gun"))
op("camo", "career", owns("camo"))

local function all(kind)
	return function(c, _, v, lib)
		local list, n = {}, 0
		if v == true then
			for _, name in ipairs(lib.sold(kind)) do list[name], n = true, n + 1 end
		end
		c[LISTS[kind]] = list
		return true, ("%d %s bought"):format(n, kind == "gun" and "weapons" or "camos")
	end
end
op("guns", "career", all("gun"))
op("camos", "career", all("camo"))

--=====================================================================
-- CARDS AND ESSENCE
--=====================================================================

local function essence(s, lib) return lib.Career.Words(s.essence) .. " Essence" end

op("essence", "cards", function(s, _, v, lib)
	v = number(v)
	if not v then return false, "how much?" end
	s.essence = math.max(0, math.min(s.essence + v, MOST))
	return true, essence(s, lib)
end)

op("essenceSet", "cards", function(s, _, v, lib)
	v = number(v)
	if not v then return false, "how much?" end
	s.essence = math.max(v, 0)
	return true, essence(s, lib)
end)

-- So many more of a card, or fewer. (An Exotic is had or not.)
local function some(s, id, n, Cards)
	if n > 0 then
		for _ = 1, math.min(n, Cards.Settings().most) do Cards.Add(s, id) end
	else
		local left = Cards.Has(s, id) + n
		s.have[id] = left > 0 and left or nil
		if left <= 0 then s.new[id] = nil end
	end
end

op("card", "cards", function(s, key, v, lib)
	local Cards = lib.Cards
	local card = Cards.Get(key)
	v = number(v)
	if not card or not v then return false, "there is no such card" end
	if Cards.Endless(key) then return false, "everyone has that one, without end" end
	some(s, key, v, Cards)
	return true, ("%s x%d"):format(card.name, Cards.Has(s, key))
end)

op("cards", "cards", function(s, _, v, lib)
	local Cards = lib.Cards
	for _, id in ipairs(Cards.All()) do
		if not Cards.Endless(id) then some(s, id, v == true and Cards.Settings().most or -MOST, Cards) end
	end
	return true, v == true and ("every card, x%d"):format(Cards.Settings().most) or "no cards but the endless ones"
end)

--=====================================================================
-- THE LEVELS OF THEIR WEAPONS
--=====================================================================

local function level(v, lib)
	v = number(v)
	return v and v >= 1 and v <= lib.WeaponXP.Settings().maxLevel and v or nil
end

op("level", "weaponXP", function(s, key, v, lib)
	local class = lib.gun(key)
	v = level(v, lib)
	if not class then return false, "there is no such weapon" end
	if not v then return false, "there is no such level" end
	s.xp[class] = v > 1 and lib.WeaponXP.TotalFor(v) or nil
	return true, ("%s: level %d"):format(class, v)
end)

op("levels", "weaponXP", function(s, _, v, lib)
	v = level(v, lib)
	if not v then return false, "there is no such level" end
	s.xp = {}
	if v > 1 then
		for _, class in ipairs(lib.guns()) do s.xp[class] = lib.WeaponXP.TotalFor(v) end
	end
	return true, ("every weapon: level %d"):format(v)
end)

--=====================================================================

function DataEdit.Section(what)
	local o = type(what) == "string" and OPS[what]
	return o and o.section or nil
end

function DataEdit.Clean(section, s, lib)
	s = type(s) == "table" and s or {}
	if section == "career" then return lib.Career.Clean(s) end
	if section == "cards" then return lib.Cards.Clean(s) end
	if section == "weaponXP" and type(s.xp) ~= "table" then s.xp = {} end
	return s
end

function DataEdit.Do(what, s, key, value, lib)
	local o = type(what) == "string" and OPS[what]
	if not o then return false, "that cannot be changed" end
	return o.run(s, type(key) == "string" and key or nil, value, lib)
end

-- (Looks and changes nothing: the parts are the caller's own copies.)
function DataEdit.View(data, lib)
	data = type(data) == "table" and data or {}
	local c = DataEdit.Clean("career", data.career, lib)
	local s = DataEdit.Clean("cards", data.cards, lib)
	local w = DataEdit.Clean("weaponXP", data.weaponXP, lib)
	local rank, into, need, full = lib.Career.Rank(c.xp, c.prestige)
	local levels = {}
	for class, xp in pairs(w.xp) do levels[class] = (lib.WeaponXP.Level(xp)) end
	return {
		prestige = c.prestige, rank = full and rank + 1 or rank, into = into, need = need,
		credits = c.credits, tag = c.tag, guns = c.guns, camos = c.camos,
		essence = s.essence, have = s.have, levels = levels,
	}
end

return DataEdit
