-- Script: CardServer
-- WHAT CARDS PLAYERS HAVE (GlacierModules.Cards has the rules, CardSettings
-- the cards, odds and prices; docs/CARDS.md).
--
-- Kept for the whole game in the player's own save, the engine's `cards`
-- section. Essence comes with what a mode pays its players for
-- (Glacier.CareerEarn: CareerServer tells this); cards from a game's end
-- (Glacier.AwardCards), from distilling, or chosen for a price; and an Exotic
-- from a mission (Glacier.CardMission) or as a gift (Glacier.GiveCard). A mode
-- that plays with them draws from the five of a player's class
-- (Glacier.DealCards) and says when one is in their hand (Glacier.PullCard):
-- one that runs out is theirs no more from that moment. What a card DOES is
-- the mode's.
--
-- Everything is decided here: the client asks (the GlacierCards remote), and
-- the draw is made with this server's own dice. No way to give, sell or swap
-- one with anybody, and nothing here for Robux (CardSettings.paid).

local Players           = game:GetService("Players")
local PolicyService     = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules  = ReplicatedStorage:WaitForChild("GlacierModules")
local Config   = require(Modules:WaitForChild("Config"))
local Cards    = require(Modules:WaitForChild("Cards"))
local GameClock = require(Modules:WaitForChild("GameClock"))
local OnlyFor  = require(Modules:WaitForChild("OnlyFor"))
local Glacier  = require(ReplicatedStorage:WaitForChild("Glacier"))
local Registry = require(script.Parent:WaitForChild("Registry"))

Cards.Use(require(Modules:WaitForChild("CardSettings")))

