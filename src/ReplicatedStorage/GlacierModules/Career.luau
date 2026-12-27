-- ModuleScript: Career
-- A PLAYER'S CAREER, shared (docs/CAREER.md): credits and what they buy,
-- eleven ranks a prestige and ten prestiges, and the clan tag. The numbers
-- are the game's own (GlacierModules.CareerSettings).
--
-- CREDITS are earned by playing (Career.Earn) and spent on guns and camos.
-- A gun has a price: its module's `price`, else CareerSettings'. 0 is
-- everybody's. A camo with a `price` is bought once, for every gun; one
-- without is unlocked by a gun's level, for that gun alone (WeaponXP).
--
-- RANK is XP: each rank is filled, then the next begins. With the last one
-- full a player may PRESTIGE: back to the first rank, one prestige up, with
-- everything they have bought.
--
-- Everything here works on a career as it is saved:
--   { xp = in this prestige, total = ever, prestige = 0..10, credits, part =
--     the fraction of a credit still owed, guns = { [class] = true }, camos =
--     { [name] = true }, tag, count = { [what] = times } }
--
-- Plain Lua 5.1 (tools/test_career.lua runs it outside Roblox).

local Career = {}

local MAX = 1e9            -- credits and XP go no further
Career.TAG = 4             -- letters in a clan tag, at most

local settings = nil

-- GlacierModules.Loadouts, for what sort of gun one is: found by itself in
-- the game, given by whoever has it elsewhere.
Career.Loadouts = nil
local function loadouts()
	if Career.Loadouts == nil and script and script.Parent then
		local module = script.Parent:FindFirstChild("Loadouts")
		local ok, got = pcall(require, module)
		Career.Loadouts = ok and type(got) == "table" and got or false
	end
	return Career.Loadouts or nil
end

local function whole(n, least, most)
	n = tonumber(n)
	if not n or n ~= n then return least end
	return math.max(least, math.min(math.floor(n), most))
end

-- Settings to use instead of the game's (a test).
function Career.Use(t) settings = t end

function Career.Settings()
	if settings then return settings end
	local module = script and script.Parent and script.Parent:FindFirstChild("CareerSettings")
	local ok, got = pcall(require, module)
	settings = ok and type(got) == "table" and got or {}
	settings.pay, settings.ranks = settings.pay or {}, settings.ranks or { { "Recruit", 1000 } }
	settings.prices, settings.sorts = settings.prices or {}, settings.sorts or {}
	return settings
end

--=====================================================================
-- RANKS
--=====================================================================

function Career.Ranks() return #Career.Settings().ranks end
function Career.Prestiges() return whole(Career.Settings().prestiges, 0, 99) end

-- XP that fills `rank` in `prestige`.
function Career.Need(prestige, rank)
	local s = Career.Settings()
	local r = s.ranks[rank]
	if not r then return math.huge end
	return math.max(math.floor(r[2] * (1 + (tonumber(s.longer) or 0) * (prestige or 0)) + 0.5), 1)
end

-- XP from nothing to a full last rank.
function Career.Whole(prestige)
	local sum = 0
	for rank = 1, Career.Ranks() do sum = sum + Career.Need(prestige, rank) end
	return sum
end

-- rank, XP into it, XP that fills it; and whether it is the last one, full.
function Career.Rank(xp, prestige)
	xp = whole(xp, 0, MAX)
	local last = Career.Ranks()
	for rank = 1, last do
		local need = Career.Need(prestige, rank)
		if xp < need then return rank, xp, need, false end
		if rank == last then return rank, need, need, true end
		xp = xp - need
	end
end

function Career.RankName(prestige, rank)
	local s = Career.Settings()
	if s.final and rank == Career.Ranks() and prestige == Career.Prestiges() then return s.final end
	local r = s.ranks[rank]
	return r and r[1] or "?"
end

-- With the last rank full, and a prestige left to go to.
function Career.CanPrestige(c)
	local _, _, _, full = Career.Rank(c.xp, c.prestige)
	return full and c.prestige < Career.Prestiges()
