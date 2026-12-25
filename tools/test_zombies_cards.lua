-- tools/test_zombies_cards.lua: what Zombies' cards and its d-pad gear do
-- (Gamemodes/Zombies/Cards, Gear), on stand-ins. Run: lua5.1 tools/test_zombies_cards.lua .
local ROOT = (arg and arg[1] or ".") .. "/src/"
local GM, Z = ROOT .. "ReplicatedStorage/GlacierModules/", ROOT .. "ServerStorage/Packs/Zombies/Gamemodes/Zombies/"
local n, bad = 0, 0
local function check(ok, what)
	n = n + 1
	if not ok then
		bad = bad + 1
		print("FAIL: " .. tostring(what))
	end
end

-- ---- stand-ins -----------------------------------------------------------
local V = {}
V.__index = function(v, k)
	if k == "Magnitude" then return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z) end
	return V[k]
end
local function v3(x, y, z) return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V) end
V.__add = function(a, b) return v3(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V.__sub = function(a, b) return v3(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V.__mul = function(a, b) return type(b) == "number" and v3(a.X * b, a.Y * b, a.Z * b) or v3(a.X * b.X, a.Y * b.Y, a.Z * b.Z) end
Vector3 = { new = v3 }
local cf = setmetatable({}, { __mul = function(a) return a end })
CFrame = { new = function() return cf end, lookAt = function() return cf end }
Color3 = { new = function(...) return { ... } end, fromRGB = function(...) return { ... } end }
local anyEnum = setmetatable({}, { __index = function(_, k) return setmetatable({ Name = k }, { __index = function(_, j) return k .. "." .. j end }) end })
Enum = anyEnum
Instance = { new = function(class) return { ClassName = class, Destroy = function(self) self.gone = true self.Parent = nil end } end }
function warn(...) bad = bad + 1 print("WARN", ...) end
table.find = table.find or function(t, x) for i, y in ipairs(t) do if y == x then return i end end end

local cv = { sv_zombies_cards = 1 }
local mods = {}
local function wait(self, name) return { path = name, WaitForChild = wait } end
local RS = { WaitForChild = wait }
game = { GetService = function() return RS end }
local real = require
function require(m)
	if m.path == "Config" then return { Get = function(k) return cv[k] end } end
	mods[m.path] = mods[m.path] or dofile(GM .. m.path .. ".luau")
	return mods[m.path]
end
local Cards = require({ path = "Cards" })
Cards.Use(require({ path = "CardSettings" }))
local Deck, Gear = dofile(Z .. "Cards.luau"), dofile(Z .. "Gear.luau")

-- A game with everything in it.
local function world()
	local w = { now = 100, points = {}, events = {}, mods = {}, body = {}, stun = {}, later = {}, given = {}, denied = {},
		zeds = {}, left = {}, power = {}, up = true, refilled = {}, nades = {}, sounds = {}, burnt = {}, blasts = {}, slots = {} }
	local function player(name)
		local p = { Name = name, DisplayName = name, Parent = {}, attrs = {}, at = v3(0, 0, 0), stands = true, down = false }
		function p:SetAttribute(k, v) self.attrs[k] = v end
		function p:GetAttribute(k) return self.attrs[k] end
		return p
	end
	w.a, w.b = player("Ann"), player("Bo")
	w.all = { w.a, w.b }
	w.deck = { [w.a] = { "LooseChange", "Tailwind", "GlassJaw", "Helium", "Haggle" }, [w.b] = { "SpareRounds", "SpareRounds", "KeenEye", "NotToday", "Sunrise" } }
	w.perks = { [w.a] = { "ironhide", "fleetfoot" }, [w.b] = {} }
	function w.zed(x, z)
		local m = { Parent = {}, attrs = { Health = 100 }, at = v3(x, 0, z) }
		function m:GetAttribute(k) return self.attrs[k] end
		table.insert(w.zeds, m)
		return m
	end
	local shield = { hp = {} }
	function shield:Whole(p) return self.hp[p] == 1 end
	function shield:Mend(p) if self.hp[p] then self.hp[p] = 1 return true end return false end
	function shield:Give(p) self.hp[p] = 1 return true end
	w.shield = shield
	w.pu = { apply = function(_, id, who) table.insert(w.power, id .. ":" .. who) end }
	local G = {
		AddDamageGuard = function(fn) w.guard = fn return function() w.guard = nil end end,
		SetModifier = function(p, source, key, value) w.mods[p] = w.mods[p] or {} w.mods[p][source .. "." .. key] = value end,
		SetBodyFun = function(what, value) if what then w.body[what] = value else w.body = {} end end,
		StunNPC = function(m, s) w.stun[m] = s end,
		DealCards = function(p) local out = {} for i, id in ipairs(w.deck[p]) do out[i] = id end return out end,
		PullCard = function(_, hand) local id = table.remove(hand, 1) table.insert(hand, id) return id end,
		BurnCard = function(p, id) table.insert(w.burnt, p.Name .. ":" .. id) end,
		GiveCard = function(p, id) table.insert(w.given, p.Name .. ":" .. id) return true end,
		AwardCards = function(_, rounds) return rounds >= 5 and { "ColdSnap" } or {} end,
		CardMission = function(_, what, k) w.did = w.did or {} w.did[what] = math.max(w.did[what] or 0, k or 1) return what == "egg" and { "Featherweight" } or {} end,
		HeldClass = function(p) return p.held end,
		ActiveSlot = function(p) return p.slot or 0 end,
		GetSlot = function(p, i) return w.slots[p] and w.slots[p][i] end,
		ClearSlot = function(p, i) w.slots[p][i] = nil end,
		GiveWeapon = function(p, class, _, i) w.slots[p][i] = { class = class, ammo = 99, reserve = 99 } return true end,
		SetActiveSlot = function(p, i) p.slot = i end, PushInventory = function() end,
		DeriveWeapon = function(base, class, changes) local st = {} for k, v in pairs(w.stats[base]) do st[k] = v end for k, v in pairs(changes.set) do st[k] = v end st.derivedFrom = base w.stats[class] = st return class end,
		Explode = function(at, o) table.insert(w.blasts, { at = at, o = o }) end,
	}
	w.stats = { ak47 = {}, Arc = { alt = { name = "Storm", set = { fireRate = 1 } } } }
	w.env = {
		G = G, now = function() return w.now end, shield = shield,
		ItemRegistry = { Class = function(c) return w.stats[c] and c end, Stats = function(c) return w.stats[c] end },
		playing = function() return w.playing ~= false end, round = function() return 10 end,
		standing = function(p) return p.stands end, isDown = function(p) return p.down end,
		joined = function() return w.all end, isGun = function(c) return w.stats[c] ~= nil end,
		earn = function(p, k, why) w.points[p] = (w.points[p] or 0) + k w.why = why end,
		refill = function(p, c) w.refilled[p] = c end, grenades = function(p, over) w.nades[p] = over end,
		positionOf = function(p) return p.at end, facing = function() return v3(0, 0, -1) end, floor = function(at) return at end,
		folder = function() return {} end, sound = function(k) table.insert(w.sounds, k) end,
		event = function(p, ...) table.insert(w.events, { p, ... }) end, eventAll = function(...) table.insert(w.events, { "all", ... }) end,
		note = function() end, deny = function(p, why) table.insert(w.denied, why) w.last = why end,
		spend = function(p, cost) if (w.points[p] or 0) < cost then return false end w.points[p] = w.points[p] - cost return true end,
		delay = function(s, fn) table.insert(w.later, { at = w.now + s, fn = fn }) end,
		zombies = function() return w.zeds end, zombieAt = function(m) return m.at end,
		powerups = function() return w.pu end, hasWindows = function() return w.windows ~= false end, boardAll = function() w.boarded = true end,
		perksLeft = function(p) local out = {} for i, id in ipairs(w.perks[p]) do out[i] = id end return out end,
		givePerks = function(p, list) for _, id in ipairs(list) do table.remove(w.perks[p], table.find(w.perks[p], id)) end w.gave = #list end,
		upgradeHeld = function(p, dry) if not p.held then return false, "Hold the gun you want upgraded" end if not dry then w.upgraded = p.held end return true end,
		allUp = function() return w.up end, raiseAll = function() w.up = true w.raised = true end,
		quest = function() return w.quest end,
	}
	function w.run(s)
		local stop = w.now + s
		while w.now < stop do
			w.now = w.now + 0.1
			for i = #w.later, 1, -1 do
				if w.later[i].at <= w.now then table.remove(w.later, i).fn() end
			end
			if w.cards then w.cards:Step() end
			if w.gear then w.gear:Step() end
		end
	end
	function w.saw(p, what, id)
		for _, e in ipairs(w.events) do if e[1] == p and e[2] == what and (id == nil or e[3] == id) then return e end end
		return nil
	end
	w.cards = Deck.new(w.env)
	return w
end

-- ---- every card does what it does ------------------------------------------
for _, id in ipairs(Cards.All()) do
	local card = Cards.Get(id)
	check(type(Deck.DO[card.id]) == "function", card.id .. " does something")
	local w = world()
	local p, c = w.a, w.cards
	p.held, p.slot = "ak47", 1
	w.zed(5, 5) w.zed(10, 0)
	w.up = card.id ~= "Sunrise"
	w.deck[p] = { card.id }
	c:Deal(p)
	check(p.attrs.ZombieCards == card.id, card.id .. " in hand")
	check(c:Pull(p) == true, card.id .. " pulled: " .. tostring(w.last))
	check(w.burnt[1] == "Ann:" .. card.id, card.id .. " seen burning")
	check(not c:Pull(p), "not two at once")
	check(#w.events == 0, card.id .. " does nothing until it has burnt")
	w.run(1.3)
	local e = w.saw(Cards.Earned(card.id) and "all" or p, "card", card.id)
	check(e ~= nil and #w.given == 0, card.id .. " landed: " .. tostring(w.last))
	check(e and e[4] == card.seconds, card.id .. " says how long")
	if card.seconds and not Cards.Earned(card.id) then
		check(c:Has(p, card.id), card.id .. " is on")
		w.run(card.seconds + 0.5)
		check(not c:Has(p, card.id) and w.saw(p, "card_end", card.id), card.id .. " ends")
		for key, value in pairs(w.mods[p] or {}) do check(value == nil, card.id .. " leaves " .. key) end
	elseif Cards.Earned(card.id) then
		local what = Deck.FUN[card.id][1]
		check(w.body[what] ~= nil, card.id .. " turns on " .. what)
		check(c:Left(p) == 1, "an Exotic is not one of the round's")
		w.run(0.6)
		check(not c:Pull(p) and w.last:find("still going"), card.id .. " not twice over")
		w.run(card.seconds + 1)
		check(w.body[what] == nil, card.id .. " ends")
	end
	if not Cards.Earned(card.id) then check(c:Left(p) == 0, card.id .. " is the round's one") end
end

-- ---- what some of them come to ---------------------------------------------
local function play(id, setup, held)
	local w = world()
	w.a.held = held == nil and "ak47" or held or nil
	w.deck[w.a] = { id }
	if setup then setup(w) end
	w.cards:Deal(w.a)
	local ok = w.cards:Pull(w.a)
	w.run(1.3)
	return w, w.cards, w.a, ok
end
do
	local w, c, p = play("LooseChange")
	check(w.points[p] == 500 and w.why == "card", "500 points, not doubled")
	w, c, p = play("SpareRounds")
	check(w.refilled[p] == "ak47", "the gun in hand")
	w, c, p = play("SpareRounds", nil, false)
	check(#w.burnt == 0 and w.last == "Hold the gun it is for", "kept with none in hand")
	w, c, p = play("SpareRounds", function(x) x.env.delay = function(s, fn) x.a.held = nil table.insert(x.later, { at = x.now + s, fn = fn }) end end)
	check(c:Left(p) == 1 and p.attrs.ZombieCards == "SpareRounds", "put away as it burnt: the card is back, uncounted")
	w, c, p = play("ThickCoat")
	check(w.guard({}, 50, {}, p) == 25 and w.guard({}, 50, {}, w.b) == nil and w.guard({}, 50, {}, nil) == nil, "half, for them alone")
	w, c, p = play("Tailwind")
	check(w.mods[p]["card_Tailwind.MoveScale"] == 1.2, "a fifth faster")
	w, c, p = play("BoardedIn", function(x) x.windows = false end)
	check(#w.burnt == 0, "no windows, kept")
	w, c, p = play("KeenEye")
	c:OnKill(p, true, false)
	c:OnKill(p, false, false)
	c:OnKill(w.b, true, false)
	check(w.points[p] == 100 and w.points[w.b] == nil, "a hundred a head, theirs")
	check(w.did.headshot == 1 and not w.did.melee, "and a mission's count")
	c:OnKill(p, true, true)
	check(w.did.melee == 1, "with a knife: that one's")
	w, c, p = play("Haggle")
	check(c:Cost(p, 950) == 480 and c:Cost(w.b, 950) == 950 and c:Cost(p, 0) == 0, "half, in whole tens")
	check(not c:Bought(p, 0) and c:Bought(p, 950) and c:Cost(p, 950) == 950, "once")
	c:Refunded(p)
	check(c:Cost(p, 500) == 250, "and back with their points")
	w, c, p = play("ColdSnap", function(x) x.near = x.zed(20, 0) x.far = x.zed(60, 0) end)
	check(w.stun[w.near] == 8 and not w.stun[w.far] and c.ice[w.near], "the near ones only")
	local glow = c.ice[w.near].glow
	w.run(9)
	check(glow.gone and not c.ice[w.near], "and thawed")
	w, c, p = play("ColdSnap")
	check(#w.burnt == 0, "none near, kept")
	w, c, p = play("LongNight")
	check(c:TakeLonger() == 25 and c:TakeLonger() == 0, "25 seconds, once")
	w, c, p = play("GlassJaw")
	check(w.power[1] == "onehit:Ann", "a power-up of theirs")
	w, c, p = play("GlassJaw", function(x) x.pu = nil end)
	check(#w.burnt == 0, "no power-ups on this map, kept")
	w, c, p = play("Bulwark")
	check(w.shield.hp[p] == 1, "a shield")
	w, c, p = play("Bulwark", function(x) x.shield.hp[x.a] = 0.2 end)
	check(w.shield.hp[p] == 1, "or theirs whole")
	w, c, p = play("Bulwark", function(x) x.shield.hp[x.a] = 1 end)
	check(#w.burnt == 0, "whole already, kept")
	w, c, p = play("OnTheHouse")
	check(w.gave == 1 and #w.perks[p] == 1, "a perk they had not")
	w, c, p = play("TheWorks")
	check(w.gave == 2 and #w.perks[p] == 0, "every one")
	w, c, p = play("TheWorks", function(x) x.perks[x.a] = {} end)
	check(#w.burnt == 0, "none left, kept")
	w, c, p = play("ColdForge")
	check(w.upgraded == "ak47", "upgraded in their hands")
	w, c, p = play("NotToday")
	check(c:WentDown(p) and not c:WentDown(p) and not c:WentDown(w.b), "up again, once")
	w, c, p = play("DeadOfWinter", function(x) x.zed(300, 300) end)
	local late = w.zed(200, 0)
	w.run(0.3)
	check(w.stun[late] and w.stun[late] > 15 and w.stun[late] < 20, "those that come later too, for what is left")
	w, c, p = play("Sunrise", function(x) x.up, x.a.stands, x.a.down = false, false, true end)
	check(w.raised, "pulled lying down")
	w, c, p = play("LooseChange", function(x) x.a.stands, x.a.down = false, true end)
	check(#w.burnt == 0 and w.last == "Not from down there", "the others are not")
	w, c, p = play("LooseChange", function(x) x.playing = false end)
	check(#w.burnt == 0, "nor with no game on")
end

-- ---- the hand, the limit, the end of things ----------------------------------
do
	local w = world()
	local c, p, q = w.cards, w.a, w.b
	c:Deal(p)
	check(p.attrs.ZombieCards == "LooseChange,Tailwind,GlassJaw,Helium,Haggle" and p.attrs.ZombieCardsLeft == 1, "dealt")
	c:Turn(p)
	check(p.attrs.ZombieCards == "Tailwind,GlassJaw,Helium,Haggle,LooseChange", "turned")
	c:Deal(p)
	check(p.attrs.ZombieCards == "Tailwind,GlassJaw,Helium,Haggle,LooseChange", "a new life leaves them as they lie")
	c:Pull(p) w.run(2)
	check(p.attrs.ZombieCardsLeft == 0 and not c:Pull(p) and w.last == "One card a round", "one a round")
	c:Turn(p)
	check(c:Pull(p), "but an Exotic") w.run(2)
	c:NewRound()
	check(p.attrs.ZombieCardsLeft == 1 and w.did.round == 1, "another each round")
	c:RoundOver() c:RoundOver() c:NewRound()
	check(w.did.round == 3, "the round they are on, by playing")
	cv.sv_zombies_cards = -1
	c:NewRound()
	check(c:Left(p) == -1 and c:Pull(p), "any number") w.run(2)
	check(c:Pull(p), "and another") w.run(2)
	cv.sv_zombies_cards = 0
	check(not c:Pull(p) and w.last == "No cards in this game", "none at all")
	cv.sv_zombies_cards = 1
	-- out: what was on is off
	c:NewRound()
	w.deck[p] = { "Tailwind" } c:Deal(p)
	c:Out(p) w.run(0.2)
	check(not c:Has(p, "Tailwind") and w.mods[p]["card_Tailwind.MoveScale"] == nil, "out: over")
	-- burning as the game ends: nothing comes of it in the next
	w.deck[p] = { "LooseChange" } c:Deal(p)
	local had = w.points[p]
	check(c:Pull(p), "pulled")
	for _ = 1, 5 do c:RoundOver() end
	c:Award()
	check(w.saw(p, "cards", "ColdSnap") and w.saw(q, "cards", "ColdSnap"), "cards for the rounds they got through")
	c:Reset() w.run(2)
	check(w.points[p] == had and next(c.lasted) == nil and p.attrs.ZombieCards == "LooseChange", "a new game, a new hand")
	c:Did(p, "egg")
	check(w.saw(p, "exotic", "Featherweight"), "the easter egg's Exotic")
	-- a card that breaks costs nobody one
	local was, quiet = Deck.DO.GlassJaw, warn
	Deck.DO.GlassJaw = function() error("no") end
	warn = function() end
	w.deck[p] = { "GlassJaw" } c:NewRound() c:Deal(p) c:Pull(p) w.run(1.3)
	warn, Deck.DO.GlassJaw = quiet, was
	check(w.given[1] == "Ann:GlassJaw" and c:Left(p) == 1, "given back")
	c:Forget(q)
	check(q.attrs.ZombieCards == nil, "gone")
	c:Stop()
	check(w.guard == nil and next(w.body) == nil and p.attrs.ZombieCards == nil, "all of it off")
end

-- ---- trip mines, the other way of firing, the quest item ----------------------
do
	local w = world()
	local p, g = w.a, Gear.new(w.env)
	w.gear = g
	check(Gear.IsMines("TripMines") and Gear.IsMines("trip mines") and Gear.IsMines("Trip_Mines") and not Gear.IsMines("ak47"), "what they are called")
	check(not g:OnWallBuy(p, { weapon = "ak47", cost = 1 }), "a gun is not mines")
	check(not g:Use(p) and w.last:find("No special equipment"), "none bought")
	w.points[p] = 1600
	local wb = { weapon = "TripMines", cost = 1000, ammoCost = 500 }
	check(g:OnWallBuy(p, wb) and p.attrs.ZombieMines == 2 and w.points[p] == 600, "bought")
	check(g:OnWallBuy(p, wb) and w.points[p] == 600, "all they can carry")
	w.run(1)
	check(g:Use(p) and p.attrs.ZombieMines == 1 and #g.down == 1, "one set down")
	local z = w.zed(0, -8)
	w.run(0.5)
	check(#w.blasts == 0, "not live at once")
	w.run(1)
	check(#w.blasts == 1 and #g.down == 0 and g.down[1] == nil, "through its line: off")
	local o = w.blasts[1].o
	check(o.attacker == p and o.selfDamage == 0 and o.teamDamage == 0 and o.damage == 2500 and o.cause == "mine", "theirs, and no player's harm")
	z.attrs.Health = 0
	g:Use(p) w.run(2)
	check(#w.blasts == 1 and #g.down == 1, "a body sets nothing off")
	z.attrs.Health, z.at = 100, v3(6, 0, -5)
	w.run(0.5)
	check(#w.blasts == 1, "nor one that passes by")
	check(not g:Use(p) and w.last:find("No mines left"), "none left")
	check(g:OnWallBuy(p, wb) and w.points[p] == 100 and p.attrs.ZombieMines == 2, "more, for less")
	g:Use(p) g:NewRound()
	check(p.attrs.ZombieMines == 2 and not w.b.attrs.ZombieMines, "filled up each round, for those who have them")
	z.at = v3(100, 0, 100)
	for _ = 1, 8 do w.run(0.5) g:Use(p) g:NewRound() end
	check(#g.down == Gear.MINES.out, "no more than " .. Gear.MINES.out .. " out")
	g:Out(p)
	check(p.attrs.ZombieMines == nil and #g.down > 0, "out: gone from their hands, not the floor")
	g:Reset()
	check(#g.down == 0, "a new game")
	-- the other way of firing
	w.slots[p], p.slot = { [1] = { class = "Arc", ammo = 3, reserve = 20 } }, 1
	w.run(1)
	check(g:Use(p) and w.slots[p][1].class == "Arc_Alt" and w.slots[p][1].ammo == 3 and w.slots[p][1].reserve == 20, "over to it, as it was loaded")
	check(w.stats.Arc_Alt.altOf == "Arc" and w.stats.Arc_Alt.fireRate == 1, "with its own numbers")
	w.run(1)
	check(g:Use(p) and w.slots[p][1].class == "Arc", "and back")
	check(not g:Plain(p) and w.slots[p][1].class == "Arc", "plain already")
	w.run(1) g:Use(p)
	check(g:Plain(p) and w.slots[p][1].class == "Arc", "made plain for the Upgrader")
	-- the quest item
	check(not g:Item(p) and w.last:find("not carrying"), "nothing carried")
	w.quest = { items = { [p] = "Fuse" }, PlaceFor = function(_, _, _, reach) return w.nearIt and reach > 5 and { inst = "socket" } or nil end, OnUsed = function(_, _, i) w.used = i return true end }
	g:Item(p)
	check(w.saw(p, "note", "Fuse: use it where it goes"), "told what it is")
	w.nearIt = true
	check(g:Item(p) and w.used == "socket", "in it goes")
	p.stands = false
	w.run(1)
	check(not g:Use(p) and not g:Item(p), "not lying down")
end

print(("%d checks, %d failed"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
