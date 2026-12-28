-- Script: CareerServer
-- CREDITS, RANKS AND WHAT PLAYERS OWN (GlacierModules.Career has the rules,
-- CareerSettings the numbers; docs/CAREER.md).
--
-- KEPT FOR THE WHOLE GAME, not a pack's: in the player's own save
-- (SaveServer), the engine's `career` section. A kill pays by itself, in any
-- mode; a mode pays for the rest (Glacier.CareerEarn: a match, a win, a
-- round survived).
--
-- WHO MAY HAVE WHAT is asked here: a gun with a price has to be bought
-- before it is in a class (LoadoutServer), a camo with one before it goes on
-- anything (WeaponXPServer.Unlocked, the one gate for camos). Buying is asked
-- for by the client (the GlacierCareer remote) and decided here.
--
-- WHAT EVERYONE SEES of it is on the Player, as attributes: Rank (1 to 11),
-- Prestige (0 to 10) and ClanTag. GlacierModules.Emblems draws the emblem.
--
-- ACCOUNT RESET: everything in a player's save, forgotten -- their career,
-- their guns' levels, classes, camos, settings, every pack's own. Asked for
-- twice, some seconds apart; then they are sent out, and come back new.

local Players           = game:GetService("Players")
local HttpService       = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage     = game:GetService("ServerStorage")
local TextService       = game:GetService("TextService")

local Modules      = ReplicatedStorage:WaitForChild("GlacierModules")
local Config       = require(Modules:WaitForChild("Config"))
local ItemRegistry = require(Modules:WaitForChild("ItemRegistry"))
local Career       = require(Modules:WaitForChild("Career"))
local Gunsmith     = require(Modules:WaitForChild("Gunsmith"))
local OnlyFor      = require(Modules:WaitForChild("OnlyFor"))
local Glacier      = require(ReplicatedStorage:WaitForChild("Glacier"))
local Registry     = require(script.Parent:WaitForChild("Registry"))
local Health       = require(script.Parent:WaitForChild("Health"))

local FCVAR = Config.FCVAR
local SECTION = "career"
local SAVE_AFTER = 8           -- seconds after something is bought that it is saved
local SURE_AFTER, SURE_FOR = 3, 90      -- seconds between asking for a reset and meaning it

local Remote = Glacier.EnsureRemote("GlacierCareer", "RemoteEvent")
local function signal(name)
	local e = ServerStorage:FindFirstChild(name)
	if not e then
		e = Instance.new("BindableEvent")
		e.Name = name
		e.Parent = ServerStorage
	end
	return e
end
local Promoted = signal("OnPromoted")      -- (plr, rank, prestige)
local Bought = signal("OnBought")          -- (plr, kind, name)

local API = {}
local cleaned = setmetatable({}, { __mode = "k" })
local pending = {}     -- [plr] = { { what, times }, ... } earned before their save was in
local unkept = {}      -- [plr] = their career, on a live server with cheats on (below)
local saveSoon = {}    -- [plr] = true: bought something a moment ago
local sure = {}        -- [plr] = { code, at }: a reset asked for once
local cards, cardsKept = {}, 0      -- [user id] = { at, card }: of those who are not here (HOW FAR A FRIEND IS)

local function on() return Config.Values.sv_career ~= false end

local function copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = copy(x) end
	return out
end

-- Theirs; nil until their save is in.
local function careerOf(plr)
	local save = Registry.Save
	local s = save and save.Player(plr, SECTION)
	if not s then return nil end
	if not cleaned[s] then
		cleaned[s] = true
		Career.Clean(s)
	end
	-- ONE SAVE FOR THE WHOLE GAME, so on a live server that has had cheats on
	-- (GlacierCheated: HubServer) it is a copy: theirs while they are here,
	-- and never written. Not for the developers.
	if workspace:GetAttribute("GlacierCheated") and not OnlyFor.IsDeveloper(plr) then
		if not unkept[plr] then unkept[plr] = copy(s) end
		return unkept[plr]
	end
	return s
end

-- What everyone sees of it.
local function show(plr)
	local c = on() and careerOf(plr) or nil
	plr:SetAttribute("Rank", c and Career.Rank(c.xp, c.prestige) or nil)
	plr:SetAttribute("Prestige", c and c.prestige or nil)
	plr:SetAttribute("ClanTag", c and c.tag ~= "" and c.tag or nil)
end