end

function Career.Prestige(c)
	if not Career.CanPrestige(c) then return false, "fill the last rank first" end
	c.prestige, c.xp = c.prestige + 1, 0
	c.credits = whole(c.credits + (tonumber(Career.Settings().prestige) or 0), 0, MAX)
	return true
end

--=====================================================================
-- EARNING
--=====================================================================

-- XP outright: the ranks reached by it, each paid for. { rank, ... }
function Career.AddXP(c, amount)
	local before = Career.Rank(c.xp, c.prestige)
	amount = math.floor((tonumber(amount) or 0) + 0.5)
	-- (No further than full: what is over does not wait for the next prestige.)
	c.xp = whole(c.xp + amount, 0, Career.Whole(c.prestige))
	c.total = whole(c.total + math.max(amount, 0), 0, MAX)
	local after = Career.Rank(c.xp, c.prestige)
	local new = {}
	for rank = before + 1, after do
		new[#new + 1] = rank
		c.credits = whole(c.credits + (tonumber(Career.Settings().promotion) or 0), 0, MAX)
	end
	return new
end

-- Credits outright; never below none. Parts of one are kept until they make
-- one. Returns how many whole ones came of it.
function Career.AddCredits(c, amount)
	amount = tonumber(amount) or 0
	if amount ~= amount then return 0 end
	local before = c.credits
	-- (Tenths, so that ten of them make one.)
	local sum = math.floor((c.credits + c.part + amount) * 100 + 0.5) / 100
	c.credits = whole(sum, 0, MAX)
	c.part = sum > 0 and sum < MAX and sum - c.credits or 0
	return c.credits - before
end

-- Paid for `what` (CareerSettings.pay), `times` over. Returns the XP and the
-- credits it came to and the ranks reached, or nil for nothing of the sort.
function Career.Earn(c, what, times, scale)
	local pay = Career.Settings().pay[what]
	times = tonumber(times) or 1
	scale = tonumber(scale) or 1
	if type(pay) ~= "table" or not (times > 0) or not (scale > 0) then return nil end
	if what ~= "objective" then c.count[what] = whole((c.count[what] or 0) + 1, 0, MAX) end
	local xp = math.floor((tonumber(pay.xp) or 0) * times * scale + 0.5)
	local was = c.credits
	Career.AddCredits(c, (tonumber(pay.credits) or 0) * times * scale)
	local new = Career.AddXP(c, xp)
	return xp, c.credits - was, new
end

-- KILLS FOR EACH DEATH, against players and a match's bots, in any mode
-- (CareerServer counts them): `what` is "k" or "d".
function Career.Versus(c, what)
	c.vs[what] = whole(c.vs[what] + 1, 0, MAX)
end
-- As it is shown, "1.25"; "-" for one who has neither. (No deaths: the kills.)
function Career.Ratio(k, d)
	k, d = tonumber(k) or 0, tonumber(d) or 0
	if k <= 0 and d <= 0 then return "-" end
	return string.format("%.2f", k / math.max(d, 1))
end

--=====================================================================
-- PRICES AND WHAT IS OWNED
--=====================================================================

local function price(v)
	v = tonumber(v)
	return v and v == v and whole(v, 0, MAX) or nil
end

-- What a gun costs: its own price, the game's for it, or its sort's. The
-- second value is whether that is the gun's own say.
function Career.GunPrice(class, stats)
	local s = Career.Settings()
	stats = type(stats) == "table" and stats or {}
	local own = price(stats.price)
	if own then return own, true end
	local listed = price(s.prices[class])
	if listed then return listed, false end
	local lower = string.lower(tostring(class))
	for name, v in pairs(s.prices) do
		if string.lower(name) == lower then return price(v) or 0, false end
	end
	local L = loadouts()
	local part = L and L.PartOf(stats)
	-- (What goes in no class is not for sale.)
	if L and not part then return 0, false end
	local sort = (part == "melee" or part == "grenade") and part or L and L.SortOf(stats) or "other"
	return price(s.sorts[sort]) or price(s.sorts.other) or 0, false
end

-- A camo's: nil when it is not for sale (a gun's level unlocks it).
function Career.CamoPrice(def)
	local p = type(def) == "table" and price(def.price) or nil
	return p and p > 0 and p or nil
