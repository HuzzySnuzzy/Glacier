-- ModuleScript: Explosions
-- Parent: Glacier1
--
-- AN EXPLOSION, on the server: who it hurts and how much, and telling every
-- client to show and play it (Player/Explosions draws the fireball, the
-- flash, the debris and the scorch mark, shakes the view and plays the bang
-- through the sound engine -- late by the distance, muffled through walls,
-- distant far off).
--
--   Explosions.Explode(at, opts) -> { { model, damage }, ... }
--   Glacier.Explode(at, opts)       the same, from any server script
--
-- opts (all optional):
--   grade       "small" | "medium" | "large": the look and the sound -- and
--               the radius and damage when those are not given (GRADES).
--               Left out: by the radius.
--   radius      studs it reaches
--   damage      hit points at its centre
--   falloff     how fast damage falls with distance ((1 - d/r) ^ falloff; 1.4)
--   cover       share of damage stopped by something solid in the way (0.45)
--   selfDamage  share of it the one who set it off takes (0.85)
--   teamDamage  share a teammate takes, with friendly fire on (the full)
--   attacker    the Player or NPC model that set it off (credit, kill feed)
--   cause       what it was, for the kill feed ("hegrenade", "rocket")
--   normal      the surface it went off against (its scorch mark faces it)
--   props       false: breakable props are not hurt by it
--   sound       a sound key in place of the grade's
--   effects     false: no fireball, sound or mark (the damage only)
--
-- WHO IT HURTS: players, NPCs and training dummies within the radius, the
-- closer the more, less behind something solid (cover). Bodies do not shield
-- each other. Breakable props take it too, by the distance to their surface,
-- so it sets off other barrels. A kill throws the body away from the blast.
--
-- Hand grenades (GrenadeServer) go off through this; so do weapons whose
-- projectile has `explode` (WeaponServer), and the dev map's barrel.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))
local GrenadeDefs = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GrenadeDefs"))
local BulletPath = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("BulletPath"))
local Registry = require(script.Parent:WaitForChild("Registry"))
local Health = require(script.Parent:WaitForChild("Health"))

local Explosions = {}

-- The three sizes: how it looks and sounds, and its reach and damage when
-- the caller does not say.
-- armorRatio: how much of the blast gets past body armour, as a weapon's
-- armorRatio (Health: 0.5 halves it, 1 and over: armour stops none of it).
-- A hand grenade is kept off by kevlar the way CS's is; a rocket is not.
Explosions.GRADES = {
	small  = { radius = 10, damage = 55,  armorRatio = 0.6, sound = "explosion_small" },   -- a small charge, a firework
	medium = { radius = 20, damage = 98,  armorRatio = 0.75, sound = "explosion" },        -- a hand grenade, a 40 mm round
	large  = { radius = 32, damage = 160, armorRatio = 1, sound = "explosion_large" },     -- a rocket, a barrel, a car
}

local function gradeFor(radius)
	radius = tonumber(radius)
	if not radius then return "medium" end
	if radius < 14 then return "small" end
	if radius < 26 then return "medium" end
	return "large"
end
Explosions.GradeFor = gradeFor

-- The damage an explosion set up like this does at its middle: its own, or
-- its grade's (Explode, below, reads the same).
function Explosions.DamageOf(opts)
	opts = type(opts) == "table" and opts or {}
	local grade = Explosions.GRADES[opts.grade] and opts.grade or gradeFor(opts.radius)
	return math.max(tonumber(opts.damage) or Explosions.GRADES[grade].damage, 0)
end

-- One remote for the look of it; reliable, as they are few and each one
-- matters (a bang that did not arrive is a grenade nobody heard).
local ExplosionFX = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("ExplosionFX")
if not ExplosionFX then
	ExplosionFX = Instance.new("RemoteEvent")
	ExplosionFX.Name = "ExplosionFX"
	ExplosionFX.Parent = ReplicatedStorage:WaitForChild("GlacierRemotes")
end

-- What can stand between the bang and a victim: the world's solid parts --
-- not bodies, effects, drops or other grenades.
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
	-- And any folder a pack marked loose (GlacierLoose): its drops.
	for _, f in ipairs(workspace:GetChildren()) do
		if f:GetAttribute("GlacierLoose") == true then table.insert(ignore, f) end
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		local body = Glacier.RawBody(plr)
		if body then table.insert(ignore, body) end
	end
	-- Bodies are no cover: a soldier standing in front of another does not
	-- shield him from a rocket between their feet. Only the world does.
	for _, model in ipairs(CollectionService:GetTagged("TrainingDummy")) do
		if model:IsDescendantOf(workspace) then table.insert(ignore, model) end
	end
	params.FilterDescendantsInstances = ignore
	pcall(function() params.RespectCanCollide = true end)
	return params
end