local FCVAR = Config.FCVAR
local SECTION = "cards"
local SAVE_AFTER = 8
local TELL_AFTER = 10
local ARM_UP = 1.75         -- seconds a card is held up (Player/CardHand's LENGTH)

local Remote = Glacier.EnsureRemote("GlacierCards", "RemoteEvent")
local dice = Random.new()
local function roll() return dice:NextNumber() end      -- 0 up to 1

local API = {}
local cleaned = setmetatable({}, { __mode = "k" })
local unkept = {}      -- [plr] = theirs, on a live server with cheats on: never saved
local pending = {}     -- [plr] = { what, ... } paid before their save was in
local saveSoon = {}

local function copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = copy(x) end
	return out
end

local function on() return Config.Values.sv_cards ~= false end

-- Theirs; nil until their save is in. (A copy, never written, on a live
-- server that has had cheats on: as CareerServer's.)
local function cardsOf(plr)
	local save = Registry.Save
	local s = save and save.Player(plr, SECTION)
	if not s then return nil end
	if not cleaned[s] then
		cleaned[s] = true
		Cards.Clean(s)
	end
	if workspace:GetAttribute("GlacierCheated") and not OnlyFor.IsDeveloper(plr) then
		if not unkept[plr] then unkept[plr] = copy(s) end
		return unkept[plr]
	end
	return s
end

local function sendAll(plr)
	local c = cardsOf(plr)
	if c and plr.Parent then Remote:FireClient(plr, "all", c) end
end

-- Saved in a moment, not at the next autosave; several at once are one.
local function saveIn(plr)
	if saveSoon[plr] or not Registry.Save then return end
	saveSoon[plr] = true
	task.delay(SAVE_AFTER, function()
		if saveSoon[plr] and plr.Parent then Registry.Save.SaveNow(plr) end
		saveSoon[plr] = nil
	end)
end

-- How far they are with their missions, sent once in a while.
local telling = {}
local function tellLater(plr)
	if telling[plr] then return end
	telling[plr] = true
	task.delay(TELL_AFTER, function()
		telling[plr] = nil
		sendAll(plr)
	end)
end

-- What a game here pays (a custom one, a part: HubServer).
local function share()
	return Registry.Hub and Registry.Hub.Pay and tonumber(Registry.Hub.Pay()) or 1
end

-- A copy of all of it, or nil until their save is in.
function API.Get(plr)
	local c = cardsOf(plr)
	return c and copy(c) or nil
end

--=====================================================================
-- COMING BY THEM
--=====================================================================

-- A mode paid them for `what` (CareerServer): some Essence with it. (Once
-- each time, however many times over the credits are.)
function API.Paid(plr, what)
	if not on() or not Cards.Settings().essence[what] then return end
	local c = cardsOf(plr)
	if not c then
		pending[plr] = pending[plr] or {}
		if #pending[plr] < 50 then table.insert(pending[plr], what) end
		return
	end
	local n = Cards.Pay(c, what, share())
	if n > 0 then
		saveIn(plr)
		Remote:FireClient(plr, "essence", c.essence, n)
	end
end

-- A game is over for them, `rounds` lasted: cards for it. { id, ... }, the
-- best last; empty for none.
function API.Award(plr, rounds)
	local c = on() and cardsOf(plr)
	if not c then return {} end
	local n, least = Cards.Award(rounds, share())
	if n < 1 then return {} end
	local won = Cards.Win(c, roll, n, least)
	saveIn(plr)
	sendAll(plr)
	return won
end

-- They have done something missions may be about, `n` of it: the cards it
-- earned them, if any. { id, ... }
function API.Mission(plr, what, n)
	local c = on() and cardsOf(plr)
	if not c then return {} end
	local before = c.missions
	local won = Cards.Did(c, what, n)
	if #won > 0 then
		saveIn(plr)
		sendAll(plr)
	elseif next(before) ~= nil then
		-- (Told now and then, not at every kill: the menu shows it.)
		tellLater(plr)
	end
	return won
end

function API.Give(plr, id, n)
	local c = cardsOf(plr)
	if not c or not Cards.Get(id) then return false end
	for _ = 1, math.clamp(math.floor(tonumber(n) or 1), 1, 99) do Cards.Add(c, id) end
	sendAll(plr)
	return true
end

function API.GiveEssence(plr, n)
	local c = cardsOf(plr)
	if not c then return nil end
	c.essence = math.clamp(math.floor(c.essence + (tonumber(n) or 0)), 0, 1e9)
	sendAll(plr)
	return c.essence
end

-- `fn(cards)` on them, by a developer (DataServer): CareerServer's Change.
function API.Change(plr, fn)
	local shown = cardsOf(plr)
	if not shown then return nil end
	local real = Registry.Save.Player(plr, SECTION)
	if shown ~= real then fn(shown) end
	local ok, said = fn(real)
	sendAll(plr)
	return ok, said
end

-- Whether they may have one drawn at random for Essence. Always, while
-- Essence is only earned. Were it ever for sale (CardSettings.paid), not
-- where Roblox says so -- nor where it will not say.
local function mayDraw(plr)
	if Cards.Settings().paid ~= true then return true end
	local ok, info = pcall(PolicyService.GetPolicyInfoForPlayerAsync, PolicyService, plr)
	return ok and type(info) == "table" and info.ArePaidRandomItemsRestricted == false
end

--=====================================================================
-- PLAYING WITH THEM (a mode's)
--=====================================================================

-- The cards of the class they go in with, less any they have run out of: a list
-- of ids. Empty with none, or no save in.
function API.Deal(plr)
	local c = on() and cardsOf(plr)
	local classes = Registry.Loadouts
	return c and classes and Cards.DeckOf(c, classes.Cards(plr, "zombies")) or {}
end

-- That one in their hand: gone from what they have, if it is one that runs out.
-- False when there was none after all.
function API.Pull(plr, id)
	local c = on() and cardsOf(plr)
	if not c or not Cards.Pull(c, id) then return false end
	saveIn(plr)
	sendAll(plr)
	return true
end

-- Everyone sees it burn: them in their own hand, the rest in theirs
-- (Player/CardHand).
function API.Show(plr, id)
	if not Cards.Get(id) then return end
	Remote:FireAllClients("burn", plr, id)
	local c = cardsOf(plr)
	if c then
		Cards.Burnt(c)
		tellLater(plr)
	end
	-- (The arm up, for those looking on: Player/BodyPose.)
	local puppet = Glacier.PuppetOf(plr)
	if not puppet then return end
	local start = GameClock.Shared()
	puppet:SetAttribute("PoseActLength", ARM_UP)
	puppet:SetAttribute("PoseActStart", start)
	puppet:SetAttribute("PoseAct", "Card")
	GameClock.Delay(ARM_UP + 0.05, function()
		if puppet.Parent and puppet:GetAttribute("PoseActStart") == start then puppet:SetAttribute("PoseAct", nil) end
	end)
end

Registry.Cards = API

--=====================================================================
-- THE CLIENT
--=====================================================================

-- A bucket each: ten, two back a second.
local buckets = setmetatable({}, { __mode = "k" })
local function spare(plr)
	local t, now = buckets[plr], os.clock()
	if not t then
		t = { n = 10, at = now }
		buckets[plr] = t
	end
	t.n, t.at = math.min(10, t.n + (now - t.at) * 2), now
	if t.n < 1 then return false end
	t.n -= 1
	return true
end

local OPS = {}

function OPS.distil(plr)
	if not mayDraw(plr) then return false, "cards at random are closed where you are: choose one instead" end
	local c = plr.Parent and cardsOf(plr)       -- (that may have taken a moment)
	if not c then return false, "not now" end
	local id, first = Cards.Distil(c, roll)
	if not id then return false, first end
	return true, id, first
end

function OPS.choose(plr, id)
	local c = cardsOf(plr)
	local ok, why = Cards.Choose(c, id)
	return ok, ok and id or why
end

function OPS.melt(plr, id) return Cards.Melt(cardsOf(plr), id) end

-- They have looked at their cards: none is new any more.
function OPS.seen(plr)
	cardsOf(plr).new = {}
	return true
end

Remote.OnServerEvent:Connect(function(plr, op, a)
	if op == "get" then
		if spare(plr) then sendAll(plr) end
		return
	end
	local run = type(op) == "string" and OPS[op]
	if not run then return end
	if not spare(plr) then return Remote:FireClient(plr, "no", op, "one thing at a time") end
	if not on() then return Remote:FireClient(plr, "no", op, "cards are off here") end
	if not cardsOf(plr) then return Remote:FireClient(plr, "no", op, "your save has not loaded yet") end
	local ok, b, c = run(plr, type(a) == "string" and string.sub(a, 1, 40) or nil)
	if not ok then return Remote:FireClient(plr, "no", op, b) end
	saveIn(plr)
	sendAll(plr)
	Remote:FireClient(plr, "did", op, b, c)
end)

local function welcome(plr)
	local save = Registry.Save or Glacier.Await("Save", 30)
	if not (save and save.AwaitPlayer(plr, SECTION, 60) and plr.Parent) then return end
	local waiting = pending[plr] or {}
	pending[plr] = nil
	for _, what in ipairs(waiting) do API.Paid(plr, what) end
	sendAll(plr)
end
Players.PlayerAdded:Connect(welcome)
for _, plr in ipairs(Players:GetPlayers()) do task.spawn(welcome, plr) end

Players.PlayerRemoving:Connect(function(plr)
	pending[plr], unkept[plr], saveSoon[plr] = nil, nil, nil
end)

--=====================================================================
-- THE CONSOLE
--=====================================================================

local function command(name, args, cheat, help, run)
	Config.Command(name, {
		args = args, help = help, flag = cheat and FCVAR.REPLICATED + FCVAR.CHEAT or FCVAR.REPLICATED,
		run = function(ctx, ...)
			local plr = ctx.player
			if not plr then return false, "players only" end
			if not cardsOf(plr) then return false, "your save has not loaded yet" end
			local ok, said = run(plr, ...)
			if ok == false then return false, said end
			if said and ctx.reply then ctx.reply(said) end
			return true
		end,
	})
end

command("cards", {}, false, "the cards you have, your class's five and your Essence", function(plr)
	local c, lines = cardsOf(plr), {}
	for _, id in ipairs(Cards.All()) do
		local n = Cards.Has(c, id)
		if n > 0 then
			table.insert(lines, ("%s  %s (%s)"):format(n == math.huge and " *" or ("%2d"):format(n), Cards.Get(id).name, Cards.Rarity(id).name))
		end
	end
	local five = API.Deal(plr)
	return true, ("%s\n(* never runs out)\nyour class's: %s\n%d Essence"):format(table.concat(lines, "\n"), #five > 0 and table.concat(five, ", ") or "none", c.essence)
end)
-- FROM THE DEVELOPERS: an Exotic, or any other, to somebody here, for good. On
-- a live server too, but only by one of them.
Config.Command("card_award", {
	args = { "string", "string", "number?" }, help = "developers: give a player a card, for good: card_award Somebody Helium", flag = FCVAR.REPLICATED,
	run = function(ctx, who, name, n)
		if ctx.player and not OnlyFor.IsDeveloper(ctx.player) then return false, "only the game's developers may" end
		local id, plr = Cards.Find(name), nil
		for _, p in ipairs(Players:GetPlayers()) do
			if string.lower(p.Name) == string.lower(who) or string.lower(p.DisplayName) == string.lower(who) then plr = p end
		end
		if not plr then return false, "nobody here is called " .. who end
		if not id then return false, "there is no card " .. name .. ": " .. table.concat(Cards.All(), ", ") end
		if Cards.Endless(id) then return false, "everyone has that one" end
		if not API.Give(plr, id, n) then return false, "their save has not loaded yet" end
		saveIn(plr)
		if ctx.reply then ctx.reply(("%s has %s"):format(plr.Name, Cards.Get(id).name)) end
		return true
	end,
})
command("card_give", { "string", "number?" }, true, "give yourself a card: card_give DeadOfWinter 3 (all: one of each)", function(plr, name, n)
	if string.lower(name) == "all" then
		for _, id in ipairs(Cards.All()) do API.Give(plr, id, n) end
		return true, "one of each"
	end
	local id = Cards.Find(name)
	if not id then return false, "there is no card " .. name .. ": " .. table.concat(Cards.All(), ", ") end
	return API.Give(plr, id, n), Cards.Get(id).name
end)
command("essence_give", { "number" }, true, "give yourself Essence: essence_give 1000", function(plr, n)
	return true, ("%d Essence"):format(API.GiveEssence(plr, n) or 0)
end)
