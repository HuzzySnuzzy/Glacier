-- ModuleScript: Medals
-- MEDALS: what they are, when they are won, and the order they cross the
-- screen in (Player/MedalStrip draws them; docs/MEDALS.md).
--
-- A game mode gives one with Glacier.Medal(plr, "double"), or one of its own.
-- Knowing WHEN is here too, for any mode that wants it:
--
--   local kills = Medals.Versus()            a mode where players kill players
--   for _, id in ipairs(kills:Kill(killer, victim, { t = os.clock(), head = true })) do
--       Glacier.Medal(killer, id)
--   end
--
--   local horde = Medals.Horde()             a mode with a horde to kill
--
-- `killer` and `victim` are whatever stands for them: a Player, a bot's own
-- table. Nothing in here is Roblox's: plain Lua 5.1 (tools/test_medals.lua).

local Medals = {}

-- `family`: what it is struck on, and for `chain` ones, that a bigger one
-- takes the place of a smaller still waiting its turn (not an `after` one:
-- that is for each more, on top). `tier`: 1 iron, 2 copper, 3 silver, 4 gold,
-- 5 ice, 6 black ice. `mark`: what stands in for its picture. `xp`: what it
-- pays besides, where a mode does (Multiplayer: docs/CAREER.md). `say`: a few
-- words under its name as it goes by.
-- (In the order they are on the sheets, 36 on each: tools/art/medals.py reads
-- this, so a new one goes at the end.)
Medals.List = {
	-- how it was done
	{ id = "headshot", name = "Headshot", family = "kill", tier = 1, mark = "HS", what = "A kill with a shot to the head" },
	{ id = "longshot", name = "Longshot", family = "kill", tier = 2, mark = "LS", what = "A kill from a long way off" },
	{ id = "melee", name = "Cold Steel", family = "kill", tier = 1, mark = "CS", what = "A kill with a blade" },
	{ id = "thinice", name = "Thin Ice", family = "kill", tier = 2, mark = "TI", what = "A kill with next to no health left" },
	{ id = "blast", name = "Shattered", family = "kill", tier = 1, mark = "BL", what = "A kill with an explosion" },
	-- several, one after another
	{ id = "double", name = "Double Kill", family = "multi", tier = 1, chain = 2, mark = "2", what = "Two kills, one right after the other" },
	{ id = "triple", name = "Triple Kill", family = "multi", tier = 2, chain = 3, mark = "3", what = "Three" },
	{ id = "quad", name = "Quad Kill", family = "multi", tier = 3, chain = 4, mark = "4", what = "Four" },
	{ id = "penta", name = "Penta Kill", family = "multi", tier = 4, chain = 5, mark = "5", what = "Five" },
	{ id = "avalanche", name = "Avalanche", family = "multi", tier = 5, chain = 6, mark = "6+", what = "Six, and every one after that" },
	-- without dying
	{ id = "streak5", name = "Cold Streak", family = "streak", tier = 2, chain = 5, xp = 250, say = "5 kills without dying", mark = "5", what = "Five kills without dying" },
	{ id = "streak10", name = "Blizzard", family = "streak", tier = 3, chain = 10, xp = 500, say = "10 kills without dying", mark = "10", what = "Ten" },
	{ id = "streak15", name = "Whiteout", family = "streak", tier = 4, chain = 15, xp = 750, say = "15 kills without dying", mark = "15", what = "Fifteen" },
	{ id = "streak20", name = "Ice Age", family = "streak", tier = 5, chain = 20, xp = 1000, say = "20 kills without dying", mark = "20", what = "Twenty" },
	-- turns of events
	{ id = "first", name = "First Strike", family = "turn", tier = 3, mark = "1st", what = "The first kill of the match" },
	{ id = "payback", name = "Payback", family = "turn", tier = 1, mark = "PB", what = "You got the one who got you" },
	{ id = "comeback", name = "Comeback", family = "turn", tier = 2, mark = "CB", what = "A kill after three deaths without one" },
	{ id = "meltdown", name = "Meltdown", family = "turn", tier = 3, mark = "MD", what = "You ended somebody's streak of five or more" },
	-- objectives
	{ id = "defender", name = "Defender", family = "goal", tier = 2, mark = "DF", what = "A kill in defence of what your side holds" },
	{ id = "assault", name = "Assault", family = "goal", tier = 2, mark = "AS", what = "You killed one of those holding an objective" },
	{ id = "planted", name = "Bomb Planted", family = "goal", tier = 2, mark = "PL", what = "You planted the bomb" },
	{ id = "defused", name = "Bomb Defused", family = "goal", tier = 3, mark = "DE", what = "You made it safe" },
	{ id = "captured", name = "Captured", family = "goal", tier = 2, mark = "CP", what = "You took an objective" },
	{ id = "clutch", name = "Clutch", family = "goal", tier = 5, mark = "1", what = "The last of your side, against two or more, and you won the round" },
	{ id = "final", name = "Final Kill", family = "goal", tier = 4, mark = "FK", what = "The kill that won the match" },
	{ id = "carrier", name = "Intercepted", family = "goal", tier = 2, mark = "IN", what = "You stopped the one with the bomb" },
	-- against the undead
	{ id = "pileup", name = "Pile-Up", family = "dead", tier = 2, chain = 5, mark = "5", what = "Five of them in one go" },
	{ id = "landslide", name = "Landslide", family = "dead", tier = 3, chain = 10, mark = "10", what = "Ten in one go" },
	{ id = "wipeout", name = "Wipeout", family = "dead", tier = 5, chain = 20, mark = "20", what = "Twenty, and every ten after that" },
	{ id = "lifeline", name = "Lifeline", family = "dead", tier = 2, mark = "LL", what = "You got somebody back up" },
	{ id = "untouched", name = "Untouched", family = "dead", tier = 3, mark = "UN", what = "A whole round without a scratch" },
	{ id = "rounds", name = "Holding Out", family = "dead", tier = 3, mark = "R", what = "Every five rounds you live to see" },
	{ id = "power", name = "Lights On", family = "dead", tier = 1, mark = "ON", what = "You turned the power on" },
	{ id = "last", name = "Last One Down", family = "dead", tier = 1, mark = "1", what = "The last of a round" },
	{ id = "exterminator", name = "Exterminator", family = "dead", tier = 4, mark = "EX", what = "100, 250, 500, 1000 kills in one game" },
	{ id = "sharpshooter", name = "Sharpshooter", family = "dead", tier = 3, mark = "SS", what = "Ten kills in a row, all to the head" },
	-- without dying, the far end of it (the second sheet)
	{ id = "streak25", name = "Absolute Zero", family = "streak", tier = 5, chain = 25, xp = 1000, say = "25 kills without dying", mark = "25", what = "Twenty-five" },
	{ id = "streak30", name = "Nuclear Winter", family = "streak", tier = 6, chain = 30, xp = 1000, say = "30 kills without dying", mark = "30", what = "Thirty" },
	{ id = "streak31", name = "Endless Winter", family = "streak", tier = 6, chain = 31, after = true, xp = 100, say = "Every kill after 30", mark = "30+", what = "Every kill after thirty" },
}