end

local LISTS = { gun = "guns", camo = "camos" }

-- Whether it is theirs, at `cost`. (What costs nothing is everybody's.)
function Career.Owns(c, kind, name, cost)
	if not cost or cost <= 0 then return true end
	local list = LISTS[kind] and c and c[LISTS[kind]]
	return list ~= nil and list[name] == true
end

function Career.Buy(c, kind, name, cost)
	local list = LISTS[kind] and c[LISTS[kind]]
	if not list or type(name) ~= "string" then return false, "that is not for sale" end
	if Career.Owns(c, kind, name, cost) then return false, "you have it already" end
	if c.credits < cost then return false, ("you need %s more credits"):format(Career.Words(cost - c.credits)) end
	c.credits = c.credits - cost
	list[name] = true
	return true
end

-- 12500 -> "12,500"
function Career.Words(n)
	local s = string.format("%d", math.floor(tonumber(n) or 0))
	local more
	repeat s, more = string.gsub(s, "^(-?%d+)(%d%d%d)", "%1,%2") until more == 0
	return s
end

--=====================================================================
-- THE CLAN TAG
--=====================================================================

local RESERVED = { DEV = true, MOD = true, BOT = true, HOST = true, VIP = true }

-- A tag as it may be worn: up to four letters and digits. "" is none; nil
-- and why when it cannot be.
function Career.Tag(text, developer)
	text = string.gsub(tostring(text or ""), "%s+", "")
	if text == "" then return "" end
	if string.find(text, "[^%w]") then return nil, "letters and numbers only" end
	if #text > Career.TAG then return nil, ("%d letters at most"):format(Career.TAG) end
	if RESERVED[string.upper(text)] and not developer then return nil, "that one is taken" end
	return text
end

--=====================================================================
-- THE SAVE
--=====================================================================

local function names(raw)
	local out, n = {}, 0
	for k, v in pairs(type(raw) == "table" and raw or {}) do
		if type(k) == "string" and #k <= 64 and v == true and n < 1000 then
			out[k] = true
			n = n + 1
		end
	end
	return out
end

-- A career as it may be, whatever was in the save. The same table, put
-- right, so whoever holds it still has it.
function Career.Clean(raw)
	local c = type(raw) == "table" and raw or {}
	local new = c.credits == nil and c.xp == nil
	c.prestige = whole(c.prestige, 0, Career.Prestiges())
	c.xp = whole(c.xp, 0, Career.Whole(c.prestige))
	c.total = whole(c.total, c.xp, MAX)
	c.credits = new and whole(Career.Settings().start, 0, MAX) or whole(c.credits, 0, MAX)
	local part = tonumber(c.part) or 0
	c.part = part >= 0 and part < 1 and part or 0
	c.guns, c.camos = names(c.guns), names(c.camos)
	c.tag = Career.Tag(c.tag, true) or ""
	local count = {}
	for k, v in pairs(type(c.count) == "table" and c.count or {}) do
		if type(k) == "string" and Career.Settings().pay[k] then count[k] = whole(v, 0, MAX) end
	end
	c.count = count
	local vs = type(c.vs) == "table" and c.vs or {}
	c.vs = { k = whole(vs.k, 0, MAX), d = whole(vs.d, 0, MAX) }
	return c
end

-- HOW BIG A RANK UP IT IS (UiSound.Rank), from what they were to what they
-- are, each { rank, prestige }: a prestige, or the last rank there is, "high";
-- an officer's rank, the upper half of them, "medium"; else "low".
function Career.Fanfare(was, now)
	local last = #Career.Settings().ranks
	if now.prestige > was.prestige or now.rank >= last then return "high" end
	return now.rank > math.ceil(last / 2) and "medium" or "low"
end

return Career