local function sendAll(plr)
	local c = careerOf(plr)
	if c and plr.Parent then Remote:FireClient(plr, "all", c) end
end

local function promoted(plr, c, new)
	if #new == 0 then return end
	show(plr)
	for _, rank in ipairs(new) do Promoted:Fire(plr, rank, c.prestige) end
end

--=====================================================================
-- EARNING
--=====================================================================

-- Paid for `what` (CareerSettings.pay), `times` over. Returns the XP and
-- credits it came to; nil for nothing. (`again`: paid once the save was in,
-- not a second time.) The same thing pays Essence too (CardServer).
function API.Earn(plr, what, times, again)
	if not (typeof(plr) == "Instance" and plr:IsA("Player")) then return nil end
	if not again and Registry.Cards then Registry.Cards.Paid(plr, what) end
	if not on() then return nil end
	local c = careerOf(plr)
	if not c then
		-- (Not for ever: a save that will not load is not made up for.)
		pending[plr] = pending[plr] or {}
		if #pending[plr] < 200 then table.insert(pending[plr], { what, times }) end
		return nil
	end
	-- (Less in a custom game: HubServer, Pay.)
	local share = Registry.Hub and Registry.Hub.Pay and Registry.Hub.Pay() or 1
	local xp, credits, new = Career.Earn(c, what, times, (tonumber(Config.Values.sv_career_scale) or 1) * share)
	if not xp then return nil end
	Remote:FireClient(plr, "earn", what, xp, credits, { xp = c.xp, total = c.total, credits = c.credits, count = c.count[what] })
	promoted(plr, c, new)
	return xp, credits
end

function API.GiveCredits(plr, amount)
	local c = careerOf(plr)
	if not c then return nil, "their save is not in yet" end
	Career.AddCredits(c, amount)
	sendAll(plr)
	return c.credits
end

function API.GiveXP(plr, amount)
	local c = careerOf(plr)
	if not c then return nil, "their save is not in yet" end
	local new = Career.AddXP(c, amount)
	show(plr)
	sendAll(plr)
	promoted(plr, c, new)
	return c.xp, (Career.Rank(c.xp, c.prestige))
end

-- A copy of all of it, or nil until their save is in.
function API.Get(plr)
	local c = careerOf(plr)
	return c and copy(c) or nil
end

-- `fn(career)` on it, by a developer (DataServer), and everyone shown: on the
-- one that is kept, and the copy played with where there is one. What fn said;
-- nil until their save is in.
function API.Change(plr, fn)
	local shown = careerOf(plr)
	if not shown then return nil end
	local real = Registry.Save.Player(plr, SECTION)
	if shown ~= real then fn(shown) end
	local ok, said = fn(real)
	show(plr)
	sendAll(plr)
	return ok, said
end

-- Two players on one side, in a mode with sides.
local function mates(a, b)
	return not a.Neutral and not b.Neutral and a.Team ~= nil and a.Team == b.Team and a.Team.Name ~= "FFA"
end

-- KILLS AND DEATHS (Career.Ratio): a player's or a match's bot's, by another of
-- them; and in a match of players against players (Hub.Versus in the pack's
-- PackInfo), dying is dying, whatever of.
local function versus(plr, what)
	local c = on() and careerOf(plr)
	if not c then return end
	Career.Versus(c, what)
	Remote:FireClient(plr, "vs", c.vs.k, c.vs.d)
end
local function isBot(x) return typeof(x) == "Instance" and not x:IsA("Player") and x:GetAttribute("CareerPay") == "bot" end
local function inMatch()
	local m = Registry.Hub and Registry.Hub.Match and Registry.Hub.Match()
	return m ~= nil and m.versus == true
end

Health.Killed.Event:Connect(function(model, attacker, group)
	if typeof(model) ~= "Instance" or model:GetAttribute("NoXP") then return end
	local who, kind = Glacier.Identify(model)
	local by = typeof(attacker) == "Instance" and attacker:IsA("Player") and attacker or nil
	if kind == "player" then
		local fair = by ~= nil and by ~= who and not mates(who, by)
		if fair or isBot(attacker) or inMatch() then versus(who, "d") end
		if fair then versus(by, "k") end
	elseif by and isBot(model) then
		versus(by, "k")
	end
end)