Medals.TIERS = 6

-- A sheet: pictures in a row, how big, and how many in all.
local ACROSS, CELL, SHEET = 6, 170, 36

local byId = {}
for i, def in ipairs(Medals.List) do
	def.cell = i
	byId[def.id] = def
end

function Medals.Get(id) return byId[id] end

-- Where its picture is: x, y, how big, and on which sheet (1, 2...).
function Medals.Cell(def)
	local i = def.cell - 1
	local at = i % SHEET
	return at % ACROSS * CELL, math.floor(at / ACROSS) * CELL, CELL, math.floor(i / SHEET) + 1
end

-- What a mode asks for, made safe to send: one of the above by its id, or its
-- own, { name = "Goal", mark = "G", tier = 3, image = "rbxassetid://...",
-- say = "From behind the line" }.
-- nil for neither.
function Medals.Clean(what)
	if type(what) == "string" then return byId[what] and what or nil end
	if type(what) ~= "table" or type(what.name) ~= "string" or what.name == "" then return nil end
	local tier = math.floor(tonumber(what.tier) or 1)
	return {
		name = what.name:sub(1, 40),
		tier = math.max(1, math.min(tier, Medals.TIERS)),
		mark = type(what.mark) == "string" and what.mark:sub(1, 3) or what.name:sub(1, 1):upper(),
		say = type(what.say) == "string" and what.say ~= "" and what.say:sub(1, 40) or nil,
		image = type(what.image) == "string" and what.image:match("^rbxassetid://%d+$") or nil,
	}
