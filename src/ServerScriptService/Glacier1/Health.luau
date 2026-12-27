-- ModuleScript: Health  (server)
-- Health, armour and hitgroup damage, modelled on CS 1.6.
--
-- child of Glacier1
--
-- State lives in Attributes on the target model, so it replicates to every
-- client for free -- a HUD just reads Attributes rather than needing its own
-- sync remote. Nothing writes those attributes except this module.
--
-- Works for anything with a Humanoid: player puppets, bots, test dummies.


local Health = {}

--=====================================================================
-- TUNING
--=====================================================================

Health.MAX_HEALTH = 100
Health.MAX_ARMOR  = 100

-- GUARDS (Health.AddGuard; Glacier.AddDamageGuard): a game's own say over a
-- hit before it lands -- Zombies' shield, taking a zombie's blow from the
-- front. Each is fn(model, amount, opts, owner) -> what lands (a number;
-- 0 stops it) or nil to leave it be. In the order added.
local guards = {}

function Health.AddGuard(fn)
	if type(fn) ~= "function" then return function() end end
	table.insert(guards, fn)
	return function()
		local i = table.find(guards, fn)
		if i then table.remove(guards, i) end
	end
end

-- CS 1.6 hitgroup multipliers. Legs hurt less, stomach more.
local HITGROUP = {
	Head           = { mult = 4.0,  group = "head" },
	Torso          = { mult = 1.0,  group = "chest" },
	HumanoidRootPart = { mult = 1.0, group = "chest" },
	["Left Arm"]   = { mult = 1.0,  group = "arm" },
	["Right Arm"]  = { mult = 1.0,  group = "arm" },
	["Left Leg"]   = { mult = 0.75, group = "leg" },
	["Right Leg"]  = { mult = 0.75, group = "leg" },
}

-- A WEAPON'S OWN, limb by limb, or its class's (ReplicatedStorage.GlacierModules.LimbDamage).
local LimbDamage = require(game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("LimbDamage"))

-- How much of the damage armour soaks. GoldSrc's flArmorBonus.
local ARMOR_BONUS = 0.5

--=====================================================================
-- ATTRIBUTES
--=====================================================================

local function humanoidOf(model)
	return model and model:FindFirstChildOfClass("Humanoid")
end

-- The player a body belongs to, or nil (an NPC, a dummy): a player's puppet
-- hangs in "<UserId>RawBody".
local Players = game:GetService("Players")
local function ownerOf(model)
	local body = model and model.Parent
	local id = body and tonumber(string.match(body.Name, "^(%d+)RawBody$"))
	return id and Players:GetPlayerByUserId(id) or nil
end
local warnedSelf = false

-- WHOSE SIDE: a player's team, or the team an NPC was spawned on (NPCTeam:
-- Zombies' companion). Read lazily, so requiring Health stays cheap.
local Config = nil
local function teamOf(x)
	if typeof(x) ~= "Instance" then return nil end
	if x:IsA("Player") then return x.Team and x.Team.Name or nil end
	local team = x:GetAttribute("NPCTeam")
	return type(team) == "string" and team or nil
end
local function friendlyFire()
	if not Config then
		local ok, c = pcall(require, game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("Config"))
		if ok then Config = c end
	end
	return Config ~= nil and Config.Values.mp_friendlyfire == true
end

function Health.Setup(model, opts)
	opts = opts or {}
	local hum = humanoidOf(model)
	if not hum then return false end

	local maxHp = opts.maxHealth or Health.MAX_HEALTH

	model:SetAttribute("MaxHealth", maxHp)
	model:SetAttribute("Health", opts.health or maxHp)
	model:SetAttribute("Armor", opts.armor or 0)
	model:SetAttribute("Helmet", opts.helmet or false)
	model:SetAttribute("Dead", false)

	-- The Humanoid is kept in sync so Roblox's own systems (nameplates,
	-- ragdoll on death) still behave, but this module is the source of truth.
	hum.MaxHealth = maxHp
	hum.Health = model:GetAttribute("Health")
	hum.BreakJointsOnDeath = false

	return true
end

function Health.Get(model)
	if not model then return nil end
	return {
		health = model:GetAttribute("Health") or 0,
		maxHealth = model:GetAttribute("MaxHealth") or Health.MAX_HEALTH,
		armor  = model:GetAttribute("Armor") or 0,
		helmet = model:GetAttribute("Helmet") == true,
		dead   = model:GetAttribute("Dead") == true,
	}
