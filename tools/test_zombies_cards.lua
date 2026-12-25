-- tools/test_zombies_cards.lua: what Zombies' cards do, the machines that give
-- them, and its d-pad gear (Gamemodes/Zombies/Cards, CardMachine, Gear), on
-- stand-ins. Run: lua5.1 tools/test_zombies_cards.lua .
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

local cv = { sv_zombies_cards = -1, sv_zombies_card_cost = 1250, sv_zombies_card_step = 1250, sv_zombies_card_time = 10, sv_cards = true }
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
local Deck, Gear, Machine = dofile(Z .. "Cards.luau"), dofile(Z .. "Gear.luau"), dofile(Z .. "CardMachine.luau")

-- A game with everything in it.
local function world()
	local w = { now = 100, points = {}, events = {}, mods = {}, body = {}, stun = {}, later = {}, given = {}, denied = {},
		zeds = {}, left = {}, power = {}, up = true, refilled = {}, nades = {}, sounds = {}, burnt = {}, blasts = {}, slots = {}, used = {} }
	local function player(name)
		local p = { Name = name, DisplayName = name, UserId = #name, Parent = {}, attrs = {}, at = v3(0, 0, 0), stands = true, down = false }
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
		PullCard = function(p, id)
			local i = table.find(w.deck[p], id)
			if not i then return false end
			table.insert(w.used, p.Name .. ":" .. id)
			if Cards.Counted(id) then table.remove(w.deck[p], i) end
			return true
		end,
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
		spend = function(p, full)
			local cost = w.cards:Cost(p, full)
			if (w.points[p] or 0) < cost then return false end
			w.points[p] = w.points[p] - cost
			w.cards:Bought(p, full)
			return true
		end,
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
	-- A card in their hand, as from a machine.
	function w.give(p, id)
		w.deck[p] = { id }
		w.cards:In(p)
		check(w.cards:Take(p, id), id .. " taken")
	end
	-- `n` card machines.
	function w.machines(count)
		local list = {}
		for i = 1, count do
			local inst = { Position = v3(i * 50, 0, 0), attrs = {} }
			function inst:SetAttribute(k, v) self.attrs[k] = v end
			function inst:GetAttribute(k) return self.attrs[k] end
			function inst:IsA(c) return c == "BasePart" end
			function inst:IsDescendantOf() return false end
			list[i] = inst
		end
		w.env.tagged = function(_, tag) return tag == "ZombieCardMachine" and list or {} end
		w.env.useable = function(inst, verb, label, on, hold) inst.attrs.UseVerb, inst.attrs.UseLabel, inst.attrs.UseEnabled, inst.attrs.UseHold = verb, label, on, hold end
		w.env.shared = function() return w.now + 1000 end
		w.cards.machines = Machine.new({}, w.env, w.cards)
		return list, w.cards.machines
	end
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
	w.give(p, card.id)
	check(p.attrs.ZombieCard == card.id, card.id .. " in hand")
	check(c:Burn(p) == true and p.attrs.ZombieCard == nil, card.id .. " burnt: " .. tostring(w.last))
	check(w.burnt[1] == "Ann:" .. card.id, card.id .. " seen burning")
	check(not c:Burn(p) and not c:Take(p, card.id), "not two at once")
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
		w.run(0.6)
		w.give(p, card.id)
		check(not c:Burn(p) and w.last:find("still going") and p.attrs.ZombieCard == card.id, card.id .. " not twice over, and kept")
		w.run(card.seconds + 1)
		check(w.body[what] == nil, card.id .. " ends")
	end
end

-- ---- what some of them come to ---------------------------------------------
local function play(id, setup, held)
	local w = world()
	w.a.held = held == nil and "ak47" or held or nil
	w.give(w.a, id)
	if setup then setup(w) end
	local ok = w.cards:Burn(w.a)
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
	check(p.attrs.ZombieCard == "SpareRounds" and #w.given == 0, "put away as it burnt: the card is back in hand")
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
	check(w.raised, "burnt lying down")
	w, c, p = play("LooseChange", function(x) x.a.stands, x.a.down = false, true end)
	check(#w.burnt == 0 and w.last == "Not from down there", "the others are not")
	w, c, p = play("LooseChange", function(x) x.playing = false end)
	check(#w.burnt == 0, "nor with no game on")
end

-- ---- the machines, the hand, the end of things ----------------------------------
do
	local w = world()
	local c, p, q = w.cards, w.a, w.b
	local list, ms = w.machines(2)
	local a, b = list[1], list[2]
	w.points[p], w.points[q] = 5000, 0
	c:In(p) c:In(q)
	check(ms:Any() and a.attrs.CardState == "idle" and a.attrs.UseEnabled and a.attrs.UseVerb == "Pull" and a.attrs.UseLabelFrom == "ZombieCardPull", "ready")
	check(p.attrs.ZombieCard == nil and p.attrs.ZombieCardPrice == 0 and p.attrs.ZombieCardPull == "a card -- free", "in with none, the first one free")
	check(not c:Burn(p) and w.last:find("a card machine has one"), "none to burn")
	check(ms:OnUsed(p, a) and a.attrs.CardState == "drawing" and not a.attrs.UseEnabled and a.attrs.CardId == nil, "pulled")
	check(w.points[p] == 5000 and p.attrs.ZombieCardPrice == 1250 and p.attrs.ZombieCardPull == "a card -- 1250", "for nothing; the next is 1250")
	ms:OnUsed(p, a) check(w.last == "Wait for it", "not out yet")
	ms:OnUsed(q, a) check(w.last == "That one isn't yours", "nor another's to touch")
	ms:OnUsed(p, b) check(w.last:find("other machine") and b.attrs.CardState == "idle", "one at a time each")
	check(ms:OnUsed(q, b) and b.attrs.CardState == "drawing", "but another's machine is theirs") 
	w.run(1.6)
	local id = a.attrs.CardId
	check(a.attrs.CardState == "offer" and table.find(w.deck[p], id) and a.attrs.CardBy == p.UserId and a.attrs.UseOnlyFor == p.UserId and a.attrs.CardOffer == 10, "one of their class's, for them")
	check(a.attrs.UseVerb == "Take" and a.attrs.UseLabel == Cards.Get(id).name and a.attrs.UseLabelFrom == nil and a.attrs.UseEnabled, "and says which")
	check(p.attrs.ZombieCard == nil and #w.used == 0, "not theirs till they take it")
	-- left there: the machine has it back, and so have they
	w.run(9) check(a.attrs.CardState == "offer", "ten seconds of it")
	w.run(1.5)
	check(a.attrs.CardState == "idle" and a.attrs.CardBy == nil and a.attrs.UseOnlyFor == nil and a.attrs.CardId == nil and #w.used == 0 and #w.deck[p] == 5, "taken back, and none used")
	check(w.saw(p, "note") and w.saw(p, "note")[3]:find("not used up"), "and told")
	check(p.attrs.ZombieCard == nil and p.attrs.ZombieCardPrice == 1250, "the pull is had")
	-- the second, paid, taken
	ms:OnUsed(p, a) w.run(1.6)
	local second = a.attrs.CardId
	check(w.points[p] == 3750 and second ~= id, "1250 for another card")
	ms:OnUsed(p, a)
	check(p.attrs.ZombieCard == second and w.used[1] == "Ann:" .. second and a.attrs.CardState == "idle" and a.attrs.CardBy == p.UserId, "in their hand, used up now")
	check(p.attrs.ZombieCardPrice == 2500, "and the next dearer: " .. p.attrs.ZombieCardPrice)
	-- another takes its place
	ms:OnUsed(p, a) w.run(1.6)
	local third = a.attrs.CardId
	check(w.points[p] == 1250 and third ~= second and third ~= id and a.attrs.UseLabel == Cards.Get(third).name .. " in place of " .. Cards.Get(second).name, a.attrs.UseLabel)
	ms:OnUsed(p, a)
	check(p.attrs.ZombieCard == third and #w.used == 2 and p.attrs.ZombieCardPrice == 3750, "one card, never two")
	ms:OnUsed(p, a)
	check(a.attrs.CardState == "idle" and w.points[p] == 1250 and p.attrs.ZombieCardPrice == 3750, "too dear: nothing pulled")
	-- a new round
	c:NewRound()
	check(p.attrs.ZombieCardPrice == 0 and p.attrs.ZombieCard == third and w.did.round == 1, "free again, the card still in hand")
	c:RoundOver() c:RoundOver() c:NewRound()
	check(w.did.round == 3, "the round they are on, by playing")
	-- Haggle: half of what it costs, and nothing of a free one
	c.half[p] = true c:publish(p)
	ms:OnUsed(p, a)
	check(c.half[p] and p.attrs.ZombieCardPrice == 630, "a free pull is no buy; the next is half: " .. p.attrs.ZombieCardPrice)
	w.run(12)
	w.points[p] = 700 ms:OnUsed(p, a)
	check(w.points[p] == 70 and not c.half[p] and p.attrs.ZombieCardPrice == 2500, "paid at half, and full price after: " .. w.points[p])
	w.run(12)
	-- gone with a card in it
	c:NewRound() ms:OnUsed(p, a) w.run(1.6)
	p.Parent = nil w.run(0.2)
	check(a.attrs.CardState == "idle" and a.attrs.UseEnabled, "left: free for the next")
	p.Parent = {}
	-- the last of one melted while it stood there
	c:NewRound() ms:OnUsed(p, a) w.run(1.6)
	local had = w.deck[p]
	w.deck[p] = {}
	ms:OnUsed(p, a)
	check(w.last == "You have none of it left" and a.attrs.CardState == "idle" and p.attrs.ZombieCard == third, "no more of it: the one in hand stays")
	-- a class of one, and it is in their hand; and of none
	w.deck[p] = { third } c:NewRound() ms:OnUsed(p, a)
	check(w.last:find("the only card you have") and p.attrs.ZombieCardPrice == 0, "nothing else to draw, nothing paid")
	w.deck[p] = {} ms:OnUsed(p, a)
	check(w.last:find("put five on your class") and p.attrs.ZombieCardPrice == 0, "a class with none")
	-- the rule
	w.deck[p] = { "LooseChange", "Tailwind" }
	cv.sv_zombies_cards = 1
	c:NewRound() ms:OnUsed(p, a) w.run(12)
	check(p.attrs.ZombieCardPrice == -1 and p.attrs.ZombieCardPull:find("no more this round"), "one a round, if that is the rule")
	ms:OnUsed(p, a) check(w.last:find("this round") and a.attrs.CardState == "idle", "and no more")
	cv.sv_zombies_cards = 0
	w.run(0.2) check(a.attrs.UseEnabled == false, "off")
	cv.sv_zombies_cards = -1 cv.sv_zombies_card_cost, cv.sv_zombies_card_step = 500, 100
	c:NewRound() ms:OnUsed(p, a) check(p.attrs.ZombieCardPrice == 500, "a price of the host's") w.run(12)
	w.points[p] = 500 ms:OnUsed(p, a) check(p.attrs.ZombieCardPrice == 600, "and step") w.run(12)
	cv.sv_zombies_card_cost, cv.sv_zombies_card_step = 1250, 1250
	w.playing = false c:NewRound() ms:OnUsed(p, a) check(w.last == "Not now" and a.attrs.CardState == "idle", "with no game on, nothing") w.playing = nil
	-- burning as they take another: one at a time
	w.give(p, "LooseChange") c:NewRound()
	w.deck[p] = { "Tailwind" } ms:OnUsed(p, a) w.run(1.6)
	c:Burn(p) ms:OnUsed(p, a)
	check(w.last == "One at a time" and a.attrs.CardState == "offer", "the hand is busy, the card waits")
	w.run(2) ms:OnUsed(p, a) check(p.attrs.ZombieCard == "Tailwind", "and then taken")
	-- out: what was on is off, and the card is gone; whoever goes down keeps it
	c:Out(p) check(p.attrs.ZombieCard == "Tailwind", "up again with it (Second Wind)")
	c:Burn(p) w.run(2) check(c:Has(p, "Tailwind"), "on")
	w.give(p, "ThickCoat")
	c:Out(p) c:Lose(p) w.run(0.2)
	check(not c:Has(p, "Tailwind") and w.mods[p]["card_Tailwind.MoveScale"] == nil and p.attrs.ZombieCard == nil, "out: over, and empty-handed")
	-- burning as the game ends: nothing comes of it in the next
	w.run(2) w.give(p, "LooseChange")
	local points = w.points[p]
	check(c:Burn(p), "burnt")
	for _ = 1, 5 do c:RoundOver() end
	c:Award()
	check(w.saw(p, "cards", "ColdSnap") and w.saw(q, "cards", "ColdSnap"), "cards for the rounds they got through")
	w.deck[q] = { "KeenEye" } c:Take(q, "KeenEye") c:NewRound() ms:OnUsed(p, a)
	c:Reset() w.run(2)
	check(w.points[p] == points and next(c.lasted) == nil and q.attrs.ZombieCard == nil and q.attrs.ZombieCardPrice == 0 and a.attrs.CardState == "idle", "a new game, empty hands, empty machines")
	c:Did(p, "egg")
	check(w.saw(p, "exotic", "Featherweight"), "the easter egg's Exotic")
	-- a card that breaks costs nobody one
	local was, quiet = Deck.DO.GlassJaw, warn
	Deck.DO.GlassJaw = function() error("no") end
	warn = function() end
	w.give(p, "GlassJaw") c:Burn(p) w.run(1.3)
	warn, Deck.DO.GlassJaw = quiet, was
	check(p.attrs.ZombieCard == "GlassJaw", "back in hand")
	c:Forget(q)
	check(q.attrs.ZombieCardPull == nil and q.attrs.ZombieCardPrice == nil, "gone")
	c:Stop()
	check(w.guard == nil and next(w.body) == nil and p.attrs.ZombieCard == nil and p.attrs.ZombieCardPull == nil, "all of it off")
	check(a.attrs.CardState == nil and a.attrs.UseEnabled == false and a.attrs.UseLabelFrom == nil, "the machines too")
end

-- ---- each of the five before any comes again ------------------------------------
do
	local w = world()
	local c, p = w.cards, w.a
	c:In(p)
	local five = w.deck[p]
	for _ = 1, 40 do
		local seen, k = {}, 0
		for _ = 1, #five do
			local id = c:Draw(p)
			if not seen[id] then k = k + 1 end
			seen[id] = true
			c:Pulled(p, id)
		end
		check(k == 5, "all five in five")
	end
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
