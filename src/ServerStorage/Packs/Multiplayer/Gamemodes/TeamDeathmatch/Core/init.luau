-- ModuleScript: Core (Multiplayer/Gamemodes/TeamDeathmatch)
--
-- A MULTIPLAYER MATCH, whichever mode: who is on which side, where they come
-- in, the countdown, the score and the clock, respawns, the end and the next
-- map. A mode is a few functions on top (its own module beside
-- TeamDeathmatch); the sums are in Rules, inside this.
--
--   WAITING     until there are enough players (mp_minPlayers; one is enough
--               in Studio and in somebody's own game): run about, nothing
--               counts
--   COUNTDOWN   everyone put in on their side, held (mp_countdown); those who
--               have not picked a class for this match do so now (mp_pickclass)
--   LIVE        until the score or the clock says so
--   FINAL       the kill that won it, or the last of a round, in slow motion
--               (Glacier.SlowMotion; sv_slowmo 0: none), before who won is said
--   OVER        who won, the scoreboard, then the next map of the rotation
--               (Glacier.MatchMaps, for a match the hub made)
--
-- MAPS (docs/HUB.md; Dev Tools > Hooks > Multiplayer makes them): players
-- come in at spawn_CT and spawn_T parts, spawn_FFA for free for all, or
-- spawn_any for anyone; Hardpoint needs mp_hardpoint zones, Domination
-- mp_flag zones, Search and Destroy mp_bombsite things. The map's DisplayName, TeamCT
-- and TeamT attributes name it and its two sides.
--
-- DEAD, you look through the eyes of whoever got you (Player/Spectate, by the
-- SpectateOnly attribute) until you are back: when you ask, once the mode's
-- delay is over, or by yourself after mp_respawnauto. In a mode with rounds
-- you watch your own side, and nobody else.
--
-- WHAT PLAYERS SEE is drawn by the pack's system (Systems/Multiplayer) from
-- ReplicatedStorage.MultiplayerMatch, kept here: Mode, Label, Goal, Phase,
-- Until (server time), Limit, ScoreCT, ScoreT, Round, Attackers, Winner,
-- Why... and an entry for each objective in it. Things that happen once (a
-- kill, points) go over the MultiplayerEvent remote.
--
-- Core.Mode(id, hooks) makes the module GamemodeServer runs. hooks, all
-- optional, are given the match `m` (its functions are below):
--   begin(m)     the map is up and a match starts: find the objectives
--   step(m, dt)  ten times a second while it is live
--   killed(m, victim, killer, head)   in the match both; killer nil for a fall
--   left(m, plr) somebody went, or changed sides
--   play(m)      in place of the usual run of a match (rounds): returns who
--                won and why, or nil if everyone left
--   clear(m)     take down what you put up
--
-- BOTS (Bots, inside this) make up the numbers while there are few players.
-- `plr`, in all of this and in the modes, may be one: it has a player's
-- names and attributes, and m:where(plr), m:alive(plr) and m:body(plr) ask
-- after its body as after a player's. m:isBot(plr) says which it is (never
-- plr.bot: on a real Player that is an error). Where only real players will do, it is
-- m:players(); m:everyone() is both.

local CollectionService = game:GetService("CollectionService")
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local Teams             = game:GetService("Teams")

local G            = require(ReplicatedStorage:WaitForChild("Glacier"))
local Modules      = ReplicatedStorage:WaitForChild("GlacierModules")
local ItemRegistry = require(Modules:WaitForChild("ItemRegistry"))
local HubLogic     = require(Modules:WaitForChild("HubLogic"))
local Emblems      = require(Modules:WaitForChild("Emblems"))
local Medals       = require(Modules:WaitForChild("Medals"))
local Rules        = require(script:WaitForChild("Rules"))
local Bots         = require(script:WaitForChild("Bots"))
local Config       = G.Config

local Core = { Rules = Rules }

local SIDES = { "CT", "T" }
local SOURCE = "multiplayer"     -- whose modifiers these are
local STEP = 0.1
local MEND = 40                  -- health back a second, once it starts (mp_regen)
local OVER_FOR = 12              -- seconds of who won
local WARMUP_RESPAWN = 2
local FULL_PAY = 300            -- seconds in a match that are worth all of what one pays (CareerSettings)
local LAST_CALL = 1.5            -- seconds before it starts, those still picking a class go in with their last
local TO_PICK = 4                -- and a countdown shorter than this asks nobody
local APART = 0.05               -- seconds between one bot's body and the next, when all of them come at once
local EMPTY_FOR = 30             -- a side with nobody on it this long has lost

-- What the engine is set to while a match runs, put back after.
local SETTINGS = {
	mp_autorespawn = false, mp_respawn = false, mp_respawn_on_mapchange = false, mp_coop = false,
	sv_gunsmith = false,      -- guns come as your classes have them, not changed mid-match
	sv_attachments = false,

	-- THE FEEL: Zombies' (its SETTINGS), and what Black Ops' multiplayer has
	-- on top. In its units: a run of 190 forwards, 0.8 of that sideways and
	-- 0.7 back, a sprint 1.5 times it for four seconds, 39 high in a jump.
	mp_shiftsprint = 1,       -- Shift sprints, Alt sneaks, for everyone
	sv_movescale = 0.8,
	sv_sprintspeed = 34,
	sv_sprint_time = 4,
	sv_sprint_recharge = 2.5,
	sv_sprint_min = 1,
	sv_sprint_cancel = true,  -- firing or aiming ends a sprint
	sv_sprint_outtime = 0.2,  -- and the gun takes this long to come up
	sv_backspeed = 0.7,
	sv_sidespeed = 0.8,
	sv_duckspeed = 14.5,
	mv_proneSpeed = 5,
	sv_jump_impulse = 22.7,
	sv_accelerate = 8,
	sv_friction = 5,
	sv_airaccelerate = 3,
	sv_falldamage_safe = 41,
	sv_falldamage_fatal = 63,
	sv_tagging = 0.9,         -- a hit hardly slows you; it knocks your view (sv_flinch)
	sv_tagging_time = 0.25,
	-- Aiming: every gun down its sights, slower on your feet, and rounds go
	-- where the sights are. From the hip they spread (Balance).
	sv_ads = true,
	sv_ads_movespeed = 0.5,
	weapon_spread_ads_scale = 0,
	-- Any two guns, one swapped for one on the floor, and grenades in a
	-- pocket off the hotbar (G).
	mp_slotrules = "free",
	mp_slots = 3,
	mp_slots_shown = 2,
	sv_select_empty = false,
	-- A dozen of them dying over and over: what they drop does not pile up.
	sv_pickupLifetime = 25,
	sv_pickupMax = 12,
}
local GUNS = "Multiplayer"   -- what Balance's numbers are applied as

