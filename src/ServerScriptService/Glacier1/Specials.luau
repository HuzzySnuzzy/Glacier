-- ModuleScript: Specials -- what a special weapon does besides its round
--
-- A weapon module turns these on with a table of its own:
--
--   chain = {            CHAIN LIGHTNING: a hit on a body jumps on to the
--     hops = 4,          next nearest one (not one already struck) this many
--     range = 12,        times, each up to `range` studs from the last and in
--     falloff = 0.8,     sight of it, each hit `falloff` of the one before
--     damage = nil,      (the first jump: `damage`, else the hit's own)
--     color = {130, 220, 255},
--   },
--
--   blast = {            AN AIR BLAST in place of a round: everything in a
--     cone = 25,         cone (`cone` degrees either side of the aim) out to
--     range = 20,        `range` studs, in sight of the muzzle, is hit for
--     falloff = 0.6,     the weapon's damage -- `falloff` less of it at the
--     push = 80,         far end -- and thrown away `push` studs a second
--     lift = 25,         (and `lift` up). A body it kills flies: thrown
--     color = {200, 230, 255},  first, hurt after. An NPC that lives
--   },                   flies too, then staggers where it lands.
--
--   shock = {            A SHOCK on every body a round or its lightning
--     stun = 2,          strikes: it stands stunned in place for `stun`
--     time = 3,          seconds (no moving, turning or attacking) and
--     dps = 300,         burns `time` seconds for `dps` a second, or
--     percent = 0.3,     `percent` of its full health a second when that
--     color = {130, 220, 255},  is more -- so it stays deadly as health
--   },                   grows. Crackling on every screen while it lasts.
--
-- A splash on impact is a projectile's explosion (`projectile.explode`), as
-- a rocket's is. Who can be hurt is Health's to say, as for any round: an
-- NPC on your side never is, and other players only with mp_friendlyfire
-- or on another team. Everyone's screen draws it (Player/SpecialFX).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))
local BulletPath = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("BulletPath"))
local Registry = require(script.Parent:WaitForChild("Registry"))
local Health = require(script.Parent:WaitForChild("Health"))

local Specials = {}

local SpecialFX = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("SpecialFX")
if not SpecialFX then
	SpecialFX = Instance.new("RemoteEvent")
	SpecialFX.Name = "SpecialFX"
	SpecialFX.Parent = ReplicatedStorage:WaitForChild("GlacierRemotes")
end

local IGNORE_FOLDERS = { "Grenades", "WeaponDrops", "BulletFX", "NPCs", "Ragdolls",
	"Projectiles", "Ballistics", "Drones" }

local function castParams()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = {}
	for _, name in ipairs(IGNORE_FOLDERS) do
		local f = workspace:FindFirstChild(name)
		if f then table.insert(ignore, f) end
	end
	for _, f in ipairs(workspace:GetChildren()) do
		if f:GetAttribute("GlacierLoose") == true then table.insert(ignore, f) end
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		local body = Glacier.RawBody(plr)
		if body then table.insert(ignore, body) end
	end
	for _, model in ipairs(CollectionService:GetTagged("TrainingDummy")) do
		if model:IsDescendantOf(workspace) then table.insert(ignore, model) end
	end
	params.FilterDescendantsInstances = ignore
	pcall(function() params.RespectCanCollide = true end)
	return params
end

local function clear(from, to, params)
	local delta = to - from
	if delta.Magnitude < 1e-3 then return true end
	local hit = BulletPath.CastPastClips(from, delta, params)
	return hit == nil or hit.Distance >= delta.Magnitude - 1
end

-- Players a player may hurt with one: none of their own side.
local function playerFair(attacker, victim)
	if victim == attacker then return false end
	if not (typeof(attacker) == "Instance" and attacker:IsA("Player")) then return true end
	if Config.Values.mp_friendlyfire == true then return true end
	if attacker.Team == nil or victim.Team == nil then return false end
	return not Glacier.SameSide(attacker, victim)
end