Health.Killed.Event:Connect(function(model, attacker, group)
	if not (typeof(attacker) == "Instance" and attacker:IsA("Player")) then return end
	if typeof(model) ~= "Instance" or model:GetAttribute("NoXP") then return end
	local who, kind = Glacier.Identify(model)
	local head = group == "head"
	if kind == "player" then
		if who == attacker or mates(who, attacker) then return end
		API.Earn(attacker, "kill")
		if head then API.Earn(attacker, "headshot") end
	elseif model:GetAttribute("NPC") then
		-- (A mode can say what one is worth: its CareerPay, a match's bot.)
		local pay = model:GetAttribute("CareerPay")
		API.Earn(attacker, type(pay) == "string" and pay or "npc")
		if head then API.Earn(attacker, "npcHead") end
	end
end)

--=====================================================================
-- OWNING AND BUYING
--=====================================================================

local function open() return not on() or Config.Values.sv_career_unlocks == false end

-- What `name` is really called and what it costs, for whoever is asking.
-- nil and why when it is not for sale to them.
local function goods(plr, kind, name)
	if kind == "gun" then
		local class = ItemRegistry.Class(name)
		class = class and (ItemRegistry.BaseOf(class) or class)
		local stats = class and ItemRegistry.Stats(class)
		if type(stats) ~= "table" or ItemRegistry.Hidden(class) or not OnlyFor.Allows(plr, stats) then
			return nil, "there is no such weapon"
		end
		return class, (Career.GunPrice(class, stats)), type(stats.name) == "string" and stats.name or class
	elseif kind == "camo" then
		local c = type(name) == "string" and Gunsmith.Camo(name)
		if not c or Gunsmith.Hidden(c) or not OnlyFor.Allows(plr, c.def) then return nil, "there is no such camo" end
		return c.name, Career.CamoPrice(c.def), c.label
	end
	return nil, "that is not for sale"
end

-- Whether a gun or a camo is theirs. (A camo with no price is nobody's to
-- buy: a gun's level has it. True here.)
function API.Owns(plr, kind, name)
	if open() then return true end
	local cost
	if kind == "camo" then
		local c = Gunsmith.Camo(name)
		if not c then return false end
		name, cost = c.name, Career.CamoPrice(c.def)
	else
		name = ItemRegistry.BaseOf(name) or name
		cost = Career.GunPrice(name, ItemRegistry.Stats(name))
	end
	return Career.Owns(careerOf(plr), kind, name, cost)
end

function API.Buy(plr, kind, name)
	if open() then return false, "everything is open here" end
	local c = careerOf(plr)
	if not c then return false, "your save has not loaded yet" end
	local called, cost, label = goods(plr, kind, name)
	if not called then return false, cost end
	if not cost then return false, "a gun's level unlocks that one" end
	local ok, why = Career.Buy(c, kind, called, cost)
	if not ok then return false, why end
	Bought:Fire(plr, kind, called)
	sendAll(plr)
	Remote:FireClient(plr, "bought", kind, called, label)
	-- Saved in a moment, not at the next autosave; several at once are one.
	if not saveSoon[plr] and Registry.Save then
		saveSoon[plr] = true
		task.delay(SAVE_AFTER, function()
			if saveSoon[plr] and plr.Parent then Registry.Save.SaveNow(plr) end
			saveSoon[plr] = nil
		end)
	end
	return true
end

--=====================================================================
-- PRESTIGE, THE CLAN TAG, AND STARTING AGAIN
--=====================================================================

function API.Prestige(plr)
	local c = on() and careerOf(plr)
	if not c then return false, "not now" end
	local ok, why = Career.Prestige(c)
	if not ok then return false, why end
	show(plr)
	sendAll(plr)
	Remote:FireClient(plr, "prestige", c.prestige)
	Promoted:Fire(plr, 1, c.prestige)
	pcall(Glacier.ChatSystem, ("^3%s^9 is now ^5Prestige %d"):format((string.gsub(plr.DisplayName, "%^", "^^")), c.prestige))
	return true
end

-- A tag is seen by everyone: Roblox's text filter has to pass it as it is.
function API.SetTag(plr, text)
	local c = on() and careerOf(plr)
	if not c then return false, "not now" end
	local tag, why = Career.Tag(text, OnlyFor.IsDeveloper(plr))
	if not tag then return false, why end
	if tag ~= "" then
		local ok, passed = pcall(function()
			return TextService:FilterStringAsync(tag, plr.UserId):GetNonChatStringForBroadcastAsync()
		end)
		if not ok then return false, "it could not be checked just now: try again" end
		if passed ~= tag then return false, "Roblox's filter does not allow that one" end
		c = plr.Parent and careerOf(plr)      -- (that took a moment)
		if not c then return false, "not now" end
	end
	c.tag = tag
	show(plr)
	sendAll(plr)
	return true
end

-- All of their save gone, and them with it.
function API.Reset(plr)
	local save = Registry.Save
	if not save then return false, "not now" end
	local ok, why = save.WipePlayer(plr)
	if not ok then return false, why end
	unkept[plr], pending[plr], saveSoon[plr] = nil, nil, nil
	plr:Kick("Your account has been reset: everything you had here is gone. Join again to start over.")
	return true
end

--=====================================================================
-- HOW FAR A FRIEND IS
--=====================================================================

-- For the friends list and the party (Player/Standing): { id, r = rank, p =
-- prestige, k, d } of those here, of this player's friends and of their party;
-- { id } alone for one who has never played, or who cannot be looked up now. Of
-- somebody who is not here, as their save was last written; kept a while.
local CARD_FOR, CARD_AGAIN, CARDS_ASKED, CARDS_KEPT = 600, 30, 20, 500

local function cardOf(id, c)
	return { id = id, r = (Career.Rank(c.xp, c.prestige)), p = c.prestige, k = c.vs.k, d = c.vs.d }
end

local function mayKnow(plr, id)
	return Players:GetPlayerByUserId(id) ~= nil or Registry.Friends ~= nil and Registry.Friends.Is(plr, id)
		or Registry.Hub ~= nil and Registry.Hub.Together ~= nil and Registry.Hub.Together(plr, id)
end

function API.Cards(plr, ids)
	local out, seen = {}, {}
	for i, id in ipairs(type(ids) == "table" and ids or {}) do
		if i > CARDS_ASKED then break end
		if type(id) == "number" and id > 0 and id % 1 == 0 and not seen[id] and mayKnow(plr, id) then
			seen[id] = true
			local here, have = Players:GetPlayerByUserId(id), cards[id]
			local c = here and careerOf(here)
			if c then
				table.insert(out, cardOf(id, c))
			elseif have and os.clock() < have.till then
				table.insert(out, have.card)
			elseif Registry.Save and Registry.Save.Read then
				local data, why = Registry.Save.Read(id)
				local card = { id = id }
				if data and type(data[SECTION]) == "table" then card = cardOf(id, Career.Clean(copy(data[SECTION]))) end
				cardsKept += 1
				if cardsKept > CARDS_KEPT then
					table.clear(cards)
					cardsKept = 1
				end
				cards[id] = { card = card, till = os.clock() + ((data or why == "none") and CARD_FOR or CARD_AGAIN) }
				table.insert(out, card)
			end
		end
	end
	return out
end

Registry.Career = API

--=====================================================================
-- THE CLIENT
--=====================================================================

-- A bucket each: ten, one back a second.
local buckets = setmetatable({}, { __mode = "k" })
local function spare(plr)
	local t, now = buckets[plr], os.clock()
	if not t then
		t = { n = 10, at = now }
		buckets[plr] = t
	end
	t.n, t.at = math.min(10, t.n + (now - t.at)), now
	if t.n < 1 then return false end
	t.n -= 1
	return true
end

local looking = {}      -- [plr] = true: an answer about their friends is on its way

Remote.OnServerEvent:Connect(function(plr, op, a, b)
	if not spare(plr) then return Remote:FireClient(plr, "no", "one thing at a time") end
	local ok, why = true, nil
	if op == "get" then
		sendAll(plr)
	elseif op == "cards" then
		-- (One answer at a time: some of it may have to be read.)
		if looking[plr] then return end
		looking[plr] = true
		local okC, list = pcall(API.Cards, plr, a)
		looking[plr] = nil
		if okC and plr.Parent then Remote:FireClient(plr, "cards", list) end
	elseif op == "buy" then
		ok, why = API.Buy(plr, a, b)
	elseif op == "prestige" then
		ok, why = API.Prestige(plr)
	elseif op == "tag" then
		ok, why = API.SetTag(plr, type(a) == "string" and string.sub(a, 1, 32) or "")
		if ok then Remote:FireClient(plr, "tag") end
	elseif op == "reset" then
		-- Asked once: a code to say it again with, not at once and not late.
		local s = sure[plr]
		if type(a) == "string" and s and s.code == a then
			local since = os.clock() - s.at
			sure[plr] = nil
			if since < SURE_AFTER or since > SURE_FOR then
				ok, why = false, "ask for it again"
			else
				ok, why = API.Reset(plr)
			end
		elseif a == nil then
			sure[plr] = { code = HttpService:GenerateGUID(false), at = os.clock() }
			Remote:FireClient(plr, "sure", sure[plr].code, SURE_AFTER)
		end
	end
	if not ok then Remote:FireClient(plr, "no", why) end
end)

local function welcome(plr)
	local save = Registry.Save or Glacier.Await("Save", 30)
	if not (save and save.AwaitPlayer(plr, SECTION, 60) and plr.Parent) then return end
	local waiting = pending[plr] or {}
	pending[plr] = nil
	for _, p in ipairs(waiting) do API.Earn(plr, p[1], p[2], true) end
	show(plr)
	sendAll(plr)
end
Players.PlayerAdded:Connect(welcome)
for _, plr in ipairs(Players:GetPlayers()) do task.spawn(welcome, plr) end

Players.PlayerRemoving:Connect(function(plr)
	pending[plr], unkept[plr], saveSoon[plr], sure[plr], looking[plr] = nil, nil, nil, nil, nil
	cards[plr.UserId] = nil
end)

local function everyone()
	for _, plr in ipairs(Players:GetPlayers()) do show(plr) end
end
Config.OnChange("sv_career", everyone)
workspace:GetAttributeChangedSignal("GlacierCheated"):Connect(everyone)

--=====================================================================
-- THE CONSOLE
--=====================================================================

local function reply(ctx, text)
	if ctx and ctx.reply then ctx.reply(text) end
end

local function describe(plr)
	local c = careerOf(plr)
	if not c then return "your save has not loaded yet" end
	local rank, into, need, full = Career.Rank(c.xp, c.prestige)
	return ("prestige %d, rank %d (%s): %s\n%s credits"):format(c.prestige, rank, Career.RankName(c.prestige, rank),
		full and (Career.CanPrestige(c) and "full, ready to prestige" or "the top of it all")
			or ("%s / %s XP"):format(Career.Words(into), Career.Words(need)), Career.Words(c.credits))
end

local function command(name, args, cheat, help, run)
	Config.Command(name, {
		args = args, help = help, flag = cheat and FCVAR.REPLICATED + FCVAR.CHEAT or FCVAR.REPLICATED,
		run = function(ctx, ...)
			local plr = ctx.player
			if not plr then return false, "players only" end
			if not careerOf(plr) then return false, "your save has not loaded yet" end
			local ok, why = run(plr, ...)
			if ok == false then return false, why end
			reply(ctx, why or describe(plr))
			return true
		end,
	})
end

command("career", {}, false, "your rank, prestige and credits", function() return true end)
command("credits_give", { "number" }, true, "give yourself credits: credits_give 10000", function(plr, n) API.GiveCredits(plr, n) end)
command("rank_xp", { "number" }, true, "give yourself XP towards the next rank: rank_xp 5000", function(plr, n) API.GiveXP(plr, n) end)
command("rank_set", { "number", "number?" }, true, "be a rank (1 to 11), in a prestige (0 to 10): rank_set 11 10", function(plr, rank, prestige)
	local c = careerOf(plr)
	c.prestige = math.clamp(math.floor(tonumber(prestige) or c.prestige), 0, Career.Prestiges())
	c.xp = 0
	for r = 1, math.clamp(math.floor(tonumber(rank) or 1), 1, Career.Ranks()) - 1 do c.xp += Career.Need(c.prestige, r) end
	show(plr)
	sendAll(plr)
end)
command("buy", { "string", "string" }, false, "buy a gun or a camo with credits: buy gun ak47, buy camo Glitter", function(plr, kind, name)
	return API.Buy(plr, string.lower(kind), name)
end)
command("unbuy", {}, true, "forget everything you have bought (no credits back)", function(plr)
	local c = careerOf(plr)
	c.guns, c.camos = {}, {}
	sendAll(plr)
	return true, "you have bought nothing"
end)
command("clan_tag", { "string?" }, false, "up to four letters before your name: clan_tag ICE (nothing: none)", function(plr, tag)
	local ok, why = API.SetTag(plr, tag or "")
	return ok, ok and "your tag is set" or why
end)