end

-- The biggest of a family's chain that `n` has just reached, or nil.
local function chained(family, n, again)
	local top = nil
	for _, def in ipairs(Medals.List) do
		if def.family == family and def.chain then
			if def.chain == n then return def.id end
			if not top or def.chain > top.chain then top = def end
		end
	end
	return top and n > top.chain and (n - top.chain) % again == 0 and top.id or nil
end

--=====================================================================
-- PLAYERS AGAINST PLAYERS
--=====================================================================

Medals.SOON = 4            -- seconds between kills that are "one after the other"
Medals.LONG = 120          -- studs that are a long way
Medals.LOW = 0.2           -- share of your health that is next to none

local Versus = {}
Versus.__index = Versus

function Medals.Versus()
	return setmetatable({ of = {}, killed = false }, Versus)
end

function Versus:rec(who)
	local r = self.of[who]
	if not r then
		r = { streak = 0, chain = 0, at = -math.huge, deaths = 0, by = nil }
		self.of[who] = r
	end
	return r
end

function Versus:Forget(who)
	self.of[who] = nil
	for _, r in pairs(self.of) do
		if r.by == who then r.by = nil end
	end
end

-- `victim` has died; `killer`, nil for nobody (a fall, their own side). What
-- that has won the killer: ids, the most telling last. `how`, all optional
-- but t: t (seconds, any clock), head, melee, blast, distance (studs), health
-- (the killer's, 0 to 1).
function Versus:Kill(killer, victim, how)
	local won = {}
	local dead = self:rec(victim)
	local streak = dead.streak
	dead.streak, dead.deaths, dead.by = 0, dead.deaths + 1, killer
	if not killer or killer == victim then return won end
	local me = self:rec(killer)
	local function win(id) if id then won[#won + 1] = id end end

	if how.melee then win("melee") elseif how.blast then win("blast") elseif how.head then win("headshot") end
	if not how.melee and not how.blast and (how.distance or 0) >= Medals.LONG then win("longshot") end
	if how.health and how.health > 0 and how.health <= Medals.LOW then win("thinice") end
	if me.by == victim then
		win("payback")
		me.by = nil
	end
	if me.deaths >= 3 then win("comeback") end
	me.deaths = 0
	if streak >= 5 then win("meltdown") end
	if not self.killed then win("first") end
	self.killed = true
	me.chain = how.t - me.at <= Medals.SOON and me.chain + 1 or 1
	me.at = how.t
	win(chained("multi", me.chain, 1))
	me.streak = me.streak + 1
	win(chained("streak", me.streak, 1))
	return won
end

--=====================================================================
-- AGAINST A HORDE
--=====================================================================

Medals.TOGETHER = 1.25     -- seconds between kills that are "in one go"
Medals.MANY = { 100, 250, 500, 1000 }

local Horde = {}
Horde.__index = Horde

function Medals.Horde()
	return setmetatable({ of = {} }, Horde)
end

function Horde:rec(who)
	local r = self.of[who]
	if not r then
		r = { kills = 0, chain = 0, at = -math.huge, heads = 0, from = nil, hurt = false }
		self.of[who] = r
	end
	return r
end

function Horde:Forget(who) self.of[who] = nil end

-- One of them killed: { id, note }, each medal it has won. `how`: t, head.
function Horde:Kill(who, how)
	local won, r = {}, self:rec(who)
	r.kills = r.kills + 1
	r.chain = how.t - r.at <= Medals.TOGETHER and r.chain + 1 or 1
	r.at = how.t
	r.heads = how.head and r.heads + 1 or 0
	local id = chained("dead", r.chain, 10)
	if id then won[#won + 1] = { id = id } end
	if r.heads > 0 and r.heads % 10 == 0 then won[#won + 1] = { id = "sharpshooter", note = r.heads .. " in a row" } end
	for _, n in ipairs(Medals.MANY) do
		if r.kills == n then won[#won + 1] = { id = "exterminator", note = n .. " kills" } end
	end
	return won
end

function Horde:Hurt(who) self:rec(who).hurt = true end

-- A round begins, with these in it.
function Horde:Begin(round, list)
	for _, r in pairs(self.of) do r.from = nil end
	for _, who in ipairs(list) do
		local r = self:rec(who)
		r.from, r.hurt = round, false
	end
end

-- It is over, and they are still up: { id, note }, as Kill.
function Horde:Over(round, who)
	local won, r = {}, self:rec(who)
	if r.from ~= round then return won end
	if round >= 3 and not r.hurt then won[#won + 1] = { id = "untouched", note = "Round " .. round } end
	if round % 5 == 0 then won[#won + 1] = { id = "rounds", note = "Round " .. round } end
	return won
end

--=====================================================================
-- ACROSS THE SCREEN
--=====================================================================

-- One belt of them: each comes in from the right, stands in the middle, and
-- goes out to the left as the next comes in. With more waiting it is quick;
-- the last stands there longer.
Medals.IN, Medals.HOLD, Medals.LAST, Medals.OUT = 0.24, 0.42, 1.9, 0.24
Medals.READ = 0.35         -- more, for one with words to read, when others wait
Medals.WAITING = 6         -- more than this and the least of them are let go

local Strip = {}
Strip.__index = Strip

function Medals.Strip()
	return setmetatable({ waiting = {}, shown = {}, n = 0 }, Strip)
end

-- How much it is worth saying: its tier, then how rare it is.
local function weight(def) return def.tier * 100 + (def.chain or 0) end

-- `def`: one of List, or a cleaned one of a mode's own.
function Strip:Add(def, note)
	self.n = self.n + 1
	for _, w in ipairs(self.waiting) do
		-- The same again: one, that says how many.
		if (w.def == def or w.def.name == def.name) and w.note == note then
			w.times = w.times + 1
			return w
		end
	end
	if def.chain and not def.after then
		-- A triple is a double too: the bigger takes its place.
		for i, w in ipairs(self.waiting) do
			if w.def.chain and w.def.family == def.family and w.def.chain < def.chain then
				w = { def = def, note = note, times = 1, n = self.n }
				self.waiting[i] = w
				return w
			end
		end
	end
	local item = { def = def, note = note, times = 1, n = self.n }
	self.waiting[#self.waiting + 1] = item
	if #self.waiting > Medals.WAITING then
		local least = 1
		for i, w in ipairs(self.waiting) do
			if weight(w.def) < weight(self.waiting[least].def) then least = i end
		end
		table.remove(self.waiting, least)
	end
	return item
end

function Strip:Clear() self.waiting, self.shown = {}, {} end

local function ease(k) return 1 - (1 - k) ^ 3 end

-- `dt` on: what is on the belt now, the newest last, each { def, note, times,
-- n, x, k, fresh }: x is where it is, 1 (the right end) to 0 (the middle) to
-- -1 (the left); k how much of it is there, 0 to 1; fresh, the first time it
-- is asked for.
function Strip:Step(dt)
	local now = self.shown[#self.shown]
	for _, s in ipairs(self.shown) do s.age = s.age + dt end
	local next_ = self.waiting[1]
	if now and not now.leaving then
		local stay = now.age - Medals.IN
		if stay >= Medals.LAST or (next_ and stay >= Medals.HOLD + (now.def.say and Medals.READ or 0)) then now.leaving, now.left = true, now.age end
	end
	if next_ and (not now or now.leaving) then
		table.remove(self.waiting, 1)
		next_.age, next_.seen = 0, false
		self.shown[#self.shown + 1] = next_
	end
	for i = #self.shown, 1, -1 do
		local s = self.shown[i]
		if s.leaving then
			local k = math.min((s.age - s.left) / Medals.OUT, 1)
			s.x, s.k = -(k * k), 1 - k
			if k >= 1 then table.remove(self.shown, i) end
		else
			local k = ease(math.min(s.age / Medals.IN, 1))
			s.x, s.k = 1 - k, k
		end
		s.fresh = not s.seen
		s.seen = true
	end
	return self.shown
end

function Strip:Empty() return #self.shown == 0 and #self.waiting == 0 end

return Medals