-- The weapon numbers `id` is played with: { [weapon] = { field = value } }.
-- Every mode has TeamDeathmatch's Balance; a mode with a Balance module of
-- its own, beside its code, has what is in it over that.
function Core.Balance(id)
	local out = {}
	local modes = script.Parent.Parent
	local own = id ~= "TeamDeathmatch" and modes and modes:FindFirstChild(id) or nil
	for _, holder in ipairs({ script.Parent, own }) do
		local mod = holder:FindFirstChild("Balance")
		local ok, profile = false, nil
		if mod and mod:IsA("ModuleScript") then ok, profile = pcall(require, mod) end
		for gun, fields in pairs(ok and type(profile) == "table" and profile or {}) do
			local all = out[gun] or {}
			for key, value in pairs(type(fields) == "table" and fields or {}) do all[key] = value end
			out[gun] = all
		end
	end
	return out
end

local TEAM_LOOKS = {
	CT = { label = "Northwatch", colour = BrickColor.new("Electric blue") },
	T = { label = "Redline", colour = BrickColor.new("Bright red") },
	FFA = { label = "Free for all", colour = BrickColor.new("Bright orange") },
	Spectator = { colour = BrickColor.new("Medium stone grey") },
}

local function team(name, label)
	local t = Teams:FindFirstChild(name)
	if not t then
		t = Instance.new("Team")
		t.Name = name
		t.TeamColor = TEAM_LOOKS[name].colour
		t.Parent = Teams
	end
	t.AutoAssignable = false
	t:SetAttribute("Label", label or TEAM_LOOKS[name].label)
	return t
end

local function now() return workspace:GetServerTimeNow() end

local function number(key, own)
	local v = tonumber(Config.Get(key))
	if v == nil or v < 0 or (key == "mp_scorelimit" and v == 0) then return own end
	return v
end

-- A bot, or a player? Never `plr.bot`: a Player is an Instance, and asking one
-- for something it does not have is an error, which stops whatever asked.
local function isBot(who) return typeof(who) == "table" and who.bot == true end

local function xyz(v) return { x = v.X, y = v.Y, z = v.Z } end

-- Parts with this tag in the map that is up.
local function tagged(name)
	local out = {}
	for _, inst in ipairs(CollectionService:GetTagged(name)) do
		if inst:IsA("BasePart") and inst:IsDescendantOf(workspace) then table.insert(out, inst) end
	end
	return out
end

-- By their `key` attribute (a number or a word), then by name.
local function sorted(parts, key)
	table.sort(parts, function(a, b)
		local x, y = a:GetAttribute(key), b:GetAttribute(key)
		local nx, ny = tonumber(x), tonumber(y)
		if nx and ny and nx ~= ny then return nx < ny end
		if (nx ~= nil) ~= (ny ~= nil) then return nx ~= nil end
		if not nx and x ~= nil and y ~= nil and tostring(x) ~= tostring(y) then return tostring(x) < tostring(y) end
		if (x ~= nil) ~= (y ~= nil) then return x ~= nil end
		return a.Name < b.Name
	end)
	return parts
end

local function weaponLabel(class)
	if not class then return nil end
	local stats = ItemRegistry.Stats(class)
	local name = type(stats) == "table" and (stats.displayName or stats.name)
	return type(name) == "string" and name ~= "" and name or tostring(class)
end

local CAUSES = { melee = "KNIFE", explosion = "BLAST", bomb = "THE BOMB", fall = "FELL", fire = "BURNED" }

--=====================================================================
-- THE MATCH
--=====================================================================

local Match = {}
Match.__index = Match

function Match:set(name, value)
	if self.state:GetAttribute(name) ~= value then self.state:SetAttribute(name, value) end
end

function Match:phase(name, seconds)
	self.at = name
	self.till = seconds and now() + seconds or nil
	self:set("Until", self.till)
	self:set("Phase", name)
	self:tell()
end

function Match:tellEvent(plr, ...)
	if plr and isBot(plr) then return end
	if plr then self.event:FireClient(plr, ...) else self.event:FireAllClients(...) end
end

-- What the server browser says of it (HubServer sends it when it changes).
function Match:tell()
	local sides = self:sides()
	local rounds = self.def.rounds and self.round or nil
	local text = Rules.Status(self.at, sides, rounds)
	local late = self.at == "over" or (self.at == "final" and not rounds)
		or (self.at == "live" and not rounds and Rules.Late(sides, self.limit, self.till and self.till - now(), self.minutes * 60))
		or (rounds ~= nil and rounds > 0 and sides[1].score >= self.limit - 1 and sides[2].score >= self.limit - 1)
	if text ~= self.told or late ~= self.toldLate then
		self.told, self.toldLate = text, late
		pcall(G.MatchStatus, { text = text, late = late or nil })
	end
end

-- ---- who is in it ------------------------------------------------------

-- A player's body, or a bot's: whether it is on its feet, where it is, and
-- what the engine knows it by (a Player; an NPC's model, nil when it has
-- none).
local function alive(plr)
	if isBot(plr) then return plr:Alive() end
	return G.IsAlive(plr)
end
local function where(plr)
	if isBot(plr) then return plr:Position() end
	return G.PositionOf(plr, "player")
end
local function body(plr)
	if isBot(plr) then return plr.model end
	return plr
end
function Match:isBot(plr) return isBot(plr) end
function Match:alive(plr) return alive(plr) end
function Match:where(plr) return where(plr) end
function Match:body(plr) return body(plr) end

-- Who in the match a body, a model or a player is; nil for anyone else.
function Match:who(x)
	local who, kind = G.Identify(x)
	if kind == "player" then return who and self.inside[who] and who or nil end
	return self.crew:Of(who) or self.crew:Of(x)
end

-- Still in it? (A bot that has left has no Parent.)
function Match:isIn(plr)
	return plr.Parent == Players and (isBot(plr) or self.inside[plr] ~= nil)
end

-- Every player who has come in from the menu, still here.
function Match:players(side)
	local out = {}
	for plr in pairs(self.inside) do
		if plr.Parent == Players and (side == nil or self.side[plr] == side) then table.insert(out, plr) end
	end
	return out
end

-- And the bots with them.
function Match:everyone(side)
	local out = self:players(side)
	for _, bot in ipairs(self.crew:On(side)) do table.insert(out, bot) end
	return out
end

function Match:living(side)
	local out = {}
	for _, plr in ipairs(self:everyone(side)) do
		if alive(plr) then table.insert(out, plr) end
	end
	return out
end

function Match:other(side) return side == "CT" and "T" or "CT" end

-- Whose spawns a side comes in at: its own, or in Search and Destroy the
-- attackers' (spawn_T) for whoever is attacking.
function Match:spawnSide(side)
	if self.attackers then return side == self.attackers and "T" or "CT" end
	return side
end

function Match:sides()
	if self.def.teams then
		return { { name = "CT", score = self.score.CT }, { name = "T", score = self.score.T } }
	end
	local out = {}
	for _, plr in ipairs(self:everyone()) do table.insert(out, { name = plr, score = self.kills[plr] or 0 }) end
	return out
end