local function blocked(from, to, params)
	local delta = to - from
	local distance = delta.Magnitude
	if distance < 1e-3 then return false end
	-- (A player clip or a Zombies window is no cover: BulletPath.)
	local hit = BulletPath.CastPastClips(from, delta, params)
	return hit ~= nil and hit.Distance < distance - 1
end

-- "self", "team" or "enemy", as GrenadeDefs.BlastDamage wants it.
local function relationOf(attacker, victim)
	if victim == attacker then return "self" end
	if typeof(attacker) == "Instance" and attacker:IsA("Player")
		and typeof(victim) == "Instance" and victim:IsA("Player")
		and attacker.Team and victim.Team and attacker.Team == victim.Team then
		return "team"
	end
	return "enemy"
end

function Explosions.Explode(at, opts)
	opts = opts or {}
	if typeof(at) ~= "Vector3" then return {} end
	local grade = Explosions.GRADES[opts.grade] and opts.grade or gradeFor(opts.radius)
	local g = Explosions.GRADES[grade]
	local radius = math.max(tonumber(opts.radius) or g.radius, 0)
	local damage = Explosions.DamageOf(opts)
	local normal = typeof(opts.normal) == "Vector3" and opts.normal.Magnitude > 1e-3 and opts.normal.Unit or nil
	local attacker = opts.attacker
	local def = {
		radius = radius, damage = damage,
		falloff = tonumber(opts.falloff) or 1.4,
		cover = tonumber(opts.cover) or 0.45,
		selfDamage = tonumber(opts.selfDamage) or 0.85,
		teamDamage = tonumber(opts.teamDamage),
	}
	local armorRatio = tonumber(opts.armorRatio) or g.armorRatio or 0.75
	-- From just off the surface it went off against: a cast from inside the
	-- wall would find nothing in the way of anything.
	local origin = normal and (at + normal * 0.5) or at

	if opts.effects ~= false then
		ExplosionFX:FireAllClients({
			at = at, grade = grade, radius = radius, normal = normal,
			sound = type(opts.sound) == "string" and opts.sound or nil,
		})
	end

	local hits = {}
	if damage <= 0 or radius <= 0 then return hits end
	local friendlyFire = Config.Values.mp_friendlyfire == true
	local params = castParams()

	local function hurt(model, position, victim)
		local distance = (position - origin).Magnitude
		if distance > radius then return end
		local amount = GrenadeDefs.BlastDamage(def, distance, blocked(origin, position, params),
			relationOf(attacker, victim), friendlyFire)
		if amount <= 0 then return end
		local away = position - at
		Health.Damage(model, amount, {
			attacker = attacker,
			hitPart = "Torso",
			cause = opts.cause or "explosion",
			-- Thrown away from the blast if it kills them.
			direction = away.Magnitude > 1e-3 and away.Unit or Vector3.yAxis,
			at = at,
			explosive = true,
			armorRatio = armorRatio,
		})
		table.insert(hits, { model = model, damage = amount, victim = victim })
	end

	-- Players.
	for _, plr in ipairs(Players:GetPlayers()) do
		local position = Glacier.PositionOf(plr, "player")
		local puppet = position and Glacier.IsAlive(plr) and Glacier.PuppetOf(plr)
		if puppet then hurt(puppet, position, plr) end
	end

	-- NPCs.
	local npcs = Registry.NPC
	if npcs and npcs.List then
		for _, npc in ipairs(npcs.List()) do
			local model = npc.model
			if model and model.Parent and not model:GetAttribute("Dead") then
				local root = npc.root or model.PrimaryPart
				hurt(model, root and root.Position or model:GetPivot().Position, model)
			end
		end
	end

	-- Training dummies.
	for _, model in ipairs(CollectionService:GetTagged("TrainingDummy")) do
		if model:IsA("Model") and model:IsDescendantOf(workspace) and not model:GetAttribute("Dead") then
			hurt(model, model:GetPivot().Position, model)
		end
	end

	-- Breakable props, by the distance to their surface. Deferred: a barrel
	-- that sets off a barrel goes off after this one, not inside it.
	if opts.props ~= false and Registry.Props and Registry.Props.Blast then
		task.defer(function()
			Registry.Props.Blast(at, radius, function(distance)
				return GrenadeDefs.BlastDamage(def, distance, false, "enemy", true)
			end, attacker)
		end)
	end

	-- The thrower sees it land: a hit marker when it hurt anyone but them.
	if typeof(attacker) == "Instance" and attacker:IsA("Player") then
		local hurtOthers, killed = false, false
		for _, hit in ipairs(hits) do
			if hit.victim ~= attacker then
				hurtOthers = true
				if hit.model:GetAttribute("Dead") then killed = true end
			end
		end
		local remote = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("BulletFX")
		if hurtOthers and remote and remote:IsA("BaseRemoteEvent") then
			remote:FireClient(attacker, { hitmarker = true, killed = killed })
		end
	end
	return hits
end

Registry.Explosions = Explosions
return Explosions
