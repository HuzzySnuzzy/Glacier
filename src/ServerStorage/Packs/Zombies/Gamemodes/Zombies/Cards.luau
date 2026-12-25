-- ModuleScript: Zombies/Cards -- the card in a player's hand, and what each
-- one does
--
-- They go in with none (docs/CARDS.md). A card machine (CardMachine) gives
-- them one of the five on their class: the first pull of a round is free, the
-- next sv_zombies_card_cost points, each one after it sv_zombies_card_step
-- more, until the new round. They hold ONE: another takes its place. D-pad up
-- (or Z) burns it in their hand, and as the last of it goes (LANDS) it does
-- what it says, below: DO.<card>.
--
--   CAN.<card>   why it would do nothing just now: said, and the card kept
--   DO.<card>    what it does. One that lasts (CardSettings' `seconds`) is on
--                until its time is up (Has), its player is out, or the game
--                over; END.<card> is what comes off then. Returns false and
--                why if it came to nothing after all: they have it back.
--
-- A card that runs out is theirs no more once it is taken out of the machine
-- (CardServer): burnt, given up for another or lost with their life, it is
-- gone; left in the machine, it is not. What is won is handed out here too:
-- cards at the end of a game by the rounds each player got through, and Exotics
-- for the missions (CardSettings.missions).
--
-- Said on the player: ZombieCard (the one in their hand), ZombieCardPrice (what
-- the next pull costs them; -1: no more this round) and ZombieCardPull (the
-- same in words, for the machines' prompt).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Config = require(Modules:WaitForChild("Config"))
local Cards = require(Modules:WaitForChild("Cards"))
Cards.Use(require(Modules:WaitForChild("CardSettings")))

local Deck = {}
Deck.__index = Deck

Deck.LANDS = 1.1        -- seconds from lighting it to what it does (Player/CardHand burns it to this)
Deck.LENGTH = 1.75      -- and until the next can be burnt
local COLD_REACH = 34   -- studs: Cold Snap's
local COLD_SNAP = 8     -- seconds
local ICE = Color3.fromRGB(140, 215, 255)

local DO, CAN, END = {}, {}, {}
-- What an Exotic turns on (Glacier.SetBodyFun): what, and how much.
local FUN = {
	Featherweight = { "float", true }, Haymaker = { "knockback", 10 }, Porcelain = { "shatter", true },
	DiscoDead = { "disco", true }, PartyPopper = { "confetti", true }, Helium = { "voices", 1.6 },
}
-- Those that can be burnt lying down.
local DOWN_TOO = { Sunrise = true }

function Deck.new(env)
	local self = setmetatable({
		env = env,
		hand = {},      -- [plr] = the card they hold
		pulls = {},     -- [plr] = pulls at the machines this round
		seen = {},      -- [plr] = { [id] = true }: drawn since they were last all there to draw from
		busy = {},      -- [plr] = until when one is burning
		on = {},        -- [plr] = { [id] = until when }
		half = {},      -- [plr] = the next thing they buy costs half (Haggle)
		fun = {},       -- [id] = until when: an Exotic is everyone's
		ice = {},       -- [zombie] = { glow, till }
		lasted = {},    -- [plr] = rounds they have got through
		longer = 0,     -- seconds the break between rounds has been given (Long Night)
		coldTill = 0,   -- every zombie, those that come too, frozen until (Dead of Winter)
		game = {},      -- another for each game: what was still burning in the last is not
	}, Deck)
	-- Thick Coat, over every hit before it lands.
	self.off = env.G.AddDamageGuard(function(_, amount, _, owner)
		if owner and self:Has(owner, "ThickCoat") then return amount * 0.5 end
		return nil
	end)
	return self
end

--=====================================================================
-- THE MACHINES' SIDE OF IT (CardMachine)
--=====================================================================

local function setting(key, or_) return math.max(math.floor(tonumber(Config.Get(key)) or or_), 0) end
-- Pulls each player has a round; -1: any number; 0: no cards.
local function perRound() return math.floor(tonumber(Config.Get("sv_zombies_cards")) or -1) end

function Deck:On() return perRound() ~= 0 and Config.Get("sv_cards") ~= false end

function Deck:Held(plr) return self.hand[plr] end

-- What their next pull costs: the first of a round nothing, then more each
-- time. nil: they have had all there are this round.
function Deck:Price(plr)
	local n, most = self.pulls[plr] or 0, perRound()
	if most >= 0 and n >= most then return nil end
	return n == 0 and 0 or setting("sv_zombies_card_cost", 1250) + (n - 1) * setting("sv_zombies_card_step", 1250)
end

-- A card for them, or nil and why not: one of those on their class they have,
-- not the one in their hand, each of them once before any comes again.
function Deck:Draw(plr)
	if not self:On() then return nil, "No cards in this game" end
	if not self.env.playing() then return nil, "Not now" end
	if not self:Price(plr) then return nil, "No more cards for you this round" end
	local ok, class = pcall(self.env.G.DealCards, plr)
	local list, new = {}, {}
	for _, id in ipairs(ok and type(class) == "table" and class or {}) do
		if id ~= self.hand[plr] then table.insert(list, id) end
	end
	if #list == 0 then
		return nil, ok and class and #class > 0 and "You are holding the only card you have" or "No cards: put five on your class"
	end
	local seen = self.seen[plr] or {}
	for _, id in ipairs(list) do if not seen[id] then table.insert(new, id) end end
	if #new == 0 then seen, new = {}, list end
	self.seen[plr] = seen
	return new[math.random(1, #new)]
end

-- They have pulled that (and paid): the next is dearer.
function Deck:Pulled(plr, id)
	self.pulls[plr] = (self.pulls[plr] or 0) + 1
	self.seen[plr][id] = true
	self:publish(plr)
end

-- The card out of the machine and in their hand, in place of any there, and
-- one fewer of it theirs. False and why; and true besides when it is only to
-- be asked again.
function Deck:Take(plr, id)
	if (self.busy[plr] or 0) > self.env.now() then return false, "One at a time", true end
	local ok, got = pcall(self.env.G.PullCard, plr, id)
	if not ok or not got then return false, "You have none of it left" end
	self.hand[plr] = id
	self:publish(plr)
	return true
end

--=====================================================================
-- THE HAND
--=====================================================================

function Deck:publish(plr)
	if not plr.Parent then return end
	local price = self:Price(plr)
	if price then price = self:Cost(plr, price) end        -- (half, with a Haggle waiting)
	plr:SetAttribute("ZombieCard", self.hand[plr])
	plr:SetAttribute("ZombieCardPrice", price or -1)
	plr:SetAttribute("ZombieCardPull", not price and "a card -- no more this round" or price == 0 and "a card -- free" or ("a card -- %d"):format(price))
end

-- They are in: with an empty hand, whichever life it is.
function Deck:In(plr) self:publish(plr) end

-- Out of the game till the next round, everything they carried lost: the card
-- in their hand too.
function Deck:Lose(plr)
	self.hand[plr] = nil
	self:publish(plr)
end

-- One of theirs that lasts, still on.
function Deck:Has(plr, id)
	local till = self.on[plr] and self.on[plr][id]
	return till ~= nil and till > self.env.now()
end

-- Why the card in their hand cannot be burnt now, or nil.
function Deck:whyNot(plr, id)
	local env, card = self.env, Cards.Get(id)
	if not env.playing() then return "Not now" end
	if not env.standing(plr) and not (DOWN_TOO[id] and env.isDown(plr)) then return "Not from down there" end
	if FUN[id] and (self.fun[id] or 0) > env.now() then return card.name .. " is still going" end
	if card.seconds and self:Has(plr, id) then return card.name .. " is still going" end
	return CAN[id] and CAN[id](self, plr, env) or nil
end

-- D-PAD UP: the card in their hand.
function Deck:Burn(plr)
	local env = self.env
	local now = env.now()
	if (self.busy[plr] or 0) > now then return false end
	local id = self.hand[plr]
	if not id then
		local any = self.machines and self.machines:Any() and self:On()
		env.deny(plr, any and "No card in your hand: a card machine has one for you" or "No cards in this game")
		return false
	end
	local why = self:whyNot(plr, id)
	if why then
		env.deny(plr, why)
		return false
	end
	self.busy[plr] = now + Deck.LENGTH
	self.hand[plr] = nil
	self:publish(plr)
	pcall(env.G.BurnCard, plr, id)
	local this = self.game
	env.delay(Deck.LANDS, function()
		if this == self.game and plr.Parent then self:land(plr, id) end
	end)
	return true
end

-- The last of it burnt.
function Deck:land(plr, id)
	local env, card = self.env, Cards.Get(id)
	local ran, ok, why = pcall(DO[id], self, plr, env, card)
	if not ran or ok == false then
		if not ran then
			warn(("[Zombies] the card %s: %s"):format(id, tostring(ok)))
			why = nil
		end
		-- Nothing came of it: back in their hand.
		self.hand[plr] = self.hand[plr] or id
		self:publish(plr)
		env.deny(plr, why or "Nothing came of it")
		return
	end
	if FUN[id] then
		env.eventAll("card", id, card.seconds, plr.DisplayName)
	else
		if card.seconds then
			self.on[plr] = self.on[plr] or {}
			self.on[plr][id] = env.now() + card.seconds
		end
		env.event(plr, "card", id, card.seconds)
	end
end

--=====================================================================
-- WHAT THEY DO
--=====================================================================

-- A player's modifier (the engine's), this card's own share of it.
local function mod(env, plr, id, key, value) env.G.SetModifier(plr, "card_" .. id, key, value) end

-- A gun in their hands: its class, or nil.
local function gunOf(env, plr)
	local ok, class = pcall(env.G.HeldClass, plr)
	return ok and class and env.isGun(class) and class or nil
end

-- Frozen where it stands, in ice, for `seconds`.
function Deck:freeze(model, seconds)
	local env = self.env
	pcall(env.G.StunNPC, model, seconds)
	local rec = self.ice[model]
	if not rec then
		local glow = Instance.new("Highlight")
		glow.Name = "CardIce"
		glow.FillColor, glow.OutlineColor = ICE, Color3.new(1, 1, 1)
		glow.FillTransparency, glow.OutlineTransparency = 0.42, 0.35
		glow.DepthMode = Enum.HighlightDepthMode.Occluded
		glow.Parent = model
		rec = { glow = glow, till = 0 }
		self.ice[model] = rec
	end
	rec.till = math.max(rec.till, env.now() + seconds)
end

local function powerup(id)
	return function(self, plr, env)
		local pu = env.powerups()
		if not pu then return false end
		pu:apply(id, plr.DisplayName, plr)
		return true
	end
end
local function noPowerups(_, _, env) return not env.powerups() and "Not on this map" or nil end

-- common --------------------------------------------------------------

DO.LooseChange = function(_, plr, env) env.earn(plr, 500, "card") end

CAN.SpareRounds = function(_, plr, env) return not gunOf(env, plr) and "Hold the gun it is for" or nil end
DO.SpareRounds = function(_, plr, env)
	local class = gunOf(env, plr)
	if not class then return false, "Hold the gun it is for" end
	env.refill(plr, class)
	env.sound("zombies_purchase", env.positionOf(plr))
end

DO.ThickCoat = function() end   -- (the guard, Deck.new)

DO.Tailwind = function(_, plr, env) mod(env, plr, "Tailwind", "MoveScale", 1.2) end
END.Tailwind = function(_, plr, env) mod(env, plr, "Tailwind", "MoveScale", nil) end

CAN.BoardedIn = function(_, _, env) return not env.hasWindows() and "There is nothing to board up here" or nil end
DO.BoardedIn = function(_, _, env) env.boardAll() end

DO.SteadyHand = function(_, plr, env) mod(env, plr, "SteadyHand", "NoRecoil", true) end
END.SteadyHand = function(_, plr, env) mod(env, plr, "SteadyHand", "NoRecoil", nil) end

DO.FullPockets = function(_, plr, env) env.grenades(plr, 2) end

-- uncommon ------------------------------------------------------------

DO.SlickMags = function(_, plr, env) mod(env, plr, "SlickMags", "ReloadSpeed", 2) end
END.SlickMags = function(_, plr, env) mod(env, plr, "SlickMags", "ReloadSpeed", nil) end

DO.KeenEye = function() end     -- (OnKill)

CAN.Haggle = function(self, plr) return self.half[plr] and "Your next buy is half price already" or nil end
DO.Haggle = function(self, plr)
	self.half[plr] = true
	self:publish(plr)
end

CAN.ColdSnap = function(self, plr, env) return #self:near(plr, COLD_REACH) == 0 and "No zombie is near enough" or nil end
DO.ColdSnap = function(self, plr, env)
	local near = self:near(plr, COLD_REACH)
	if #near == 0 then return false, "They were gone" end
	for _, model in ipairs(near) do self:freeze(model, COLD_SNAP) end
	env.sound("impact_glass", env.positionOf(plr))
end

DO.FieldMedic = function(_, plr, env) mod(env, plr, "FieldMedic", "ReviveSpeed", 8) end
END.FieldMedic = function(_, plr, env) mod(env, plr, "FieldMedic", "ReviveSpeed", nil) end

DO.LongNight = function(self, plr, env)
	self.longer = self.longer + 25
	env.eventAll("note", ("%s: a longer break, 25 seconds"):format(plr.DisplayName))
end

-- rare ----------------------------------------------------------------

DO.Whiteout = function(_, plr, env)
	mod(env, plr, "Whiteout", "NPCIgnore", true)
end
END.Whiteout = function(_, plr, env) mod(env, plr, "Whiteout", "NPCIgnore", nil) end

CAN.GlassJaw = noPowerups
DO.GlassJaw = powerup("onehit")
CAN.Payday = noPowerups
DO.Payday = powerup("doublepay")
CAN.SupplyDrop = noPowerups
DO.SupplyDrop = powerup("fullreload")

CAN.Bulwark = function(_, plr, env) return env.shield and env.shield:Whole(plr) and "Yours has not a scratch on it" or nil end
DO.Bulwark = function(_, plr, env)
	if not env.shield then return false end
	if env.shield:Mend(plr) then return true end
	return env.shield:Give(plr)
end

-- epic ----------------------------------------------------------------

CAN.Avalanche = function(self, plr, env)
	return noPowerups(self, plr, env) or (#env.zombies() == 0 and "There is nothing to bury") or nil
end
DO.Avalanche = powerup("blast")

CAN.OnTheHouse = function(_, plr, env) return #env.perksLeft(plr) == 0 and "You have every perk there is" or nil end
DO.OnTheHouse = function(_, plr, env)
	local left = env.perksLeft(plr)
	if #left == 0 then return false, "You have every perk there is" end
	env.givePerks(plr, { left[math.random(1, #left)] })
end

CAN.ColdForge = function(_, plr, env)
	local ok, why = env.upgradeHeld(plr, true)
	return not ok and why or nil
end
DO.ColdForge = function(_, plr, env)
	local ok, why = env.upgradeHeld(plr)
	if not ok then return false, why end
	env.sound("power_up", env.positionOf(plr))
end

DO.NotToday = function() end    -- (WentDown)

-- legendary -----------------------------------------------------------

CAN.TheWorks = CAN.OnTheHouse
DO.TheWorks = function(_, plr, env) env.givePerks(plr, env.perksLeft(plr)) end

CAN.DeadOfWinter = function(_, _, env) return #env.zombies() == 0 and "There is no zombie to freeze" or nil end
DO.DeadOfWinter = function(self, plr, env, card)
	self.coldTill = env.now() + card.seconds
	for _, model in ipairs(env.zombies()) do self:freeze(model, card.seconds) end
	env.eventAll("note", ("%s froze them all"):format(plr.DisplayName))
	env.sound("impact_glass", env.positionOf(plr))
end

CAN.Sunrise = function(_, _, env) return env.allUp() and "Everyone is on their feet" or nil end
DO.Sunrise = function(_, plr, env)
	env.raiseAll()
	env.eventAll("note", ("%s: everyone back on their feet"):format(plr.DisplayName))
end

-- exotic: the look of it, no more -------------------------------------

local function fun(id)
	return function(self, _, env, card)
		env.G.SetBodyFun(FUN[id][1], FUN[id][2])
		self.fun[id] = env.now() + card.seconds
	end
end
DO.Featherweight = fun("Featherweight")
DO.Haymaker = fun("Haymaker")
DO.Porcelain = fun("Porcelain")
DO.DiscoDead = fun("DiscoDead")
DO.PartyPopper = fun("PartyPopper")
DO.Helium = fun("Helium")

Deck.DO, Deck.CAN, Deck.END, Deck.FUN = DO, CAN, END, FUN

--=====================================================================
-- WHAT THE MODE ASKS AND TELLS
--=====================================================================

-- The zombies within `reach` studs of them.
function Deck:near(plr, reach)
	local env, out = self.env, {}
	local at = env.positionOf(plr)
	if not at then return out end
	for _, model in ipairs(env.zombies()) do
		local pos = env.zombieAt(model)
		if pos and (pos - at).Magnitude <= reach then table.insert(out, model) end
	end
	return out
end

-- What something costs them: half, with a Haggle waiting (whole tens).
function Deck:Cost(plr, cost)
	if cost > 0 and self.half[plr] then return math.ceil(cost / 20) * 10 end
	return cost
end

-- They have bought it: the Haggle is spent. True if there was one.
function Deck:Bought(plr, cost)
	if cost <= 0 or not self.half[plr] then return false end
	self.half[plr] = nil
	self:publish(plr)
	self.env.event(plr, "card_end", "Haggle")
	return true
end

-- And had their points back for it: so is the Haggle.
function Deck:Refunded(plr)
	self.half[plr] = true
	self:publish(plr)
	self.env.event(plr, "card", "Haggle")
end

-- They are going down: true when Not Today has them up again by themselves,
-- their perks still on (once).
function Deck:WentDown(plr)
	if not self:Has(plr, "NotToday") then return false end
	self:stop(plr, "NotToday")
	return true
end

-- A kill of theirs.
function Deck:OnKill(plr, head, melee)
	if head and self:Has(plr, "KeenEye") then self.env.earn(plr, 100, "headshot") end
	if melee then self:Did(plr, "melee") elseif head then self:Did(plr, "headshot") end
end

-- Something a mission may be about: any Exotic it earns is theirs for good,
-- and everyone hears.
function Deck:Did(plr, what, n)
	local env = self.env
	local ok, won = pcall(env.G.CardMission, plr, what, n)
	for _, id in ipairs(ok and type(won) == "table" and won or {}) do
		env.event(plr, "exotic", id)
		env.note(("%s earned the Exotic card %s"):format(plr.DisplayName, Cards.Get(id).name))
	end
end

-- How much longer the break is to be, once.
function Deck:TakeLonger()
	local n = self.longer
	self.longer = 0
	return n
end

-- A round starts: the first pull is free again.
function Deck:NewRound()
	self.pulls = {}
	for _, plr in ipairs(self.env.joined()) do
		self:publish(plr)
		-- (The round they have got to by playing: a game started on round 20
		-- is their first all the same.)
		self:Did(plr, "round", (self.lasted[plr] or 0) + 1)
	end
end

-- And is over: one more each has got through.
function Deck:RoundOver()
	for _, plr in ipairs(self.env.joined()) do self.lasted[plr] = (self.lasted[plr] or 0) + 1 end
end

-- THE GAME IS OVER: cards for each, by the rounds they got through.
function Deck:Award()
	for _, plr in ipairs(self.env.joined()) do
		local ok, won = pcall(self.env.G.AwardCards, plr, self.lasted[plr] or 0)
		if ok and type(won) == "table" and #won > 0 then self.env.event(plr, "cards", table.concat(won, ",")) end
	end
end

-- One that lasts is over.
function Deck:stop(plr, id)
	local on = self.on[plr]
	if not (on and on[id]) then return end
	on[id] = nil
	if plr.Parent then
		if END[id] then pcall(END[id], self, plr, self.env) end
		self.env.event(plr, "card_end", id)
	end
end

-- They are out, or gone: nothing of theirs goes on.
function Deck:Out(plr)
	for id in pairs(self.on[plr] or {}) do self:stop(plr, id) end
	if self.half[plr] then
		self.half[plr] = nil
		self:publish(plr)
		self.env.event(plr, "card_end", "Haggle")
	end
end

local function unsaid(plr)
	if not plr.Parent then return end
	for _, key in ipairs({ "ZombieCard", "ZombieCardPrice", "ZombieCardPull" }) do plr:SetAttribute(key, nil) end
end

function Deck:Forget(plr)
	self:Out(plr)
	for _, list in ipairs({ self.hand, self.pulls, self.seen, self.busy, self.on, self.half, self.lasted }) do list[plr] = nil end
	unsaid(plr)
end

-- Several times a second: the machines, what has run out, and the frozen.
function Deck:Step()
	local now = self.env.now()
	if self.machines then self.machines:Step() end
	for plr, on in pairs(self.on) do
		for id, till in pairs(on) do
			if till <= now then self:stop(plr, id) end
		end
	end
	for id, till in pairs(self.fun) do
		if till <= now then
			self.fun[id] = nil
			self.env.G.SetBodyFun(FUN[id][1], nil)
		end
	end
	if self.coldTill > now then
		for _, model in ipairs(self.env.zombies()) do
			if not self.ice[model] then self:freeze(model, self.coldTill - now) end
		end
	end
	for model, rec in pairs(self.ice) do
		if rec.till <= now or not model.Parent or (tonumber(model:GetAttribute("Health")) or 0) <= 0 then
			self.ice[model] = nil
			rec.glow:Destroy()
		end
	end
end

-- A new game: everything over, every hand empty.
function Deck:Reset()
	self.game = {}
	for plr in pairs(self.on) do self:Out(plr) end
	for id in pairs(self.fun) do self.env.G.SetBodyFun(FUN[id][1], nil) end
	for _, rec in pairs(self.ice) do rec.glow:Destroy() end
	if self.machines then self.machines:Reset() end
	self.hand, self.pulls, self.seen, self.busy, self.on, self.half, self.fun, self.ice, self.lasted = {}, {}, {}, {}, {}, {}, {}, {}, {}
	self.longer, self.coldTill = 0, 0
	for _, plr in ipairs(self.env.joined()) do
		self.env.event(plr, "card_end")
		self:publish(plr)
	end
end

function Deck:Stop()
	self:Reset()
	for _, plr in ipairs(self.env.joined()) do self:Forget(plr) end
	if self.machines then self.machines:Clear() end
	self.off()
end

return Deck