-- How many are on each side; and how many of them are players, which is
-- what players are shared out by (the bots make up the rest).
function Match:counts()
	return { CT = #self:everyone("CT"), T = #self:everyone("T") }
end
function Match:people()
	return { CT = #self:players("CT"), T = #self:players("T") }
end

-- Those of this one's party who are in it, on each side; and how many players a
-- side can have.
function Match:mates(plr)
	local out, party = { CT = 0, T = 0 }, G.PartyOf(plr)
	if party then
		for _, side in ipairs(SIDES) do
			for _, other in ipairs(self:players(side)) do
				if other ~= plr and G.PartyOf(other) == party then out[side] += 1 end
			end
		end
	end
	return out
end
function Match:seats()
	local m = G.Match()
	return math.max(math.ceil((m and tonumber(m.x) or Players.MaxPlayers) / 2), 1)
end

function Match:assign(plr)
	if isBot(plr) then return end   -- (Bots has put it where it is wanted.)
	if not self.def.teams then
		self.side[plr] = "FFA"
	else
		local side = self.side[plr]
		if side ~= "CT" and side ~= "T" then
			-- (With their party, if any of it is in already.)
			self.side[plr] = Rules.PartySide(SIDES, self:mates(plr), self:people(), self:seats())
				or Rules.PickTeam(SIDES, self:people(), self.score, math.random())
		elseif Config.Get("mp_autoteambalance") ~= false and not self.def.rounds and self.at == "live" then
			-- Two more on this side than on that: they go over.
			-- (Not away from their party: the bots make up the other side.)
			local n = self:people()
			if n[side] - n[self:other(side)] >= 2 and self:mates(plr)[side] == 0 then
				self.side[plr] = self:other(side)
				self:tellEvent(plr, "say", "TEAMS BALANCED", "You are now with " .. self:teamLabel(self.side[plr]))
			end
		end
	end
	plr.Team = self.team[self.side[plr]]
end

function Match:teamLabel(side)
	return self.team[side] and self.team[side]:GetAttribute("Label") or tostring(side)
end

function Match:colourOf(side)
	return self.team[side] and self.team[side].TeamColor.Color or Color3.new(1, 1, 1)
end

function Match:setting(key) return Config.Get(key) end

-- ---- score -------------------------------------------------------------

function Match:add(side, n)
	if n == 0 or not self.score[side] then return end
	self.score[side] += n
	self:set("Score" .. side, self.score[side])
	self:tell()
end

-- Points for a player: their column on the scoreboard, and a word on their
-- screen (why). `quiet`: just the points.
function Match:points(plr, n, why, quiet)
	if not plr or plr.Parent ~= Players then return end
	plr:SetAttribute("MpScore", (tonumber(plr:GetAttribute("MpScore")) or 0) + n)
	if not quiet then self:tellEvent(plr, "points", n, why) end
	-- (Their career: a kill has paid for itself.)
	if not isBot(plr) and why ~= "KILL" and why ~= "HEADSHOT" then
		if why == "ASSIST" then pcall(G.CareerEarn, plr, "assist") else pcall(G.CareerEarn, plr, "objective", n) end
	end
end

-- A medal (Glacier.Medal), for a player: bots win none.
function Match:medal(plr, what, note)
	if plr and not isBot(plr) and plr.Parent == Players then pcall(G.Medal, plr, what, note) end
end

-- What killing `plr` has won `killer` (nil: nobody's kill, or a mate's), as
-- it was done. Asked of every death in a live match: streaks end with them.
function Match:medalsFor(killer, plr, cause, head)
	-- (The bomb's own blast is nobody's skill with a gun.)
	if cause == "bomb" then killer = nil end
	local how = { t = os.clock(), head = head, melee = cause == "melee", blast = cause == "explosion" }
	if killer and not isBot(killer) then
		local from, to = where(killer), where(plr)
		how.distance = from and to and (from - to).Magnitude or nil
		local mine = G.PuppetOf(killer)
		local hp, most = mine and tonumber(mine:GetAttribute("Health")), mine and tonumber(mine:GetAttribute("MaxHealth"))
		how.health = hp and most and most > 0 and hp / most or nil
	end
	for _, id in ipairs(self.medals:Kill(killer, plr, how)) do
		-- A STREAK PAYS as well: the medal says how much. Half when it was a
		-- bot that made it, as a bot is worth half of a player.
		local bonus, note = Medals.Get(id).xp, nil
		if bonus and not isBot(killer) then
			local ok, got = pcall(G.CareerEarn, killer, "medal", bonus * (isBot(plr) and 0.5 or 1))
			if ok and got and got > 0 then note = ("+%d XP"):format(got) end
		end
		self:medal(killer, id, note)
	end
	if not killer then return end
	-- AN OBJECTIVE FOUGHT OVER: they stood in one of yours, or you do; or it
	-- was theirs, and they stood in it.
	local side = self.side[killer]
	local function at(who)
		local zone = who:GetAttribute("MpZone")
		return zone and self.state:FindFirstChild(zone) or nil
	end
	local theirs, mine = at(plr), at(killer)
	local held = theirs or mine
	local owner = held and held:GetAttribute("Owner")
	if owner == side then
		self:medal(killer, "defender")
	elseif theirs and owner and owner == self.side[plr] then
		self:medal(killer, "assault")
	end
end

function Match:bump(plr, key)
	if plr and plr.Parent == Players then plr:SetAttribute(key, (tonumber(plr:GetAttribute(key)) or 0) + 1) end
end

-- ---- objectives --------------------------------------------------------

-- An entry the HUD draws: a zone or a thing on the map. Its attributes are
-- what is known of it (Kind, Letter, At, Frame, Size, Owner, Taking,
-- Progress, Contested, Active...).
function Match:objective(name, props)
	local entry = self.state:FindFirstChild(name)
	if not entry then
		entry = Instance.new("Configuration")
		entry.Name = name
	end
	for key, value in pairs(props or {}) do entry:SetAttribute(key, value) end
	entry.Parent = self.state
	return entry
end

function Match:zone(name, part, props)
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
	part.Transparency, part.CastShadow = 1, false
	props.At, props.Frame, props.Size = part.Position, part.CFrame, part.Size
	return self:objective(name, props)
end

function Match:mark(entry, key, value)
	if entry:GetAttribute(key) ~= value then entry:SetAttribute(key, value) end
end

function Match:clearObjectives()
	for _, entry in ipairs(self.state:GetChildren()) do entry:Destroy() end
	for plr in pairs(self.inside) do plr:SetAttribute("MpZone", nil) end
end

-- Who is standing in a zone: { [side] = how many } and the players.
function Match:inZone(part, living)
	local counts, who = {}, {}
	for _, plr in ipairs(living) do
		local at = where(plr)
		if at then
			local p, s = part.CFrame:PointToObjectSpace(at), part.Size
			if Rules.Inside(p.X, p.Y, p.Z, s.X, s.Y, s.Z) then
				local side = self.side[plr]
				counts[side] = (counts[side] or 0) + 1
				table.insert(who, plr)
			end
		end
	end
	return counts, who
end

-- ---- spawning ----------------------------------------------------------

local sight = RaycastParams.new()
sight.FilterType = Enum.RaycastFilterType.Exclude
sight.IgnoreWater = true

function Match:findSpawns()
	self.spots = {}
	local function from(name, side)
		for _, part in ipairs(tagged(name)) do
			local spot = xyz(part.Position)
			spot.part, spot.side = part, side
			table.insert(self.spots, spot)
		end
	end
	if self.def.teams then
		from("spawn_CT", "CT")
		from("spawn_T", "T")
	else
		from("spawn_FFA")
		-- (No spawns of its own: every other there is.)
		if #self.spots == 0 then
			from("spawn_CT")
			from("spawn_T")
		end
	end
	from("spawn_any")
	return #self.spots
end

function Match:pickSpawn(plr, first)
	local mine = self.side[plr]
	local friends, enemies, eyes = {}, {}, {}
	for _, p in ipairs(self:living()) do
		local at = p ~= plr and where(p)
		if at then
			if mine ~= "FFA" and self.side[p] == mine then
				table.insert(friends, xyz(at))
			else
				table.insert(enemies, xyz(at))
				table.insert(eyes, at + Vector3.new(0, 1.5, 0))
			end
		end
	end
	local ignore = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local body = G.RawBody(p)
		if body then table.insert(ignore, body) end
	end
	table.insert(ignore, workspace:FindFirstChild("NPCs"))
	sight.FilterDescendantsInstances = ignore
	for _, spot in ipairs(self.spots) do
		spot.seen, spot.hot = false, false
		if not first then
			local at = spot.part.Position + Vector3.new(0, 4, 0)
			for _, eye in ipairs(eyes) do
				if (eye - at).Magnitude < 160 and not workspace:Raycast(eye, at - eye, sight) then
					spot.seen = true
					break
				end
			end
			for _, zone in ipairs(self.hot or {}) do
				if (zone.Position - spot.part.Position).Magnitude < 40 then spot.hot = true end
			end
		end
	end
	local i = Rules.PickSpawn(self.spots, self:spawnSide(mine), friends, enemies, now(), first, math.random)
	local spot = i and self.spots[i]
	if not spot then return nil end
	spot.used = now()
	local look = spot.part.CFrame.LookVector
	local level = Vector3.new(look.X, 0, look.Z)
	level = level.Magnitude > 1e-3 and level.Unit or Vector3.new(0, 0, -1)
	local from = spot.part.Position + Vector3.new(0, tonumber(Config.Get("sv_spawnHeight")) or 3.5, 0)
	return CFrame.lookAt(from, from + level)
end

local function holdStill(plr, on)
	if isBot(plr) then return plr:Hold(on) end
	pcall(G.SetModifier, plr, SOURCE, "Frozen", on or nil)
	pcall(G.SetModifier, plr, SOURCE, "HoldFire", on or nil)
end
Match.holdStill = function(_, plr, on) holdStill(plr, on) end

local function shelter(plr, on)
	local ok, puppet = true, isBot(plr) and plr.model or nil
	if not isBot(plr) then ok, puppet = pcall(G.PuppetOf, plr) end
	if ok and puppet then puppet:SetAttribute("Sheltered", on or nil) end
end

-- WHICH CLASS FIRST (mp_pickclass): asked once a match, on the way in, and
-- whenever somebody asks to go in from the menu. They are spawned when they
-- say (Match:chosen), or when it starts, with the one they had.
function Match:ask(plr)
	if isBot(plr) or Config.Get("mp_pickclass") == false then return false end
	local ok, up = pcall(G.PickClass, plr, "mp", self.at == "countdown" and self.till and self.till - LAST_CALL or nil)
	if not (ok and up) then
		if not ok then warn("[Multiplayer] no class screen: " .. tostring(up)) end
		return false
	end
	self.asking[plr] = true
	return true
end

-- The screen is up: the server's asking, or theirs while they were dead.
local function isPicking(plr) return not isBot(plr) and plr:GetAttribute("PickingClass") == true end

-- `index` nil: they went back without. Put up in the menu, that is where they
-- are; while dead, they are due back in.
function Match:chosen(plr, index)
	local asked, due = self.asking[plr], self.due[plr]
	self.due[plr] = nil
	if index then
		self.asking[plr] = nil
		self.picked[plr] = true
	end
	if alive(plr) then return end
	if (index and asked) or due then
		self:goIn(plr)
	elseif index then
		self:comeBack(plr)   -- (Picked while dead: that is asking to be back in, too.)
	end
end

function Match:spawn(plr, first)
	if not self.on or self.pending[plr] or plr.Parent ~= Players then return false end
	self.pending[plr] = true
	self.asking[plr], self.due[plr] = nil, nil
	self:assign(plr)
	local at = self:pickSpawn(plr, first)
	local ok, why = false, "this map has no spawns"
	if at then
		local called, a, b
		if isBot(plr) then called, a, b = pcall(plr.Spawn, plr, at) else called, a, b = pcall(G.Spawn, plr, at) end
		ok, why = called and a, called and b or a
	end
	self.pending[plr] = nil
	if not self.on or plr.Parent ~= Players then return false end
	if not ok then
		warn(("[Multiplayer] %s could not spawn: %s"):format(plr.Name, tostring(why)))
		if not isBot(plr) then G.Tell(plr, "[spawn] could not spawn: " .. tostring(why), true) end
		self:back(plr, 3)
		return false
	end
	self.deadUntil[plr] = nil
	self.hurt[plr] = nil
	for _, key in ipairs({ "MpBack", "MpAuto", "SpectateOnly" }) do plr:SetAttribute(key, nil) end
	-- (Spawning takes a moment: a countdown may have begun or ended in it.)
	local held = self.at == "countdown" or self.at == "over" or self.at == "final"
	holdStill(plr, held)
	local shield = tonumber(Config.Get("mp_spawnshield")) or 0
	if held or shield > 0 then
		shelter(plr, true)
		if not held then self.shieldUntil[plr] = now() + shield end
	end
	if isBot(plr) then return true end   -- (It came with its class.)
	local gave, err = pcall(G.GiveClass, plr, { knife = true })
	if not gave then warn("[Multiplayer] no class for " .. plr.Name .. ": " .. tostring(err)) end
	self.showJoin:FireClient(plr, false)
	return true
end

function Match:unshield(plr)
	if self.shieldUntil[plr] then
		self.shieldUntil[plr] = nil
		shelter(plr, false)
	end
end

-- Can they come in right now? If not, why.
function Match:maySpawn(plr)
	if self.at == "waiting" or self.at == "countdown" then return true end
	if self.at == "over" or (self.at == "final" and not self.def.rounds) then return false, "The next match starts in a moment" end
	if self.at == "problem" then return false, self.state:GetAttribute("Why") end
	if self.def.rounds then return false, "You are in from the next round" end
	local till = self.deadUntil[plr]
	if till and till > now() + 0.05 then return false, nil end
	return true
end

-- Back in once they have been dead long enough. With `auto`, more seconds than
-- that: from the first on when they ask (Match:comeBack), at the second anyway.
function Match:back(plr, seconds, auto)
	local till = now() + seconds
	auto = auto and auto > seconds and auto or nil
	self.deadUntil[plr], self.eager[plr] = till, nil
	plr:SetAttribute("MpBack", till)
	plr:SetAttribute("MpAuto", auto and now() + auto or nil)
	local function bring()
		if not self.on or self.deadUntil[plr] ~= till or not self:isIn(plr) or alive(plr) then return end
		self.deadUntil[plr] = nil
		-- (In the middle of changing class: when they are done.)
		if isPicking(plr) then
			self.due[plr] = true
		elseif self:maySpawn(plr) then
			self:spawn(plr)
		end
	end
	if auto then
		task.delay(seconds, function()
			if self.eager[plr] and not isPicking(plr) then bring() end
		end)
	end
	task.delay(auto or seconds, bring)
end

-- RESPAWN, asked for by someone dead: now, or as soon as they may.
function Match:comeBack(plr)
	local till = self.deadUntil[plr]
	if not till or not self.inside[plr] or self.pending[plr] or alive(plr) then return end
	if till > now() then
		self.eager[plr] = true
	elseif not isPicking(plr) and self:maySpawn(plr) then
		self:spawn(plr)
	end
end

-- JOIN: which class, and then out of the menu and into the match.
function Match:deploy(plr)
	if not self.on then return end
	if not G.IsAlive(plr) and self:ask(plr) then return end
	self:goIn(plr)
end

function Match:goIn(plr)
	if not self.on then return end
	if not self.inside[plr] then
		self.inside[plr] = os.clock()
		self:assign(plr)
	end
	if G.IsAlive(plr) then
		self.showJoin:FireClient(plr, false)
		return
	end
	local may, why = self:maySpawn(plr)
	if may then
		self:spawn(plr, self.at == "countdown")
	else
		self.showJoin:FireClient(plr, false)
		if why then self:tellEvent(plr, "say", "STAND BY", why) end
	end
end

-- To the other side, if that leaves them even enough.
function Match:switch(plr)
	if not (self.def.teams and self.inside[plr]) then return end
	local mine = self.side[plr]
	local n, limit = self:people(), math.max(tonumber(Config.Get("mp_limitteams")) or 1, 0)
	local other = self:other(mine)
	if limit > 0 and (n[other] + 1) - (n[mine] - 1) > limit then
		return self:tellEvent(plr, "say", "TEAMS ARE EVEN", "There is no room on the other side")
	end
	if self.def.rounds and self.at ~= "waiting" then
		return self:tellEvent(plr, "say", "NOT NOW", "Sides are kept for the whole match in this mode")
	end
	if self.hooks.left then pcall(self.hooks.left, self, plr) end
	self.side[plr] = other
	plr.Team = self.team[other]
	self:tellEvent(plr, "say", "CHANGED SIDES", "You are now with " .. self:teamLabel(other))
	pcall(G.Unload, plr)
	self:back(plr, 2)
end

-- EVERYONE IN, on their own side, held until it starts.
-- On a clean map: nothing of the round before, or of the warm-up, is left on it.
function Match:kickoff(seconds)
	self:phase("countdown", seconds)
	self.slowTill, self.decided = nil, nil
	local ok, err = pcall(G.CleanMap)
	if not ok then warn("[Multiplayer] could not clean the map: " .. tostring(err)) end
	for _, plr in ipairs(self:everyone()) do
		task.spawn(function()
			self.deadUntil[plr] = nil
			-- (Someone who has not picked for this match, or is at it now.)
			if seconds >= TO_PICK and (not self.picked[plr] or isPicking(plr)) and self:ask(plr) then
				if alive(plr) then pcall(G.Unload, plr) end
				return
			end
			self:spawn(plr, true)
		end)
		task.wait(isBot(plr) and APART or nil)
	end
	local called = false
	while self.on and self.till and now() < self.till do
		if not called and now() >= self.till - LAST_CALL then
			called = true
			for _, plr in ipairs(self:players()) do
				if not alive(plr) then task.spawn(function() self:spawn(plr, true) end) end
			end
		end
		task.wait(0.05)
	end
	-- (All of them on their feet before anyone counts who is.)
	local late = now() + 2
	while self.on and next(self.pending) and now() < late do task.wait(0.05) end
	if not self.on then return false end
	return true
end

function Match:release()
	for _, plr in ipairs(self:everyone()) do
		holdStill(plr, false)
		self.shieldUntil[plr] = now() + 0.2
	end
end

--=====================================================================
-- WHAT HAPPENS
--=====================================================================

function Match:onKilled(victim, attacker, group)
	local plr = self:who(victim)
	if not plr then return end
	local killer = self:who(attacker)
	if killer == plr then killer = nil end
	local puppet = isBot(plr) and victim or G.PuppetOf(plr)
	local cause = puppet and puppet:GetAttribute("DeathCause")
	local head = group == "head"
	local mate = killer ~= nil and self.def.teams and self.side[killer] == self.side[plr]

	local with = CAUSES[cause] or (cause and weaponLabel(cause)) or nil
	if killer and not with then
		local ok, class
		if isBot(killer) then ok, class = true, killer.npc and killer.npc.weapon else ok, class = pcall(G.HeldClass, killer) end
		with = ok and weaponLabel(class) or nil
	end
	self:tellEvent(nil, "kill", {
		by = killer and killer.DisplayName or nil, byId = killer and killer.UserId or nil, bySide = killer and self.side[killer] or nil,
		who = plr.DisplayName, whoId = plr.UserId, side = self.side[plr],
		byMark = Emblems.MarkOf(killer), whoMark = Emblems.MarkOf(plr),
		with = with and string.upper(with) or nil, head = head or nil,
	})
	-- (The engine counts a player killed by a player. What has a bot in it is
	-- counted here.)
	if isBot(plr) then self:bump(plr, "Deaths") end
	if killer and not mate and (isBot(plr) or isBot(killer)) then self:bump(killer, "Kills") end
	local at = puppet and G.PositionOf(puppet)
	if at then self.crew:Noise(at) end

	if self.at == "live" then
		self:medalsFor((not mate) and killer or nil, plr, cause, head)
		if killer and not mate then
			local pts = Rules.POINTS
			self:points(killer, pts.kill + (head and pts.headshot or 0), head and "HEADSHOT" or "KILL")
			for who, dealt in pairs(self.hurt[plr] or {}) do
				if who ~= killer and dealt >= 30 and who.Parent == Players and self.side[who] ~= self.side[plr] then
					self:points(who, pts.assist, "ASSIST")
					self:bump(who, "MpAssists")
				end
			end
		end
		if self.hooks.killed then
			local ok, err = pcall(self.hooks.killed, self, plr, (not mate) and killer or nil, head)
			if not ok then warn("[Multiplayer] killed: " .. tostring(err)) end
		end
		-- THE KILL THAT WINS IT, slowed from the moment it lands.
		if killer and not self.def.rounds and not self.decided and Rules.Winner(self:sides(), self.limit, false) then
			self.decided = true
			self:slow("final")
			self:medal(killer, "final")
		end
	end
	self.hurt[plr] = nil
	plr:SetAttribute("MpZone", nil)
	-- WHOSE EYES they see it through until they are back: whoever got them, a
	-- bot as well; 0, nobody (a fall): their own body.
	if not isBot(plr) then plr:SetAttribute("SpectateOnly", not self.def.rounds and (killer and killer.UserId or 0) or nil) end
	-- (A bot is not quite as quick to press the button.)
	local slow = isBot(plr) and math.random() * 2 or 0
	if self.at == "waiting" or self.at == "countdown" then
		self:back(plr, WARMUP_RESPAWN)
	elseif self.at == "live" and not self.def.rounds and not self.decided then
		self:back(plr, math.max(self.respawn, 0.5) + slow, not isBot(plr) and tonumber(Config.Get("mp_respawnauto")) or nil)
	end
end

function Match:onDamaged(model, damage, attacker)
	local plr = self:who(model)
	if not plr then return end
	self.lastHurt[plr] = os.clock()
	local who = self:who(attacker)
	if not who or who == plr then return end
	local list = self.hurt[plr] or {}
	self.hurt[plr] = list
	list[who] = (list[who] or 0) + (tonumber(damage) or 0)
end

-- HEALTH BACK, a few seconds after the last hit (mp_regen).
function Match:mend(dt)
	local after = tonumber(Config.Get("mp_regen")) or 0
	if after <= 0 then return end
	for _, plr in ipairs(self:living()) do
		if os.clock() - (self.lastHurt[plr] or 0) > after then pcall(G.Heal, body(plr), MEND * dt) end
	end
end

function Match:onLeft(plr)
	if self.hooks.left then pcall(self.hooks.left, self, plr) end
	for _, list in ipairs({ self.inside, self.side, self.kills, self.deadUntil, self.pending, self.lastHurt, self.hurt, self.shieldUntil, self.asking, self.due, self.picked, self.eager }) do
		list[plr] = nil
	end
	for _, list in pairs(self.hurt) do list[plr] = nil end
	if self.medals then self.medals:Forget(plr) end
end

--=====================================================================
-- HOW A MATCH GOES
--=====================================================================

function Match:enough()
	local n = #self:players()
	local match = G.Match()
	local need = math.max(tonumber(Config.Get("mp_minPlayers")) or 2, 1)
	if RunService:IsStudio() or not match or match.kind == "custom" or self.crew:Wanted() then need = 1 end
	return n >= need, need - n
end

-- The map: its name, its spawns, what the mode needs of it. False and why
-- when it cannot be played on.
function Match:readMap()
	local model, name = nil, Config.Get("mp_map")
	local ok, a = pcall(G.CurrentMap)
	if ok and typeof(a) == "Instance" then model = a end
	local label = model and model:GetAttribute("DisplayName")
	self:set("Map", type(label) == "string" and label ~= "" and label or (tostring(name):gsub("^%u%u_", ""):gsub("_", " ")))
	for _, side in ipairs(SIDES) do
		local own = model and model:GetAttribute("Team" .. side)
		if self.def.teams then
			self.team[side]:SetAttribute("Label", type(own) == "string" and own ~= "" and own or TEAM_LOOKS[side].label)
			self:set("Name" .. side, self:teamLabel(side))
		end
	end
	self.crew:NewMap()
	if self:findSpawns() == 0 then return false, "This map has no player spawns (spawn_any, spawn_CT, spawn_T)" end
	for _, tag in ipairs(self.def.needs) do
		if #tagged(tag) == 0 then return false, ("This map has no %s, which %s needs"):format(tag, self.def.label) end
	end
	return true
end

function Match:reset()
	self.began = os.clock()
	self.limit = number("mp_scorelimit", self.def.score)
	self.minutes = number("mp_timelimit", self.def.time)
	self.respawn = number("mp_respawndelay", self.def.respawn)
	self.score = { CT = 0, T = 0 }
	self.kills, self.hurt, self.lastHurt, self.deadUntil = {}, {}, {}, {}
	self.round, self.attackers, self.hot = nil, nil, nil
	self.medals = Medals.Versus()
	self:set("Limit", self.limit)
	self:set("ScoreCT", 0)
	self:set("ScoreT", 0)
	self:set("Round", nil)
	self:set("Attackers", nil)
	self:set("Winner", nil)
	self:set("Why", nil)
	self:clearObjectives()
	local all = Players:GetPlayers()
	for _, bot in ipairs(self.crew:On()) do table.insert(all, bot) end
	for _, plr in ipairs(all) do
		for _, key in ipairs({ "MpScore", "MpAssists", "Kills", "Deaths" }) do plr:SetAttribute(key, 0) end
	end
	if self.def.teams and Config.Get("mp_autoteambalance") ~= false then
		local list = {}
		for _, plr in ipairs(self:players()) do
			table.insert(list, { id = plr, team = self.side[plr], at = self.inside[plr], party = G.PartyOf(plr) })
		end
		for plr, side in pairs(Rules.Balance(list, "CT", "T", self:seats())) do
			self.side[plr] = side
			plr.Team = self.team[side]
		end
	end
	self.crew:Fit()
end

-- Who has won, if anyone: the score, the clock, or the other side gone.
function Match:verdict()
	local sides = self:sides()
	local winner = Rules.Winner(sides, self.limit, self.till ~= nil and now() >= self.till)
	if winner then
		return winner, (self.till ~= nil and now() >= self.till) and "Time limit reached" or "Score limit reached"
	end
	if self.def.teams then
		local n = self:counts()
		local empty = (n.CT == 0 and n.T > 0 and "CT") or (n.T == 0 and n.CT > 0 and "T") or nil
		if empty and self.hadBoth then
			self.emptyAt = self.emptyAt or now()
			if now() - self.emptyAt > EMPTY_FOR then return self:other(empty), "The other team left", true end
		else
			self.emptyAt = nil
			if n.CT > 0 and n.T > 0 then self.hadBoth = true end
		end
	end
	return nil
end

-- A BIG MOMENT, SLOWED (GlacierModules/SlowMotion has the kinds). A bigger one
-- already playing goes on as it is.
function Match:slow(kind)
	local ok, hold = pcall(G.SlowMotion, kind)
	if not ok then
		warn("[Multiplayer] no slow motion: " .. tostring(hold))
	elseif hold > 0 then
		self.slowTill = now() + hold
	end
end

-- It is seen through, everyone free to move, before anyone is told who won:
-- until time starts to come back. `ended`: the match is over with it, so
-- nobody else is hurt.
function Match:linger(ended)
	local till = self.slowTill
	self.slowTill = nil
	if not till or till <= now() then return end
	self:phase("final")
	if ended then
		for _, plr in ipairs(self:everyone()) do
			self.shieldUntil[plr] = nil
			if alive(plr) then shelter(plr, true) end
		end
	end
	while self.on and now() < till do task.wait(0.05) end
end

-- The usual match: one long life of it.
function Match:playOut()
	if not self:kickoff(math.max(tonumber(Config.Get("mp_countdown")) or 8, 1)) then return nil end
	self:phase("live", self.minutes > 0 and self.minutes * 60 or nil)
	self:release()
	local last = os.clock()
	while self.on and not self.ended do
		task.wait(STEP)
		if not self.on then return nil end
		local t = os.clock()
		local dt = math.min(t - last, 0.5)
		last = t
		if self.hooks.step then self.hooks.step(self, dt) end
		if #self:players() == 0 then return nil end
		self:tell()
		local winner, why, left = self:verdict()
		if winner then
			-- (Won on the clock or on points, not by a kill; not when they left.)
			if not self.decided and not left then self:slow("finish") end
			self:linger(true)
			if not self.on then return nil end
			return winner, why
		end
	end
	return self.ended and "draw" or nil, self.ended
end

-- CREDITS AND XP for having played it (docs/CAREER.md): more the longer they
-- were in it, all of it at FULL_PAY, and as much again for winning. Nothing
-- for standing at the spawn.
function Match:pay(winner)
	for _, plr in ipairs(self:players()) do
		local did = (tonumber(plr:GetAttribute("MpScore")) or 0) + (tonumber(plr:GetAttribute("Deaths")) or 0)
		if not isBot(plr) and did > 0 then
			local share = math.min((os.clock() - math.max(self.inside[plr] or 0, self.began or 0)) / FULL_PAY, 1.5)
			pcall(G.CareerEarn, plr, "match", share)
			if winner == plr or (self.def.teams and winner == self.side[plr]) then pcall(G.CareerEarn, plr, "win", share) end
		end
	end
end

function Match:finish(winner, why)
	self:pay(winner)
	-- (A class picked from here on is for the next match; the rest pick again.)
	self.picked = {}
	self:set("Why", why)
	local someone = typeof(winner) == "Instance" or (isBot(winner))
	if someone then
		self:set("Winner", winner.DisplayName)
		self:set("WinnerId", winner.UserId)
	else
		self:set("WinnerId", nil)
		self:set("Winner", winner)
	end
	self:phase("over", OVER_FOR)
	for _, plr in ipairs(self:everyone()) do
		holdStill(plr, true)
		if alive(plr) then shelter(plr, true) end
	end
	print(("[Multiplayer] %s: %s (%s)"):format(self.def.label, someone and winner.Name or tostring(winner), tostring(why)))
	local till = now() + OVER_FOR
	while self.on and now() < till do task.wait(0.2) end
end

-- On to the next map: the rotation's, or this one put back as it was.
function Match:nextMap()
	for _, plr in ipairs(self:everyone()) do
		holdStill(plr, false)
		if isBot(plr) then plr:Gone() else pcall(G.Unload, plr) end
	end
	self:phase("loading")
	self:clearObjectives()
	if self.hooks.clear then pcall(self.hooks.clear, self) end
	local current = Config.Get("mp_map")
	local names = G.MatchMaps()
	local want = #names > 0 and HubLogic.NextMap(names, current, math.random()) or current
	self.loading = true
	local called, ok, why = pcall(G.LoadMap, want)
	if not (called and ok) and want ~= current then
		warn(("[Multiplayer] %s did not load: %s"):format(tostring(want), tostring(called and why or ok)))
		pcall(G.LoadMap, current)
	end
	-- (Its loading screen, and a moment for it to reach everyone.)
	task.wait(math.max(tonumber(Config.Get("sv_maploading_min")) or 3, 2) + 0.5)
	self.loading = false
end

function Match:run()
	while self.on do
		local fits, why = self:readMap()
		while self.on and not fits do
			-- Said, and looked at again: someone may load another.
			self:set("Why", why)
			if self.at ~= "problem" then
				warn("[Multiplayer] " .. why)
				self:phase("problem")
			end
			task.wait(1)
			fits, why = self:readMap()
		end
		if not self.on then return end

		-- WAITING: about in the map meanwhile.
		self:set("Why", nil)
		self:phase("waiting")
		local bots = 0
		for _, plr in ipairs(self:everyone()) do
			if isBot(plr) and not alive(plr) then
				-- (A moment apart: a new body is a lot for a screen to build.)
				bots += 1
				task.delay(bots * APART, function()
					if self.on and self.at == "waiting" and self.side[plr] and not alive(plr) then self:spawn(plr) end
				end)
			elseif not alive(plr) then
				task.spawn(function() if not self:ask(plr) then self:spawn(plr) end end)
			end
		end
		local ready, short = self:enough()
		while self.on and not ready do
			self:set("Short", short)
			task.wait(0.25)
			ready, short = self:enough()
		end
		-- (A moment more, for anyone just behind them.)
		if self.on and not RunService:IsStudio() then task.wait(3) end
		if not self.on then return end

		self.ended, self.hadBoth, self.emptyAt = nil, false, nil
		self:reset()
		if self.hooks.begin then self.hooks.begin(self) end
		local winner, reason = (self.hooks.play or Match.playOut)(self)
		if not self.on then return end
		if winner then
			self:finish(winner, reason)
			if self.on then self:nextMap() end
		else
			-- Everyone left: back to waiting.
			self:clearObjectives()
			if self.hooks.clear then pcall(self.hooks.clear, self) end
		end
	end
end

--=====================================================================
-- THE MODE
--=====================================================================

function Core.Mode(id, hooks)
	local def = assert(Rules.MODES[id], "no such mode: " .. tostring(id))
	hooks = hooks or {}
	local Mode = { Name = hooks.Name or def.label, Description = def.goal .. "." }
	Mode.MapTag = def.needs[1]

	local m = nil          -- the match that is running
	local conns, saved = {}, nil

	function Mode.Start()
		Mode.Stop()
		local old = ReplicatedStorage:FindFirstChild("MultiplayerMatch")
		if old then old:Destroy() end
		local state = Instance.new("Configuration")
		state.Name = "MultiplayerMatch"

		m = setmetatable({
			on = true, id = id, def = def, hooks = hooks, state = state, at = "waiting",
			event = G.EnsureRemote("MultiplayerEvent", "RemoteEvent"),
			showJoin = G.Remote("ShowJoinUI"),
			inside = {}, side = {}, kills = {}, deadUntil = {}, pending = {}, hurt = {}, lastHurt = {}, shieldUntil = {}, medals = Medals.Versus(),
			asking = {}, due = {}, picked = {},      -- (Match:ask)
			eager = {},                              -- (Match:comeBack)
			score = { CT = 0, T = 0 }, spots = {}, limit = def.score, minutes = def.time, respawn = def.respawn,
			team = {},
		}, Match)
		m.crew = Bots.New(m)
		local mine = m
		task.spawn(function()
			while mine.on do
				local dt = task.wait(0.25)
				if mine.on then
					mine:mend(dt)
					local ok, err = pcall(mine.crew.Step, mine.crew)
					if not ok and not mine.crew.told then
						mine.crew.told = true
						warn("[Multiplayer] bots: " .. tostring(err))
					end
				end
			end
		end)
		for _, side in ipairs(def.teams and SIDES or { "FFA" }) do m.team[side] = team(side) end
		team("Spectator")
		m:set("Mode", id)
		m:set("Label", def.label)
		m:set("Goal", def.goal)
		m:set("Teams", def.teams)
		m:set("Rounds", def.rounds == true)

		saved = {}
		-- (With rounds, the dead see what their own side sees, and no more.)
		local settings = { spec_everyone = not def.teams }
		if def.rounds then settings.spec_forcemode, settings.spec_allowFreecam = 0, false end
		for key, value in pairs(SETTINGS) do settings[key] = value end
		-- MOVEMENT TRICKS: a rule in custom games. Official ones have the bounces
		-- (each map has its places for them), and no speed from downhill hops.
		local hub = G.Match()
		if hub and hub.kind == "official" then settings.mv_tricks, settings.mv_bounce, settings.mv_hopDownhill = true, true, 0 end
		for key, value in pairs(settings) do
			local was = Config.Get(key)
			if was ~= nil then
				saved[key] = was
				Config.Set(key, value, true)
			end
		end
		-- Its weapon numbers: every mode's (TeamDeathmatch's Balance), and the
		-- mode's own over them, if it has any.
		task.spawn(function()
			local ok, set, missing = pcall(G.ApplyWeaponBalance, GUNS, Core.Balance(id))
			if not ok then
				warn("[Multiplayer] Balance: " .. tostring(set))
			elseif type(missing) == "table" and #missing > 0 then
				warn(("[Multiplayer] Balance: no weapon called %s (left out)"):format(table.concat(missing, ", ")))
			end
			-- (It can wait for the server to be up: over by now, or another.)
			if m == nil then
				pcall(G.ClearWeaponBalance, GUNS)
			elseif m ~= mine then
				pcall(G.ApplyWeaponBalance, GUNS, Core.Balance(m.id))
			end
		end)
		pcall(G.SetScoreColumns, {
			{ attr = "MpScore", label = "SCORE" }, { attr = "Kills", label = "KILLS" },
			{ attr = "MpAssists", label = "ASSISTS", wide = true }, { attr = "Deaths", label = "DEATHS", low = true },
			{ attr = "KD", label = "K/D", wide = true },
		})

		local function track(c) table.insert(conns, c) end
		local function hear(name, fn)
			track(G.On(name, function(...)
				if m == mine and mine.on then fn(mine, ...) end
			end))
		end
		hear("PlayerJoined", function(match, plr)
			plr:SetAttribute("MpScore", plr:GetAttribute("MpScore") or 0)
			plr:SetAttribute("MpAssists", plr:GetAttribute("MpAssists") or 0)
			if not G.IsAlive(plr) and not match.inside[plr] then match.showJoin:FireClient(plr, true) end
		end)
		hear("PlayerKilled", Match.onKilled)
		hear("Damaged", Match.onDamaged)
		hear("ClassPicked", function(match, plr, index, set)
			if set == "mp" then match:chosen(plr, index) end
		end)
		hear("MapChanged", function(match)
			-- Someone else changed the map: the match starts over on it.
			if match.loading then return end
			task.defer(function()
				if m == mine then Mode.Start() end
			end)
		end)
		for name, fn in pairs(hooks.on or {}) do hear(name, fn) end
		track(G.Remote("RequestSpawn").OnServerEvent:Connect(function(plr) mine:deploy(plr) end))
		track(m.event.OnServerEvent:Connect(function(plr, op)
			if op == "back" then return mine:comeBack(plr) end
			local t = os.clock()
			if mine.asked and mine.asked[plr] and t - mine.asked[plr] < 1 then return end
			mine.asked = mine.asked or setmetatable({}, { __mode = "k" })
			mine.asked[plr] = t
			if op == "team" then mine:switch(plr) end
		end))
		-- A shot, and nothing shields you any longer.
		local fire = G.TryRemote("FireWeapon")
		if fire then track(fire.OnServerEvent:Connect(function(plr) if mine.shieldUntil[plr] and mine.at == "live" then mine:unshield(plr) end end)) end
		track(Players.PlayerRemoving:Connect(function(plr) mine:onLeft(plr) end))

		state.Parent = ReplicatedStorage
		-- Those already playing (the mode was changed under them) are in it.
		for _, plr in ipairs(Players:GetPlayers()) do
			if G.IsAlive(plr) then
				mine.inside[plr] = os.clock()
				mine:assign(plr)
				pcall(G.Unload, plr)
			end
		end
		task.spawn(function()
			-- (A mistake in it starts the match over; it does not leave a server
			-- where nobody can come in.)
			while mine.on do
				local ok, err = xpcall(function() mine:run() end, debug.traceback)
				if ok then break end
				warn("[Multiplayer] " .. tostring(err))
				task.wait(3)
			end
		end)
		task.spawn(function()
			local n = 0
			while mine.on do
				task.wait(0.1)
				local t = now()
				for plr, till in pairs(mine.shieldUntil) do
					if t >= till then mine:unshield(plr) end
				end
				-- NOBODY LEFT OUT: in the match, dead, and nothing about to
				-- bring them back (their body went some way no kill told of).
				n = (n + 1) % 10
				if n == 0 and (mine.at == "waiting" or (mine.at == "live" and not def.rounds)) then
					for _, plr in ipairs(mine:everyone()) do
						if not mine.deadUntil[plr] and not mine.pending[plr] and not mine.asking[plr] and not mine.due[plr] and not alive(plr) then mine:back(plr, 1) end
					end
				end
			end
		end)
		print("[Multiplayer] " .. def.label)
	end

	function Mode.Stop()
		for _, c in ipairs(conns) do c:Disconnect() end
		conns = {}
		if m then
			local was = m
			m = nil
			was.on = false
			if hooks.clear then pcall(hooks.clear, was) end
			was.crew:Clear()
			for _, plr in ipairs(Players:GetPlayers()) do
				holdStill(plr, false)
				shelter(plr, false)
				for _, key in ipairs({ "MpScore", "MpAssists", "MpZone", "MpBack", "MpAuto", "MpBomb", "SpectateOnly" }) do plr:SetAttribute(key, nil) end
			end
			was.state:Destroy()
		end
		pcall(G.SetScoreColumns, nil)
		pcall(G.ClearWeaponBalance, GUNS)
		for _, plr in ipairs(Players:GetPlayers()) do
			plr:SetAttribute("MeleeKnife", nil)
			pcall(G.TakeOffClass, plr)
		end
		if saved then
			for key, value in pairs(saved) do Config.Set(key, value, true) end
			saved = nil
		end
	end

	function Mode.Status()
		if not m then return "not running" end
		return Rules.Status(m.at, m:sides(), def.rounds and m.round or nil):lower()
	end

	-- For the pack's commands (Commands.luau): the match that is running.
	function Mode.Match() return m end

	return Mode
end

Core.tagged = tagged
Core.sorted = sorted
Core.now = now

return Core
