-- ModuleScript: Zombies/CardMachine -- the card machines
--
-- Nobody goes in with a card in hand (docs/CARDS.md): a part or model tagged
-- ZombieCardMachine gives one. Use it, and it draws one of the cards on your
-- class; the first pull of a round is free, the next costs points, and each
-- one after that more, until the new round (Cards: Price). The card stands in
-- the machine for sv_zombies_card_time seconds, yours alone to take. Taken, it
-- is in your hand, in place of the one that was there -- and only then is it
-- used up. Left there, the machine takes it back, and you have it still.
--
-- A machine sees to one player at a time; the rest have their turn after.
--
-- WHAT EVERY SCREEN DRAWS (Systems/Zombies/CardMachines): the server only
-- says, on the machine, CardState (idle | drawing | offer), CardAt (the
-- server time it began), CardDraw and CardOffer (how long each lasts), CardId
-- (what it came to, once it is offered), and CardBy (whose: a UserId, kept a
-- moment after it is taken so that it is seen to go to them; nil when the
-- machine took it back).
--
-- Plain Lua (tools/test_zombies_cards.lua).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Config = require(Modules:WaitForChild("Config"))
local Cards = require(Modules:WaitForChild("Cards"))

local CardMachine = {}
CardMachine.__index = CardMachine

CardMachine.TAG = "ZombieCardMachine"
CardMachine.DRAW = 1.5         -- seconds from the pull to the card
local SAID = { "CardState", "CardAt", "CardDraw", "CardOffer", "CardId", "CardBy", "UseOnlyFor", "UseLabelFrom" }

local function offerFor() return math.max(tonumber(Config.Get("sv_zombies_card_time")) or 10, 1) end

-- env: the mode's (tagged, useable, sound, deny, spend, event, now, shared).
-- deck: Zombies/Cards: the prices, the draw, and the hands.
function CardMachine.new(map, env, deck)
	local self = setmetatable({ env = env, deck = deck, list = {} }, CardMachine)
	for _, inst in ipairs(env.tagged(map, CardMachine.TAG)) do
		local one = { inst = inst, state = "idle" }
		table.insert(self.list, one)
		env.useable(inst, "Pull", "a card", true, 0.25)
		self:rest(one)
	end
	return self
end

function CardMachine:Any() return #self.list > 0 end

local function put(inst, key, value)
	if inst:GetAttribute(key) ~= value then inst:SetAttribute(key, value) end
end

local function placeOf(inst)
	if inst:IsA("BasePart") then return inst.Position end
	return inst:GetPivot().Position
end

function CardMachine:say(one, state)
	local inst = one.inst
	one.state = state
	put(inst, "CardDraw", CardMachine.DRAW)
	put(inst, "CardOffer", one.offerFor)
	put(inst, "CardId", state == "offer" and one.id or nil)
	put(inst, "CardBy", one.by and one.by.UserId or nil)
	inst:SetAttribute("CardAt", self.env.shared())
	put(inst, "CardState", state)
	self:prompt(one)
end

-- What it says to whoever stands at it: to each the price of their own next
-- pull (their ZombieCardPull); of a card that is there, to its player alone.
function CardMachine:prompt(one)
	local inst = one.inst
	if one.state == "offer" then
		local held = Cards.Get(self.deck:Held(one.by))
		local label = Cards.Get(one.id).name
		if held then label = label .. " in place of " .. held.name end
		put(inst, "UseVerb", "Take")
		put(inst, "UseLabel", label)
		put(inst, "UseLabelFrom", nil)
		put(inst, "UseOnlyFor", one.by.UserId)
		put(inst, "UseEnabled", true)
	else
		put(inst, "UseVerb", "Pull")
		put(inst, "UseLabel", "a card")
		put(inst, "UseLabelFrom", "ZombieCardPull")
		put(inst, "UseOnlyFor", nil)
		put(inst, "UseEnabled", one.state == "idle" and self.deck:On())
	end
end

-- Nothing in it. `taken`: by the one it was for.
function CardMachine:rest(one, taken)
	if not taken then one.by = nil end
	one.id, one.till = nil, nil
	self:say(one, "idle")
	one.by = nil
end

-- One that has theirs in it already, or nil.
function CardMachine:of(plr)
	for _, one in ipairs(self.list) do
		if one.by == plr then return one end
	end
	return nil
end

function CardMachine:pull(plr, one, at)
	local env, deck = self.env, self.deck
	if self:of(plr) then return env.deny(plr, "Your card is in the other machine", at) end
	local id, why = deck:Draw(plr)
	if not id then return env.deny(plr, why, at) end
	if not env.spend(plr, deck:Price(plr), at) then return end
	deck:Pulled(plr, id)
	one.by, one.id, one.offerFor = plr, id, offerFor()
	one.till = env.now() + CardMachine.DRAW
	self:say(one, "drawing")
	env.sound("power_switch", at)
end

function CardMachine:take(plr, one, at)
	local env = self.env
	local ok, why, wait = self.deck:Take(plr, one.id)
	if not ok then
		env.deny(plr, why, at)
		if not wait then self:rest(one) end
		return
	end
	env.sound("door_unlock", at)
	env.event(plr, "card_got", one.id)
	self:rest(one, true)
end

-- +use. True when it was one of these, so the mode looks no further.
function CardMachine:OnUsed(plr, inst)
	for _, one in ipairs(self.list) do
		if one.inst == inst or inst:IsDescendantOf(one.inst) then
			local at = placeOf(one.inst)
			if one.state == "idle" then
				self:pull(plr, one, at)
			elseif one.by ~= plr then
				self.env.deny(plr, "That one isn't yours", at)
			elseif one.state == "offer" then
				self:take(plr, one, at)
			else
				self.env.deny(plr, "Wait for it", at)
			end
			return true
		end
	end
	return false
end

-- Several times a second.
function CardMachine:Step()
	local env = self.env
	local now = env.now()
	for _, one in ipairs(self.list) do
		if one.by and not one.by.Parent then
			self:rest(one)
		elseif one.till and one.till <= now then
			if one.state == "drawing" then
				one.till = now + one.offerFor
				self:say(one, "offer")
				env.sound("card_pull", placeOf(one.inst))
			else
				env.event(one.by, "note", "The machine took it back: it is not used up")
				env.sound("door_shut", placeOf(one.inst))
				self:rest(one)
			end
		else
			self:prompt(one)       -- (what they hold, or the rule, may be another by now)
		end
	end
end

-- A new game.
function CardMachine:Reset()
	for _, one in ipairs(self.list) do self:rest(one) end
end

-- The mode stopping: as the map has them.
function CardMachine:Clear()
	for _, one in ipairs(self.list) do
		one.by, one.id, one.till, one.state = nil, nil, nil, "idle"
		for _, key in ipairs(SAID) do one.inst:SetAttribute(key, nil) end
		one.inst:SetAttribute("UseEnabled", false)
	end
end

return CardMachine