end

--=====================================================================
-- HITGROUP
--=====================================================================

function Health.HitgroupFor(partName)
	local entry = HITGROUP[partName]
	if entry then return entry.group, entry.mult end
	return "chest", 1.0
end

--=====================================================================
-- DAMAGE
--=====================================================================

-- GoldSrc armour: armour absorbs a share of the damage and is itself consumed.
-- Once it runs out the remainder passes through in full, so armour softens
-- rather than caps.
local function applyArmor(model, damage, armorRatio)
	local armor = model:GetAttribute("Armor") or 0
	if armor <= 0 then return damage, 0 end

	-- The share that gets through, never more than all of it: a ratio over 1
	-- (an AK's 1.55) would otherwise hurt an armoured body MORE than a bare
	-- one, and give it armour back.
	local reduced = damage * math.clamp(armorRatio, 0, 1)
	local armorDamage = (damage - reduced) * ARMOR_BONUS

	if armorDamage > armor then
		-- Armour breaks partway through: only what it could absorb counts.
		reduced = damage - (armor / ARMOR_BONUS)
		armorDamage = armor
	end

	model:SetAttribute("Armor", math.max(armor - armorDamage, 0))
	return math.max(reduced, 0), armorDamage
end

-- opts:
--   hitPart   BasePart or name  -- picks the hitgroup multiplier
--   attacker  Player or nil
--   cause     string or nil     -- what did it, when nobody did: "fall", "hunger"
--   stats     weapon module     -- armorRatio, falloff
--   armorRatio number           -- how much gets past armour, without a weapon
--                                  (an explosion's); else the weapon's, else 0.5
--   distance  studs             -- for falloff
--
-- Returns dealt, killed, hitgroup.
-- THE LAST THING THAT HURT EACH BODY, for the death that follows: which way
-- it was pushed (direction), where (at, a world point), the part, how hard
-- (damage), and whether it was a blast. What a ragdoll falls by
-- (PlayerLifecycleServer's BodyDied). Weak: it goes with the body.
local lastHit = setmetatable({}, { __mode = "k" })

function Health.LastHit(model)
	return lastHit[model]
end

-- WHAT A BODY'S CLIENTS NEED TO RAGDOLL IT (the BodyDied remote): the last
-- hit's push (dir, at, part, damage, blast) and the body's own velocity
-- (vel). Each client lays its ragdoll down from the pose it was drawing,
-- carrying on at vel, struck at `at` -- as Source does it, on the client.
-- Where something is, for the push below: a Player by their body, a model
-- by its pivot.
local function whereIs(x)
	if typeof(x) ~= "Instance" then return nil end
	if x:IsA("Player") then
		local raw = workspace:FindFirstChild(x.UserId .. "RawBody")
		x = raw
	end
	if not x then return nil end
	if x:IsA("BasePart") then return x.Position end
	if x:IsA("Model") then
		local ok, pivot = pcall(x.GetPivot, x)
		if ok then return pivot.Position end
	end
	return nil
end

-- GORE: what the killing blow takes off -- decided here, once, so every
-- screen sees the same body (sv_gore and the rest; Player/Ragdoll shows it).
local LIMBS = { "Left Arm", "Right Arm", "Left Leg", "Right Leg" }
local function goreOf(model, hit)
	if not Config then friendlyFire() end   -- (loads Config)
	local V = Config and Config.Values or {}
	if V.sv_gore == false or V.sv_blood == false or not hit then return nil end
	if ownerOf(model) and V.sv_gore_players ~= true then return nil end
	if model:GetAttribute("NoBlood") == true then return nil end
	-- A body of any shape has no limbs to lose (its parts are its own); one
	-- that shatters breaks whole.
	if model:GetAttribute("FreeBody") == true or model:GetAttribute("DeathEffect") == "Shatter" then return nil end
	local out = {}
	local function take(name)
		local p = model:FindFirstChild(name)
		if p and p:IsA("BasePart") and p.Transparency < 1 then table.insert(out, name) end
	end
	if hit.explosive then
		local chance = math.clamp(tonumber(V.sv_gore_limbs) or 0.5, 0, 1)
		for _, name in ipairs(LIMBS) do
			if math.random() < chance then take(name) end
		end
		if math.random() < chance * 0.5 then take("Head") end
	elseif hit.part == "Head" then
		if math.random() < math.clamp(tonumber(V.sv_gore_head) or 0.75, 0, 1) then take("Head") end
	elseif type(hit.part) == "string" and table.find(LIMBS, hit.part) then
		if (tonumber(hit.damage) or 0) >= (tonumber(V.sv_gore_limb_damage) or 25)
			and math.random() < math.clamp(tonumber(V.sv_gore_limbs) or 0.5, 0, 1) then
			take(hit.part)
		end
	elseif (tonumber(hit.damage) or 0) >= (tonumber(V.sv_gore_burst_damage) or 120) then
		-- A heavy kill to the body: a limb goes with it.
		take(LIMBS[math.random(1, #LIMBS)])
	end
	return #out > 0 and out or nil
end

function Health.RagdollInfo(model, velocity, extra)
	local hit = lastHit[model] or {}
	-- No way given (a blow from anything that did not say): away from
	-- whoever did it, so the body falls from them, not straight down.
	local dir = hit.direction
	if not dir and hit.attacker then
		local from, to = whereIs(hit.attacker), whereIs(model)
		if from and to then
			local d = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
			if d.Magnitude > 1e-3 then dir = d.Unit end
		end
	end
	local info = {
		dir = dir,
		at = hit.at,
		part = hit.part,
		damage = hit.damage,
		blast = hit.explosive or nil,
		vel = typeof(velocity) == "Vector3" and velocity or Vector3.zero,
		gore = goreOf(model, hit),
	}
	if type(extra) == "table" then
		for k, v in pairs(extra) do info[k] = v end
	end
	return info
end

function Health.Damage(model, amount, opts)
	opts = opts or {}
	local hum = humanoidOf(model)
	if not hum then return 0, false, nil end
	if model:GetAttribute("Dead") then return 0, false, nil end

	-- NOBODY IS HURT BY THEIR OWN GUN OR KNIFE (`stats` is the weapon's).
	-- No shot path should ever get here with the shooter as the victim; if
	-- one does, it is refused and said once, with where it came from, so the
	-- path can be found. A grenade carries no stats: your own HE still
	-- hurts you, as in CS.
	if opts.stats and opts.attacker ~= nil and ownerOf(model) == opts.attacker then
		if not warnedSelf then
			warnedSelf = true
			warn(("[Health] refused %s damage to %s from their own weapon -- report this; it came from:\n%s")
				:format(tostring(amount), tostring(opts.attacker), debug.traceback()))
		end
		return 0, false, nil
	end

	-- sv_cheats toys, held as attributes so nothing outside this module has to
	-- know they exist -- the console command that sets them doesn't need a
	-- table of its own, and they clear themselves when the rig is destroyed.
	-- Neither one blocks Health.Kill: `kill` is how you get out of god mode in
	-- Source too, and a round-end cleanup that couldn't kill a god-moded player
	-- would hang the round.
	if model:GetAttribute("God") then return 0, false, nil end
	-- SHELTERED (a game mode's: Zombies' teleporter while it warms up):
	-- nothing hurts it for now. Kill still does.
	if model:GetAttribute("Sheltered") then return 0, false, nil end
	-- AN NPC ON YOUR SIDE (spawned with a team) and you don't hurt each
	-- other -- a stray round, a knife, a grenade -- unless mp_friendlyfire.
	-- PLAYERS ON ONE SIDE neither: the same real team (not the "FFA" a
	-- free-for-all puts everyone on), or anyone at all with mp_coop -- every
	-- round, pellet, projectile and swing comes through here. Your own
	-- grenade still hurts you.
	do
		local victim = ownerOf(model) or model
		local by = opts.attacker
		local npcInvolved = not victim:IsA("Player")
			or (typeof(by) == "Instance" and not by:IsA("Player"))
		local side = npcInvolved and teamOf(victim)
		if side and side ~= "FFA" and teamOf(by) == side and by ~= victim and not friendlyFire() then
			return 0, false, nil
		end
		if not npcInvolved and typeof(by) == "Instance" and by:IsA("Player") and by ~= victim
			and not friendlyFire() then
			local coop = Config ~= nil and Config.Values.mp_coop == true
			local team = victim.Team
			if coop or (team ~= nil and team == by.Team and team.Name ~= "FFA") then
				return 0, false, nil
			end
		end
	end
	-- DOWN (a last stand, below): no more harm until it is up again, or it
	-- bleeds out (Health.Kill).
	if model:GetAttribute("Downed") == true then return 0, false, nil end

	-- A GAME'S GUARDS (above): a shield may take it.
	if #guards > 0 then
		local owner = ownerOf(model)
		for _, guard in ipairs(guards) do
			local ok, left = pcall(guard, model, amount, opts, owner)
			if not ok then
				warn("[Health] a damage guard failed: " .. tostring(left))
			elseif type(left) == "number" then
				amount = math.max(left, 0)
				if amount <= 0 then return 0, false, nil end
			end
		end
	end

	local hp = model:GetAttribute("Health")
	if hp == nil then
		-- Never set up. Do it now rather than silently no-op.
		Health.Setup(model)
		hp = model:GetAttribute("Health")
	end
	if hp <= 0 then return 0, false, nil end

	-- ---- hitgroup ----
	local partName = typeof(opts.hitPart) == "Instance" and opts.hitPart.Name or opts.hitPart
	-- A BODY OF ANY SHAPE (NPCRig, FreeBody) says part by part where it is
	-- hit (HitGroup): read as the stock part that means the same, so the
	-- hit groups and a weapon's limb-by-limb damage apply as ever.
	if model:GetAttribute("FreeBody") == true and partName then
		-- (A name the hit boxes made unique, "Leg#2", is the part named Leg.)
		local p = typeof(opts.hitPart) == "Instance" and opts.hitPart
			or model:FindFirstChild((tostring(partName):gsub("#%d+$", "")), true)
		local g = p and p:GetAttribute("HitGroup")
		partName = (g == "head" and "Head") or (g == "leg" and "Left Leg") or "Torso"
	end
	local group, mult = Health.HitgroupFor(partName)
	-- THE WEAPON'S SAY, limb by limb (LimbDamage): its own limbDamage, else
	-- its class's defaults.
	local limbMult, saidSo = LimbDamage.For(opts.stats, partName)
	if limbMult then mult = limbMult end
	-- A body's own say over a hitgroup (HitMult_head, HitMult_leg...): a
	-- game mode's -- Zombies' legs take full damage, as Call of Duty's do.
	-- Over a class default, not over what the weapon itself says.
	local own = tonumber(model:GetAttribute("HitMult_" .. group))
	if own and not saidSo then mult = math.max(own, 0) end

	-- A helmet negates the headshot multiplier for most weapons. In CS it's
	-- the single most valuable purchase for exactly this reason.
	if group == "head" and model:GetAttribute("Helmet") then
		local pierces = opts.stats and opts.stats.piercesHelmet
		if not pierces then
			mult = 1.0
			model:SetAttribute("Helmet", false) -- helmet is consumed
		end
	end

	local damage = amount * mult

	-- ---- range falloff ----
	local stats = opts.stats
	if stats and stats.falloffStart and opts.distance then
		local d = opts.distance
		if d > stats.falloffStart then
			local span = math.max((stats.falloffEnd or stats.range or 500) - stats.falloffStart, 1)
			local t = math.clamp((d - stats.falloffStart) / span, 0, 1)
			local floor = stats.falloffMin or 0.4
			damage = damage * (1 - t * (1 - floor))
		end
	end

	-- ---- armour ----
	local armorDamage = 0
	if group ~= "leg" then
		-- Kevlar doesn't cover legs, same as CS.
		local ratio = tonumber(opts.armorRatio) or (stats and stats.armorRatio) or 0.5
		damage, armorDamage = applyArmor(model, damage, math.max(ratio, 0))
	end

	damage = math.floor(damage + 0.5)

	-- ---- apply ----
	local newHp = math.max(hp - damage, 0)

	-- Buddha takes the hit and the armour loss but never the death, so the
	-- damage numbers stay honest while you test a spray at point blank.
	if newHp <= 0 and model:GetAttribute("Buddha") then
		newHp = 1
		damage = math.max(hp - 1, 0)
	end

	-- A LAST STAND (LastStand on the body, a game mode's: Zombies with a
	-- teammate): a lethal hit puts it DOWN instead -- 1 health, no more harm
	-- (above), WentDown fired; the game mode gets it up again (GetUp) or
	-- lets it bleed out (Kill).
	local wentDown = false
	if newHp <= 0 and model:GetAttribute("LastStand") == true then
		newHp = 1
		damage = math.max(hp - 1, 0)
		wentDown = true
	end

	model:SetAttribute("Health", newHp)
	hum.Health = newHp

	lastHit[model] = {
		direction = typeof(opts.direction) == "Vector3" and opts.direction or nil,
		at = typeof(opts.at) == "Vector3" and opts.at or nil,
		part = partName,
		damage = damage,
		explosive = opts.explosive == true,
		cause = opts.cause,
		attacker = opts.attacker,
		-- The weapon's table, when a weapon did it: whose kill it was, for
		-- the gun's XP (WeaponXPServer).
		stats = type(opts.stats) == "table" and opts.stats or nil,
	}

	if wentDown then
		model:SetAttribute("Downed", true)
		Health.WentDown:Fire(model, opts.attacker, group)
	end

	local killed = newHp <= 0
	if killed then
		-- How it died ("melee", "explosion", a grenade's kind...), for
		-- whoever hears of the kill: Zombies pays more for a knife.
		model:SetAttribute("DeathCause", type(opts.cause) == "string" and opts.cause or nil)
		model:SetAttribute("Dead", true)
		Health.Killed:Fire(model, opts.attacker, group)
	end
	
	
	-- opts.cause names what did it when nobody did ("fall", "hunger"), or how
	-- (a grenade's kind): the HUD's hurt line and the damage log say it.
	-- (The last: whether a blast did it -- Zombies takes legs off with one.)
	Health.Damaged:Fire(model, damage, opts.attacker, group, armorDamage, opts.cause, opts.explosive == true)

	return damage, killed, group
end

function Health.Heal(model, amount)
	if not model or model:GetAttribute("Dead") then return end
	local hp = model:GetAttribute("Health") or 0
	local maxHp = model:GetAttribute("MaxHealth") or Health.MAX_HEALTH
	local newHp = math.min(hp + amount, maxHp)
	model:SetAttribute("Health", newHp)
	local hum = humanoidOf(model)
	if hum then hum.Health = newHp end
end

function Health.GiveArmor(model, amount, helmet)
	if not model then return end
	local armor = model:GetAttribute("Armor") or 0
	model:SetAttribute("Armor", math.min(armor + amount, Health.MAX_ARMOR))
	if helmet ~= nil then
		model:SetAttribute("Helmet", helmet)
	end
end

-- Direct kill, bypassing armour, hitgroups and falloff. For round-end cleanup,
-- world kills (fall damage, out-of-bounds) and admin commands.
--
-- Deliberately does NOT route through Damage(): armour would soak part of it,
-- and Damaged would fire with a fabricated hitgroup that the killfeed would
-- then have to special-case.
function Health.Kill(model, attacker, reason)
	if not model then return false end
	local hum = humanoidOf(model)
	if not hum then return false end
	if model:GetAttribute("Dead") then return false end

	model:SetAttribute("Health", 0)
	model:SetAttribute("Dead", true)
	hum.Health = 0
	-- Nothing pushed it: whatever last hurt it, a while ago, is not why it fell.
	lastHit[model] = { cause = reason }

	Health.Killed:Fire(model, attacker, reason or "world")
	return true
end

function Health.Revive(model, opts)
	Health.Setup(model, opts)
end

-- Up again from a last stand, with `hp` (half its most, by default).
function Health.GetUp(model, hp)
	if not model or model:GetAttribute("Dead") then return false end
	if model:GetAttribute("Downed") ~= true then return false end
	local maxHp = tonumber(model:GetAttribute("MaxHealth")) or 100
	local newHp = math.clamp(tonumber(hp) or maxHp * 0.5, 1, maxHp)
	model:SetAttribute("Downed", nil)
	model:SetAttribute("Health", newHp)
	local hum = humanoidOf(model)
	if hum then hum.Health = newHp end
	return true
end

--=====================================================================
-- EVENTS
--=====================================================================

-- BindableEvents so game logic (scoring, killfeed, respawn) can subscribe
-- without this module knowing anything about it.
Health.Damaged = Instance.new("BindableEvent", game.ReplicatedStorage:WaitForChild("GlacierRemotes"))
Health.Killed  = Instance.new("BindableEvent")
-- (model, attacker, group): a body with LastStand went down instead of dying.
Health.WentDown = Instance.new("BindableEvent")
Health.WentDown.Name = "OnWentDown"
Health.WentDown.Parent = game:GetService("ServerStorage")
Health.Damaged.Name = "OnDamage"
return Health