-- Every body there is to hit, but the attacker's own: { model, pos }.
local function targets(attacker)
	local out = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if playerFair(attacker, plr) and Glacier.IsAlive(plr) then
			local pos = Glacier.PositionOf(plr, "player")
			local puppet = pos and Glacier.PuppetOf(plr)
			if puppet then table.insert(out, { model = puppet, pos = pos }) end
		end
	end
	local npcs = Registry.NPC
	if npcs and npcs.List then
		for _, npc in ipairs(npcs.List()) do
			local model = npc.model
			if model and model.Parent and model ~= attacker and not model:GetAttribute("Dead") then
				local root = npc.root or model.PrimaryPart
				table.insert(out, { model = model, pos = root and root.Position or model:GetPivot().Position })
			end
		end
	end
	for _, model in ipairs(CollectionService:GetTagged("TrainingDummy")) do
		if model:IsA("Model") and model:IsDescendantOf(workspace) and not model:GetAttribute("Dead") then
			table.insert(out, { model = model, pos = model:GetPivot().Position })
		end
	end
	return out
end

local function colourOf(cfg, default)
	local c = cfg.color
	if type(c) == "table" and tonumber(c[1]) then
		return { math.clamp(tonumber(c[1]) or 0, 0, 255), math.clamp(tonumber(c[2]) or 0, 0, 255),
			math.clamp(tonumber(c[3]) or 0, 0, 255) }
	end
	return default
end

local function marker(attacker, any, killed)
	if any and typeof(attacker) == "Instance" and attacker:IsA("Player") then
		local remote = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("BulletFX")
		if remote and remote:IsA("BaseRemoteEvent") then
			remote:FireClient(attacker, { hitmarker = true, killed = killed })
		end
	end
end

-- A SHOCK on `model` (struck by a round or the lightning): stunned, and
-- burning a while. One already burning starts over.
local burning = setmetatable({}, { __mode = "k" })   -- [model] = token
function Specials.Shock(attacker, stats, model)
	local cfg = type(stats) == "table" and stats.shock
	if type(cfg) ~= "table" or typeof(model) ~= "Instance" or not model.Parent then return end
	if model:GetAttribute("Dead") then return end
	local stun = math.clamp(tonumber(cfg.stun) or 2, 0, 15)
	local time = math.clamp(tonumber(cfg.time) or 3, 0, 15)
	local dps = math.max(tonumber(cfg.dps) or 200, 0)
	local percent = math.clamp(tonumber(cfg.percent) or 0, 0, 1)
	if stun > 0 and Registry.NPC and Registry.NPC.Stun then pcall(Registry.NPC.Stun, model, stun) end
	local token = {}
	burning[model] = token
	SpecialFX:FireAllClients({ kind = "shock", model = model, time = math.max(stun, time),
		color = colourOf(cfg, { 130, 220, 255 }) })
	if time <= 0 or (dps <= 0 and percent <= 0) then return end
	task.spawn(function()
		local TICK = 0.25
		local spent = 0
		while spent < time do
			task.wait(TICK)
			spent += TICK
			if burning[model] ~= token or not model.Parent or model:GetAttribute("Dead") then return end
			local full = tonumber(model:GetAttribute("MaxHealth")) or 100
			local pos = model:GetPivot().Position
			local dealt, died = Health.Damage(model, math.max(dps, percent * full) * TICK, {
				attacker = attacker,
				hitPart = "Torso",
				stats = stats,
				cause = "shock",
				direction = Vector3.yAxis,
				at = pos,
			})
			if died then
				marker(attacker, true, true)
				return
			end
			if (dealt or 0) <= 0 and not model.Parent then return end
		end
		if burning[model] == token then burning[model] = nil end
	end)
end

