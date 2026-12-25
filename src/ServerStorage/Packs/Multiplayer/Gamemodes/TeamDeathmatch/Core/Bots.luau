-- ModuleScript: Bots (Multiplayer/Gamemodes/TeamDeathmatch/Core)
--
-- BOTS IN A MATCH: they fill it up while there are few players about, and go
-- as players come.
--
--   how many     BotRules.Want: made up to mp_bots in all (-1: the mode's
--                own, six a side), as many on each side. A player who joins
--                takes one's place. More players than mp_bots_most (4): none.
--   how good     mp_bots_level: easy, normal, hard or pro, all of them; or
--                mixed, at random with one pro on each side (Crew:Grade).
--   who          an offline friend of somebody playing, in their own avatar
--                (Glacier.OfflineFriend); with none to be had, BotKit makes one
--                up. Kit and classes of their own either way, and the same
--                few faces come and go in one server.
--   how they play  BotBrain, on an NPC's body (the kind "mp_bot").
--
-- A BOT IS ONE OF THE PLAYERS as far as the match goes. Core and the modes
-- keep it in the same lists, so it answers to what they ask of a Player:
-- Name, DisplayName, UserId (below 0), Parent (Players while it is in the
-- match), GetAttribute and SetAttribute. What they ask the engine about a
-- Player's body goes through Core.alive, Core.where and Core.body instead.
-- m:isBot(who) tells them apart (`bot` is true on one of these; a Player has
-- no such thing, and to ask it is an error).
--
-- Its row on the scoreboard is a ScoreBot's (tagged BOT, and saying so is
-- the point: nobody should have to wonder).

local CollectionService = game:GetService("CollectionService")
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local G        = require(ReplicatedStorage:WaitForChild("Glacier"))
local BotRules = require(script.Parent:WaitForChild("BotRules"))
local BotKit   = require(script.Parent:WaitForChild("BotKit"))
local BotBrain = require(script.Parent:WaitForChild("BotBrain"))
local Config   = G.Config

local Bots = { Rules = BotRules, Kit = BotKit }

local KIND = "mp_bot"
local FACES = 20            -- how many different ones a server makes
local FRIENDS_IN = 3         -- seconds the first of them wait for whose friends to be
local GIVE_UP = 5           -- seconds one too many waits to slip away unseen
local LONG = 1e6

local random = math.random
local function rand(lo, hi) return lo + (hi - lo) * random() end
local function xyz(v) return { x = v.X, y = v.Y, z = v.Z } end

local defined = false
local function define()
	if defined then return end
	defined = true
	G.DefineNPC(KIND, {
		displayName = "Bot",
		behavior = BotBrain,
		sides = true,
		health = 100, armor = 0,
		corpseTime = 5,       -- (every screen lays its own ragdoll: cl_ragdoll_time)
		walkSpeed = 15, runSpeed = 21, sprintSpeed = 27,
		sight = 220, fov = 110, hearing = 18, gunHearing = 90, memory = 5, alertRadius = 40,
		engageRange = 80, crouchRange = 45,
		retreatRange = 0, kiteRange = 0,
		roam = 40, inspectEvery = { 25, 70 }, drops = 14,
	})
end

-- What the scoreboard and the HUD are told of one.
local SHOWN = { MpScore = true, MpAssists = true, Kills = true, Deaths = true, MpBomb = true }

--=====================================================================
-- ONE OF THEM
--=====================================================================

local Bot = {}
Bot.__index = Bot

function Bot:GetAttribute(key) return self.attrs[key] end

function Bot:SetAttribute(key, value)
	if self.attrs[key] == value then return end
	self.attrs[key] = value
	if SHOWN[key] then self:Row() end
	if key == "MpBomb" and self.model then self.model:SetAttribute(key, value) end
end