-- CHAIN LIGHTNING from a body just hit (`first`, at `at`) with `damage`:
-- `from` is where the shot came from, for the first arc. With a shock, the
-- body hit and every one the lightning reaches is shocked too.
function Specials.Chain(attacker, stats, first, at, damage, from)
	if type(stats) == "table" and type(stats.shock) == "table" then Specials.Shock(attacker, stats, first) end
	local cfg = type(stats) == "table" and stats.chain
	if type(cfg) ~= "table" or typeof(at) ~= "Vector3" then return end
	local hops = math.clamp(math.floor(tonumber(cfg.hops) or 4), 0, 16)
	local range = math.clamp(tonumber(cfg.range) or 12, 1, 80)
	local falloff = math.clamp(tonumber(cfg.falloff) or 0.8, 0.05, 1)
	local amount = tonumber(cfg.damage) or tonumber(damage) or tonumber(stats.damage) or 25
	local arcs = {}
	if typeof(from) == "Vector3" then table.insert(arcs, { from, at }) end
	local struck = { [first] = true }
	local params = castParams()
	local any, killed = false, false
	local here = at
	local pool = targets(attacker)
	for _ = 1, hops do
		local best, bestD = nil, range
		for _, t in ipairs(pool) do
			if not struck[t.model] then
				local dd = (t.pos - here).Magnitude
				if dd <= bestD and clear(here, t.pos, params) then best, bestD = t, dd end
			end
		end
		if not best then break end
		struck[best.model] = true
		local away = best.pos - here
		local dealt, died = Health.Damage(best.model, amount, {
			attacker = attacker,
			hitPart = "Torso",
			stats = stats,
			cause = "chain",
			direction = away.Magnitude > 1e-3 and away.Unit or Vector3.yAxis,
			at = best.pos,
		})
		if (dealt or 0) > 0 then
			any = true
			killed = killed or died == true
			if not died and type(stats.shock) == "table" then Specials.Shock(attacker, stats, best.model) end
		end
		table.insert(arcs, { here, best.pos })
		here = best.pos
		amount *= falloff
	end
	marker(attacker, any, killed)
	SpecialFX:FireAllClients({ kind = "chain", arcs = arcs, color = colourOf(cfg, { 130, 220, 255 }) })
end

-- AN AIR BLAST out of `origin` along `dir`, for the weapon's damage times
-- `scale` (a charged shot, a stealth strike).
function Specials.Blast(attacker, stats, origin, dir, scale)
	local cfg = type(stats) == "table" and stats.blast
	if type(cfg) ~= "table" or typeof(origin) ~= "Vector3" or typeof(dir) ~= "Vector3" then return end
	if dir.Magnitude < 1e-3 then return end
	dir = dir.Unit
	local cone = math.rad(math.clamp(tonumber(cfg.cone) or 25, 1, 89))
	local range = math.clamp(tonumber(cfg.range) or 20, 1, 120)
	local falloff = math.clamp(tonumber(cfg.falloff) or 0.6, 0, 1)
	local push = math.max(tonumber(cfg.push) or 80, 0)
	local lift = math.max(tonumber(cfg.lift) or 25, 0)
	local damage = (tonumber(stats.damage) or 100) * (tonumber(scale) or 1)
	local params = castParams()
	local any, killed = false, false
	for _, t in ipairs(targets(attacker)) do
		local v = t.pos - origin
		local d = v.Magnitude
		if d > 1e-3 and d <= range and math.acos(math.clamp(v.Unit:Dot(dir), -1, 1)) <= cone
			and clear(origin, t.pos, params) then
			local amount = damage * (1 - falloff * (d / range))
			local fling = Vector3.new(v.X, 0, v.Z)
			fling = (fling.Magnitude > 1e-3 and fling.Unit or Vector3.new(dir.X, 0, dir.Z)) * push
				+ Vector3.new(0, lift, 0)
			-- THROWN FIRST, hurt after: an NPC the blast kills goes down as a
			-- body still flying (its ragdoll carries on at how it moved);
			-- one that lives flies, then staggers where it lands.
			if Registry.NPC and Registry.NPC.Push then pcall(Registry.NPC.Push, t.model, fling) end
			local dealt, died = Health.Damage(t.model, amount, {
				attacker = attacker,
				hitPart = "Torso",
				stats = stats,
				cause = "blast",
				direction = fling.Unit,
				at = t.pos,
			})
			if (dealt or 0) > 0 then
				any = true
				killed = killed or died == true
			end
		end
	end
	marker(attacker, any, killed)
	SpecialFX:FireAllClients({
		kind = "blast", origin = origin, dir = dir, range = range,
		-- (The shooter's own screen drew it when they fired.)
		shooter = (typeof(attacker) == "Instance" and attacker:IsA("Player")) and attacker or nil,
		cone = math.deg(cone), color = colourOf(cfg, { 200, 230, 255 }),
	})
end

Registry.Specials = Specials
return Specials