function Bot:Row()
	if self.Parent == nil then return end
	local a = self.attrs
	pcall(G.ScoreBot, self.key, {
		DisplayName = self.DisplayName, Team = self.m.side[self], Dead = not self:Alive(),
		MpScore = a.MpScore or 0, MpAssists = a.MpAssists or 0, Kills = a.Kills or 0, Deaths = a.Deaths or 0,
		Rank = a.Rank, Prestige = a.Prestige, ClanTag = a.ClanTag, BotLevel = self.who.level or "",
	})
end

function Bot:Alive() return self.model ~= nil and G.Alive(self.model) end
function Bot:Position() return self.model and G.PositionOf(self.model) or nil end

-- Its body taken away, if it is on its feet. (A dead one lies where it is.)
function Bot:Gone()
	local model = self.model
	self.model, self.npc = nil, nil
	if model and G.Alive(model) then pcall(G.DespawnNPC, model) end
end

function Bot:Hold(on)
	self.held = on or nil
	if self.model then pcall(G.StunNPC, self.model, on and LONG or 0) end
end

-- What it plays this life with: one of its two classes, now and then the
-- other.
function Bot:Class()
	local who = self.who
	if #who.classes == 0 or (#who.classes < 2 and random() < 0.25) then
		local ok, class = pcall(BotKit.Class, random)
		if ok and class then
			table.insert(who.classes, class)
			who.at = #who.classes
		elseif not ok then
			warn("[Multiplayer] a bot has no class: " .. tostring(class))
		end
	elseif random() < 0.25 then
		who.at = random(#who.classes)
	end
	return who.classes[who.at or 1] or {}
end

-- In at a place (the middle of a player's hull, as Match:pickSpawn has it).
function Bot:Spawn(at)
	self:Gone()
	local class = self:Class()
	local gun = class.primary or class.secondary
	if not gun then return false, "there is nothing here for a bot to carry" end
	local skill, stats = self.who.skill, G.WeaponStats(gun)
	self.temper, self.turn = self.who.temper, skill.turn
	-- As fast on its feet as a player with that gun.
	local function pace(key, own)
		return (tonumber(Config.Get(key)) or own) * (tonumber(Config.Get("sv_movescale")) or 1)
	end
	local run = pace("sv_maxspeed", 22.7)
	local held = math.clamp((stats and tonumber(stats.maxPlayerSpeed) or 21) / (tonumber(Config.Get("sv_maxspeed")) or 22.7), 0.5, 1.1)
	local own = {
		displayName = self.DisplayName, look = self.who.look, wardrobe = self.who.wardrobe,
		carry = class.primary and class.secondary and { class.secondary } or false,
		engageRange = BotRules.SORTS[class.sort or "other"].range * rand(0.85, 1.15),
		walkSpeed = run * held * 0.6, runSpeed = run * held, sprintSpeed = math.max(pace("sv_sprintspeed", 29.1), run) * held,
		knife = { damage = skill.knifeDamage, range = 3.8, cooldown = 1.1, time = 0.5, model = class.melee },
	}
	for key, value in pairs(skill) do own[key] = value end
	own.turn, own.nades, own.knifeDamage = nil, nil, nil     -- (ours, not the engine's)
	if class.grenade and random() < skill.nades then
		own.grenades = { count = random() < 0.25 and 2 or 1, item = class.grenade, crowd = 1, min = 24, max = 60, cooldown = 14, first = { 5, 30 } }
	end
	define()
	local floor = self.crew:Floor(at.Position) or at.Position - Vector3.new(0, 3, 0)
	local model, npc = G.SpawnNPC(KIND, CFrame.new(floor) * (at - at.Position), {
		team = self.m.side[self], weapon = gun, own = own, brain = { bot = self },
	})
	if not model then return false, npc end
	self.model, self.npc = model, npc
	self.crew.of[model] = self
	model:SetAttribute("BotPlayer", true)
	model:SetAttribute("CareerPay", "bot")      -- what one is worth (CareerSettings.pay)
	for _, key in ipairs({ "Rank", "Prestige", "ClanTag" }) do model:SetAttribute(key, self.attrs[key]) end
	model:SetAttribute("Spectatable", true)
	model:SetAttribute("SpectateName", self.DisplayName)
	model:SetAttribute("SpectateId", self.UserId)   -- (the same one, each time it is back)
	if self.attrs.MpBomb then model:SetAttribute("MpBomb", true) end
	if self.held then pcall(G.StunNPC, model, LONG) end
	local side = self.m.side[self]
	local worn = BotKit.Worn(self.who, side, side == "FFA" and self.who.colour or self.m:colourOf(side))
	for point, template in pairs(worn) do
		pcall(G.WearOnBody, model, "kit_" .. point, template, { at = point, sound = "", jiggle = 0, frame = CFrame.identity, later = true })
	end
	pcall(G.RefreshBody, model)
	self:Row()
	return true
end

--=====================================================================
-- ALL OF THEM
--=====================================================================

local Crew = {}
Crew.__index = Crew

function Bots.New(match)
	return setmetatable({
		m = match, list = {}, faces = {}, made = 0, nextJoin = 0, extra = {},
		of = setmetatable({}, { __mode = "k" }),   -- [body] = the bot
	}, Crew)
end

-- Are there to be any at all, once somebody is playing?
function Crew:Wanted()
	local fill = tonumber(Config.Get("mp_bots")) or -1
	return fill ~= 0 and (tonumber(Config.Get("mp_bots_most")) or 4) > 0
end

function Crew:Of(model) return model and self.of[model] or nil end

function Crew:On(side)
	local out = {}
	for _, bot in ipairs(self.list) do
		if side == nil or self.m.side[bot] == side then table.insert(out, bot) end
	end
	return out
end

-- ---- coming and going -------------------------------------------------

-- Whether a bot may be this person now: made up, or a friend of somebody
-- here who is not playing.
local function free(who) return not who.friend or G.FriendOffline(who.friend) end

-- Have everybody's friends been looked up, for the first of them to be? A
-- moment, no more: then it goes by whoever is known.
function Crew:Known()
	if not self.known then
		self.since = self.since or os.clock()
		self.known = G.AwaitFriends(0) or os.clock() - self.since > FRIENDS_IN
	end
	return self.known
end

-- Somebody this server has seen before and who is not in now, or new: an
-- offline friend of one of the players before anybody made up.
function Crew:Somebody()
	local out, friends, names = {}, {}, {}
	for i = #self.faces, 1, -1 do
		local who = self.faces[i]
		if not who.busy and not free(who) then table.remove(self.faces, i) end
	end
	for _, who in ipairs(self.faces) do
		names[who.name] = true
		if who.friend then names[who.friend] = true end
		if not who.busy then table.insert(who.friend and friends or out, who) end
	end
	for _, plr in ipairs(Players:GetPlayers()) do names[plr.DisplayName] = true end
	local friend = #friends < FACES / 2 and G.OfflineFriend(names) or nil
	if not friend and #friends > 0 then return friends[random(#friends)] end
	if not friend and #self.faces >= FACES and #out > 0 then return out[random(#out)] end
	local who = BotKit.Someone(names, random, friend)
	who.colour = Color3.fromHSV(random(), 0.75, 0.9)
	table.insert(self.faces, who)
	return who
end

-- HOW GOOD EACH OF THEM IS (mp_bots_level; BotRules.Grade): mixed, one pro on
-- each side and the rest at random; or all of them alike. One who is on their
-- feet plays that life out as they are.
function Crew:Grade()
	local setting = string.lower(tostring(Config.Get("mp_bots_level") or "mixed"))
	local fresh = self.graded ~= nil and self.graded ~= setting
	self.graded = setting
	for _, side in ipairs(self.m.def.teams and { "CT", "T" } or { "FFA" }) do
		local on, levels = self:On(side), {}
		for i, bot in ipairs(on) do levels[i] = not fresh and bot.who.level or false end
		for i, level in ipairs(BotRules.Grade(levels, setting, random)) do
			local bot, who = on[i], on[i].who
			if who.level ~= level then
				who.level = level
				who.skill, who.temper = BotRules.Skill(level, random), BotRules.Temper(level, random)
				-- Its emblem is its level's: another level, another emblem (on its
				-- body from its next life on).
				who.rank, who.prestige = BotRules.Career(level, random)
				bot.attrs.Rank, bot.attrs.Prestige = who.rank, who.prestige
				bot:Row()
			end
		end
	end
end

-- One in, on this side. `later`: it comes in with everyone else.
function Crew:Join(side, later)
	local m = self.m
	local who = self:Somebody()
	who.busy = true
	self.made += 1
	local bot = setmetatable({
		bot = true, Name = who.name, DisplayName = who.name, UserId = -1000 - self.made, key = "mpbot_" .. self.made,
		Parent = Players, attrs = { MpScore = 0, MpAssists = 0, Kills = 0, Deaths = 0, ClanTag = who.tag },
		who = who, m = m, crew = self,
	}, Bot)
	m.side[bot] = side
	table.insert(self.list, bot)
	self:Grade()
	bot.attrs.Rank, bot.attrs.Prestige, bot.temper = who.rank, who.prestige, who.temper
	bot:Row()
	if not later and m:maySpawn(bot) then task.spawn(m.spawn, m, bot, m.at == "countdown") end
	return bot
end

function Crew:Leave(bot)
	local i = table.find(self.list, bot)
	if not i then return end
	table.remove(self.list, i)
	self.m:onLeft(bot)
	bot:Gone()
	bot.Parent = nil
	bot.who.busy = nil
	pcall(G.ScoreBot, bot.key, nil)
	self:Grade()
end

function Crew:Clear()
	for _, bot in ipairs(table.clone(self.list)) do self:Leave(bot) end
end

-- Over to the other side, as a player's `team` does it.
function Crew:Move(bot, side)
	local m = self.m
	if m.hooks.left then pcall(m.hooks.left, m, bot) end
	bot:Gone()
	m.side[bot] = side
	self:Grade()
	bot:Row()
	if m:maySpawn(bot) then m:back(bot, 1.5) end
end

-- Wedged somewhere for good: back at a spawn.
function Crew:Rescue(bot)
	local at = self.m:pickSpawn(bot)
	local floor = at and self:Floor(at.Position)
	if floor and bot.model then pcall(G.TeleportNPC, bot.model, floor) end
end

-- How many too many (or, below 0, too few) each side has.
function Crew:Off()
	local m = self.m
	local names = m.def.teams and { "CT", "T" } or { "FFA" }
	local humans = {}
	for _, side in ipairs(names) do humans[side] = #m:players(side) end
	local want = BotRules.Want({
		teams = m.def.teams, humans = humans,
		fill = tonumber(Config.Get("mp_bots")), most = tonumber(Config.Get("mp_bots_most")),
	})
	local off = {}
	for _, side in ipairs(names) do off[side] = #self:On(side) - want[side] end
	return off, names
end

-- Can any player see it go?
function Crew:Watched(bot)
	local at = bot:Alive() and bot:Position()
	if not at then return false end
	for _, plr in ipairs(self.m:players()) do
		local eye = G.IsAlive(plr) and G.PositionOf(plr, "player")
		if eye and (eye - at).Magnitude < 140 and self:Open(eye + Vector3.new(0, 1.5, 0), at) then return true end
	end
	return false
end

-- Who goes first: the dead, then one nobody is looking at, then whoever has
-- done least; its side's pro last.
function Crew:Spare(side)
	local best, bestCost, unseen = nil, math.huge, false
	for _, bot in ipairs(self:On(side)) do
		local seen = self:Watched(bot)
		local cost = (bot:Alive() and 1000 or 0) + (seen and 10000 or 0) + (bot.attrs.MpBomb and 500 or 0) + (bot.who.level == "pro" and 2000 or 0) + math.min(bot.attrs.MpScore or 0, 400)
		if cost < bestCost then best, bestCost, unseen = bot, cost, not seen end
	end
	return best, unseen
end

-- All the right number, now: before a match, when nobody is about to see.
function Crew:Fit()
	if #self.m:players() == 0 then return self:Clear() end
	while self:Wanted() and not self:Known() do task.wait(0.1) end
	for _, bot in ipairs(table.clone(self.list)) do
		if not free(bot.who) then self:Leave(bot) end
	end
	local off, names = self:Off()
	for _, side in ipairs(names) do
		for _ = 1, off[side] do
			local bot = self:Spare(side)
			local other = self.m.def.teams and self.m:other(side)
			if other and off[other] < 0 then
				off[other] += 1
				self.m.side[bot] = other
				bot:Gone()
				bot:Row()
			else
				self:Leave(bot)
			end
		end
	end
	self:Grade()
	for _, side in ipairs(names) do
		for _ = 1, -off[side] do self:Join(side, true) end
	end
end

-- Every quarter of a second: one in, or one out, as players do it -- not all
-- at once.
function Crew:Step()
	local m = self.m
	if #m:players() == 0 or m.at == "loading" or m.at == "problem" then
		if #self.list > 0 and #m:players() == 0 then self:Clear() end
		return
	end
	local t = os.clock()
	-- The friend one of them is comes in: not two of them.
	for _, bot in ipairs(self.list) do
		if bot.who.friend and Players:GetPlayerByUserId(bot.who.friend) then return self:Leave(bot) end
	end
	if self.graded and self.graded ~= string.lower(tostring(Config.Get("mp_bots_level") or "mixed")) then self:Grade() end
	local off, names = self:Off()
	-- (In a round, those still alive in it stay to the end of it.)
	local bound = m.def.rounds and m.at == "live"
	for _, side in ipairs(names) do
		if off[side] <= 0 then
			self.extra[side] = nil
		else
			self.extra[side] = self.extra[side] or t
			local bot, unseen = self:Spare(side)
			if bot and not (bound and bot:Alive()) and (unseen or t - self.extra[side] > GIVE_UP) then
				local other = m.def.teams and m:other(side)
				if other and off[other] < 0 then self:Move(bot, other) else self:Leave(bot) end
				return
			end
		end
	end
	if t < self.nextJoin or not self:Known() then return end
	for _, side in ipairs(names) do
		if off[side] < 0 then
			self:Join(side)
			self.nextJoin = t + (m.at == "live" and rand(0.8, 2.2) or rand(0.2, 0.6))
			return
		end
	end
end

-- ---- what they know of the map ----------------------------------------

local rays = RaycastParams.new()
rays.FilterType = Enum.RaycastFilterType.Exclude
rays.IgnoreWater = true

local function aim(list)
	rays.FilterDescendantsInstances = list
	return rays
end

-- What a line of sight or a step goes past: every body there is.
function Crew:Bodies()
	local out = { workspace:FindFirstChild("NPCs") }
	for _, plr in ipairs(Players:GetPlayers()) do
		local body = G.RawBody(plr)
		if body then table.insert(out, body) end
	end
	return out
end

function Crew:Open(from, to) return workspace:Raycast(from, to - from, aim(self:Bodies())) == nil end

-- The floor under a place, or nil.
function Crew:Floor(at)
	local hit = workspace:Raycast(at + Vector3.new(0, 1, 0), Vector3.new(0, -14, 0), aim(self:Bodies()))
	return hit and hit.Position or nil
end

-- Somewhere to stand `lo` to `hi` studs from `at`, on the same floor with
-- nothing in between; `at` itself when nowhere is.
function Crew:Near(at, lo, hi)
	local params = aim(self:Bodies())
	local base = at + Vector3.new(0, 2.5, 0)
	for _ = 1, 7 do
		local a, far = random() * math.pi * 2, rand(lo, hi)
		local out = Vector3.new(math.cos(a) * far, 0, math.sin(a) * far)
		if far > 0.5 and not workspace:Raycast(base, out * ((far + 1.5) / far), params) then
			local hit = workspace:Raycast(base + out, Vector3.new(0, -7, 0), params)
			if hit and hit.Normal.Y > 0.7 and math.abs(hit.Position.Y - at.Y) < 5 then return hit.Position end
		end
	end
	return at
end

-- The way it can see furthest, of a few: where somebody standing about
-- keeps an eye on. A point a way off in it.
function Crew:Outlook(at, toward)
	local eye, params = at + Vector3.new(0, 4.5, 0), aim(self:Bodies())
	local best, far = nil, -1
	for i = 1, 4 do
		local a = random() * math.pi * 2
		if toward and i <= 2 then
			local d = toward - at
			a = math.atan2(d.Z, d.X) + rand(-0.7, 0.7)
		end
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local hit = workspace:Raycast(eye, dir * 120, params)
		local n = hit and hit.Distance or 120
		if n > far then best, far = eye + dir * 20, n end
	end
	return best
end

-- Everywhere worth going to look: the spawns and the objectives.
function Crew:Points()
	if self.points then return self.points end
	local out = {}
	local function add(part, side)
		local p = xyz(part.Position)
		p.at, p.side = part.Position, side
		for _, q in ipairs(out) do
			if BotRules.Apart(p, q) < 14 and math.abs(p.y - q.y) < 6 then return end
		end
		table.insert(out, p)
	end
	for _, tag in ipairs({ "mp_hardpoint", "mp_flag", "mp_bombsite" }) do
		for _, part in ipairs(CollectionService:GetTagged(tag)) do
			if part:IsA("BasePart") and part:IsDescendantOf(workspace) then add(part) end
		end
	end
	for _, spot in ipairs(self.m.spots) do add(spot.part, spot.side) end
	self.points = out
	return out
end

-- A new map: all that looked at again.
function Crew:NewMap() self.points, self.loud, self.plan = nil, nil, nil end

-- NOISE: a fight, or a kill, heard across the map; and the last one within
-- earshot of a place, or nil.
function Crew:Noise(at)
	self.loud = { at = at, when = os.clock() }
end

function Crew:Loud(from)
	local loud = self.loud
	if not loud or os.clock() - loud.when > 9 then return nil end
	local d = (loud.at - from).Magnitude
	return d > 20 and d < 170 and loud.at or nil
end

-- How many of a bot's side (itself aside) are off to each thing: by the
-- `key` of what they are doing.
function Crew:Taken(bot, prefix)
	local out = {}
	for _, other in ipairs(self:On(self.m.side[bot])) do
		local job = other ~= bot and other:Alive() and other.job
		if job and job.kind == prefix and job.index then out[job.index] = (out[job.index] or 0) + 1 end
	end
	return out
end

-- The living bot of a side nearest a place.
function Crew:Nearest(side, at)
	local best, near = nil, math.huge
	for _, bot in ipairs(self:On(side)) do
		local p = bot:Alive() and bot:Position()
		local d = p and (p - at).Magnitude
		if d and d < near then best, near = bot, d end
	end
	return best, near
end

-- SEARCH AND DESTROY, for this round: the site the attackers go for, and
-- which one each defender keeps.
function Crew:Plan()
	local m = self.m
	local plan = self.plan
	if not plan or plan.round ~= m.round then
		plan = { round = m.round, site = random(math.max(#m.sites, 1)), posts = BotRules.Posts(self:On(m:other(m.attackers)), #m.sites, random) }
		self.plan = plan
	end
	return plan
end

return Bots
