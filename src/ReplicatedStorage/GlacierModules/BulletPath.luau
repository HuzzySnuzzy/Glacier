-- ModuleScript: ReplicatedStorage.GlacierModules.BulletPath
--
-- WHERE A BULLET GOES after it meets something: through it, off it, or no
-- further. One function, run by the server to decide (WeaponServer) and by
-- the shooter's own client to draw the same thing at once (Player/Bullets).
-- The two agree because the only chance in it -- a ricochet -- is rolled
-- from the shot's own seed, which both already share for the spread.
--
-- AT EVERY SURFACE, in this order:
--
--   RICOCHET  the flatter the bullet meets it, the likelier it glances off:
--             chance at a grazing hit x the surface's bounce (metal most,
--             soft ground never), falling to none at maxAngle degrees off
--             the surface. Off it goes, mirrored with a little scatter, at
--             `damage` of what it carried.
--   PIERCE    otherwise, through it if it is thin enough: its thickness along
--             the bullet's line x its material's density is what that costs,
--             out of the weapon's penetration power. Each surface passed takes
--             a tenth of the damage and more the more of the power it ate.
--   STOP      otherwise. A body (anything with a Humanoid) always stops it.
--
-- WEAPON STATS (all optional):
--   penetration = 2.5        power, in studs of density-1 material (wood): a
--                            rifle ~2.5-3, a pistol ~1.2-1.5, 0 none. Left
--                            out: from the slot and damage; melee none.
--   ricochet = { chance = 0.25, maxAngle = 20, damage = 0.6, bounces = 1,
--                spread = 3 }  or false for never
-- CVARS: sv_penetration, sv_penetration_scale, sv_ricochet, sv_ricochet_scale.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))

local BulletPath = {}

local MAX_STEPS = 16
-- The longest single raycast. Roblox's raycasts have a length limit (15,000
-- studs), and a cast past it finds nothing -- a gun with a range of 100,000
-- hit no wall, no prop, nothing at all. A longer reach is cast in pieces of
-- this length, one after another, and reads as one unbroken stretch.
local MAX_CAST = 5000
local NUDGE = 0.03

-- Cost per stud through it. Anything unlisted: DEFAULT_DENSITY.
local DENSITY = {
	[Enum.Material.Glass] = 0.25,
	[Enum.Material.ForceField] = 0.1,
	[Enum.Material.Fabric] = 0.5,
	[Enum.Material.Foil] = 0.8,
	[Enum.Material.Wood] = 1,
	[Enum.Material.WoodPlanks] = 1,
	[Enum.Material.Plastic] = 1.2,        -- what most builds are: a rifle
	[Enum.Material.SmoothPlastic] = 1.2,  -- through a 1-stud wall at ~2/3,
	[Enum.Material.Neon] = 1.2,           -- a pistol at ~2/5
	[Enum.Material.Ice] = 2,
	[Enum.Material.Concrete] = 4,
	[Enum.Material.Brick] = 4,
	[Enum.Material.Cobblestone] = 5,
	[Enum.Material.Pebble] = 5,
	[Enum.Material.Marble] = 5,
	[Enum.Material.Granite] = 5,
	[Enum.Material.Slate] = 5,
	[Enum.Material.Metal] = 6,
	[Enum.Material.DiamondPlate] = 6,
	[Enum.Material.CorrodedMetal] = 6,
}
local DEFAULT_DENSITY = 2.5

-- How readily it throws a bullet back. Unlisted: 1.
local BOUNCE = {
	[Enum.Material.Metal] = 1.5,
	[Enum.Material.DiamondPlate] = 1.5,
	[Enum.Material.CorrodedMetal] = 1.3,
	[Enum.Material.Ice] = 1.2,
	[Enum.Material.Water] = 0.8,
	[Enum.Material.Plastic] = 0.8,
	[Enum.Material.SmoothPlastic] = 0.8,
	[Enum.Material.Wood] = 0.4,
	[Enum.Material.WoodPlanks] = 0.4,
	[Enum.Material.Glass] = 0.2,
	[Enum.Material.Fabric] = 0,
	[Enum.Material.Grass] = 0,
	[Enum.Material.Sand] = 0,
	[Enum.Material.Ground] = 0,
	[Enum.Material.Mud] = 0,
	[Enum.Material.Snow] = 0,
	[Enum.Material.LeafyGrass] = 0,
}

BulletPath.DENSITY = DENSITY
BulletPath.BOUNCE = BOUNCE

local function num(v, default)
	v = tonumber(v)
	if v == nil or v ~= v then return default end
	return v
end

-- The weapon's penetration power, scaled (0: it does not penetrate).
function BulletPath.Power(stats)
	if Config.Values.sv_penetration == false or type(stats) ~= "table" then return 0 end
	local power = tonumber(stats.penetration)
	if power == nil then
		if (tonumber(stats.range) or 500) < 20 then return 0 end   -- a blade
		local base = stats.slot == "primary" and 2.5 or 1.4
		power = base * math.clamp((tonumber(stats.damage) or 30) / 30, 0.75, 1.6)
	end
	return math.max(power, 0) * num(Config.Values.sv_penetration_scale, 1)
end

-- The weapon's ricochet settings, or nil for never.
function BulletPath.Ricochet(stats)
	if Config.Values.sv_ricochet == false or type(stats) ~= "table" then return nil end
	if stats.ricochet == false then return nil end
	if (tonumber(stats.range) or 500) < 20 then return nil end
	local r = type(stats.ricochet) == "table" and stats.ricochet or {}
	return {
		chance = num(r.chance, 0.25) * num(Config.Values.sv_ricochet_scale, 1),
		maxAngle = num(r.maxAngle, 20),
		damage = num(r.damage, 0.6),
		bounces = math.floor(num(r.bounces, 1)),
		spread = num(r.spread, 3),
	}
end

-- Something with a Humanoid -- a player, an NPC, a dummy: never pierced.
function BulletPath.IsBody(inst)
	local node = inst
	while node and node ~= workspace do
		if node:IsA("Model") and node:FindFirstChildOfClass("Humanoid") then return true end
		node = node.Parent
	end
	return false
end

-- COLLATERAL: a body costs a round sv_penetration_body of its power to go
-- through, and cuts its damage as a wall that costs that much would, up
-- to sv_collateral_max bodies -- or the weapon's own `collateral` (0:
-- never). Returns the cost and the most, or nil when every round stops in
-- the first body.
function BulletPath.BodyCost(stats)
	if Config.Values.sv_penetration == false then return nil end
	local cost = num(Config.Values.sv_penetration_body, 2.5)
	local most = math.floor(num(Config.Values.sv_collateral_max, 5))
	local own = type(stats) == "table" and tonumber(stats.collateral) or nil
	if own then most = math.floor(own) end
	if cost <= 0 or most <= 0 then return nil end
	return cost, most
end

-- What is left of a round's damage after a body, as for a wall of that cost.
function BulletPath.BodyMult(cost, power0)
	return math.clamp(0.9 - 0.6 * cost / math.max(power0 or 0, 1e-3), 0.1, 1)
end

-- The body (a Model with a Humanoid) `inst` is part of, or nil.
local function bodyModel(inst)
	local node = inst
	while node and node ~= workspace do
		if node:IsA("Model") and node:FindFirstChildOfClass("Humanoid") then return node end
		node = node.Parent
	end
	return nil
end

-- The body `inst` is part of, when that body is dead (its Dead attribute,
-- Health, or its Humanoid at 0): nothing a bullet stops at. Its ragdoll is
-- drawn elsewhere, on each client; what is left here is the body as it
-- stood, hidden, until it respawns or is cleared away.
function BulletPath.CorpseOf(inst)
	local node = inst
	while node and node ~= workspace do
		if node:IsA("Model") then
			local hum = node:FindFirstChildOfClass("Humanoid")
			if hum then
				if node:GetAttribute("Dead") == true or hum.Health <= 0 then return node end
				return nil
			end
		end
		node = node.Parent
	end
	return nil
end

-- LOOSE THINGS: a model with the attribute GlacierLoose, or anything in a
-- folder with it (workspace.WeaponDrops; a pack's own drops) -- a gun on
-- the floor, an item, a bag. Rounds go through them, as through the dead,
-- and push them: BulletPath.OnLoose(model, at, dir, stats) is called for
-- each one a round meets (the server sets it; nil on a client, where they
-- are only drawn).
function BulletPath.LooseOf(inst)
	local node, child = inst, nil
	while node and node ~= workspace do
		if node:GetAttribute("GlacierLoose") == true then
			if node:IsA("Folder") then return child end
			return node
		end
		child = node
		node = node.Parent
	end
	return nil
end

BulletPath.OnLoose = nil

-- PLAYER CLIPS: a part with the attribute PlayerClip is collision for
-- bodies only -- the invisible box a mesh prop is walked on by (Dev Tools'
-- Props tab makes them). Rounds go straight through it, to the mesh itself.
function BulletPath.IsClip(inst)
	return inst ~= nil and inst:GetAttribute("PlayerClip") == true
end

-- `params` with `model` left out too: a copy the first time, so the
-- caller's own is never changed.
local function without(params, model, copied)
	if not copied then
		local fresh = RaycastParams.new()
		fresh.FilterType = params.FilterType
		fresh.IgnoreWater = params.IgnoreWater
		fresh.CollisionGroup = params.CollisionGroup
		fresh.RespectCanCollide = params.RespectCanCollide
		local list = table.clone(params.FilterDescendantsInstances)
		table.insert(list, model)
		fresh.FilterDescendantsInstances = list
		return fresh
	end
	local list = params.FilterDescendantsInstances
	table.insert(list, model)
	params.FilterDescendantsInstances = list
	return params
end

-- A CAST FOR WHAT FLIES -- a rocket, a grenade, a special's bolt, a blast's
-- line of sight -- as workspace:Raycast, but straight through player clips
-- (the PlayerClip attribute: a prop's collision brush, a Zombies window's
-- blocker), as rounds go. `keep`: the clips found are left out of `params`
-- itself from now on (a projectile's own params); otherwise it is copied
-- the first time one is met, and the caller's never changes. (PlayerOnlyClip
-- and NPCClip parts are in collision groups nothing but movement meets,
-- so no cast finds them anyway.)
function BulletPath.CastPastClips(origin, move, params, keep)
	local p, copied = params, keep == true
	for _ = 1, 8 do
		local hit = workspace:Raycast(origin, move, p)
		if not (hit and BulletPath.IsClip(hit.Instance)) then return hit end
		if p.FilterType ~= Enum.RaycastFilterType.Exclude then return hit end
		p = without(p, hit.Instance, copied)
		copied = true
	end
	return nil
end

-- Where a ray entering `part` at `entry` along `dir` comes out, within
-- `reach` studs: cast back at it from beyond, against that part alone. nil
-- when it is thicker than that (the far point is still inside it).
local function exitOf(part, entry, dir, reach)
	if part:IsA("Terrain") then return nil end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { part }
	local far = entry + dir * reach
	local hit = workspace:Raycast(far, entry - far, params)
	if not hit then return nil end
	return hit.Position
end

local function scatter(dir, degrees, rng)
	if degrees <= 0 then return dir end
	local up = math.abs(dir.Y) < 0.99 and Vector3.yAxis or Vector3.xAxis
	local right = dir:Cross(up).Unit
	up = right:Cross(dir).Unit
	local a = rng:NextNumber(0, math.pi * 2)
	local r = math.tan(math.rad(rng:NextNumber() * degrees))
	return (dir + right * math.cos(a) * r + up * math.sin(a) * r).Unit
end

--=====================================================================
-- THE WALK: one bullet's state as it meets surfaces
--=====================================================================
-- Shared by a hitscan trace (one straight walk of the whole range) and a
-- flying bullet (a short walk each fixed step): the same rules, the same
-- seeded rolls, in the same order -- so the shooter's screen and the
-- server agree either way.

-- `params` seeing through water: a copy the first time.
local function throughWater(params, copied)
	if copied then
		params.IgnoreWater = true
		return params
	end
	local fresh = RaycastParams.new()
	fresh.FilterType = params.FilterType
	fresh.IgnoreWater = true
	fresh.CollisionGroup = params.CollisionGroup
	fresh.RespectCanCollide = params.RespectCanCollide
	fresh.FilterDescendantsInstances = table.clone(params.FilterDescendantsInstances)
	return fresh
end

local function newWalker(stats, params, seed, isBody)
	local power0 = BulletPath.Power(stats)
	local bodyCost, bodyMost = BulletPath.BodyCost(stats)
	return {
		isBody = isBody or BulletPath.IsBody,
		stats = stats,
		params = params,
		copied = false,
		power0 = power0,
		power = power0,
		ric = BulletPath.Ricochet(stats),
		rng = Random.new((tonumber(seed) or 0) + 104729),
		mult = 1,
		bounces = 0,
		bodies = 0,
		bodyCost = bodyCost,
		bodyMost = bodyMost,
		travelled = 0,
		surfaces = 0,
		done = false,
	}
end

-- Walks `w` from `from` along `d` (unit) for `length` studs, appending
-- segments (Trace's shape, below; unobstructed travel is kind "fly").
-- Returns where it got to and the way it is going there (a ricochet turns
-- it). w.done once something stops it.
local function walk(w, from, d, length, segments, minLeft)
	local left = length
	minLeft = minLeft or 1e-4
	for _ = 1, MAX_STEPS do
		-- UNDER WATER: it goes only so far (sv_water_bullet_reach), then stops.
		if w.waterEnd and not w.done then
			local rem = w.waterEnd - w.travelled
			if rem <= 1e-3 then
				w.done = true
				break
			end
			if left > rem then left = rem end
		end
		if left <= minLeft or w.done then break end
		if w.surfaces >= MAX_STEPS * 2 then
			w.done = true
			break
		end
		local params = w.params
		-- Cast at most MAX_CAST at a time until something is in the way or
		-- the reach runs out; clear air on the way is one "fly" stretch.
		local hit
		repeat
			local cast = math.min(left, MAX_CAST)
			hit = workspace:Raycast(from, d * cast, params)
			-- THE DEAD are not in the way: straight through, at no cost. (Only
			-- where the trace leaves things out, as every caller's does.) Nor
			-- are loose things, which the round pushes as it goes by.
			local skipped = 0
			while hit and skipped < 8 and params.FilterType == Enum.RaycastFilterType.Exclude do
				local corpse = BulletPath.CorpseOf(hit.Instance)
				local loose = not corpse and BulletPath.LooseOf(hit.Instance) or nil
				local clip = not (corpse or loose) and BulletPath.IsClip(hit.Instance) and hit.Instance or nil
				if not (corpse or loose or clip) then break end
				if loose and BulletPath.OnLoose then
					pcall(BulletPath.OnLoose, loose, hit.Position, d, w.stats)
				end
				params = without(params, corpse or loose or clip, w.copied)
				w.params = params
				w.copied = true
				skipped += 1
				hit = workspace:Raycast(from, d * cast, params)
			end
			if not hit then
				local last = segments[#segments]
				local to = from + d * cast
				if last and last.kind == "fly" and last.to == from and last.mult == w.mult and last.power == w.power then
					last.to = to
				else
					table.insert(segments, { from = from, to = to, mult = w.mult, dist = w.travelled, kind = "fly", power = w.power })
				end
				w.travelled += cast
				from = to
				left -= cast
			end
		until hit or left <= minLeft
		if not hit then
			left = 0
			break
		end
		w.surfaces += 1
		local seg = { from = from, to = hit.Position, mult = w.mult, dist = w.travelled, hit = hit, kind = "stop", power = w.power }
		table.insert(segments, seg)
		w.travelled += hit.Distance
		left -= hit.Distance
		from = hit.Position

		if hit.Material == Enum.Material.Water and not w.waterEnd then
			-- INTO WATER: a splash at the surface, and on under it -- slowed
			-- hard (half its damage left) and stopped within
			-- sv_water_bullet_reach studs, hitting what is under the surface.
			-- 0: water stops it, as before.
			local reach = math.max(tonumber(Config.Values.sv_water_bullet_reach) or 6, 0)
			if reach <= 0 then
				w.done = true
				break
			end
			seg.kind = "water"
			w.waterEnd = w.travelled + reach
			w.mult *= 0.5
			params = throughWater(params, w.copied)
			w.params = params
			w.copied = true
			from = hit.Position + d * NUDGE
			w.travelled += NUDGE
			left -= NUDGE
		elseif w.isBody(hit.Instance) then
			seg.kind = "body"
			-- Through it, while the round has the power and has not gone
			-- through its most: on from where it went in, the body left out.
			local model = bodyModel(hit.Instance)
			if not (w.bodyCost and model and w.bodies < w.bodyMost and w.power >= w.bodyCost
				and params.FilterType == Enum.RaycastFilterType.Exclude) then
				w.done = true
				break
			end
			w.bodies += 1
			w.power -= w.bodyCost
			w.mult *= BulletPath.BodyMult(w.bodyCost, w.power0)
			w.params = without(params, model, w.copied)
			w.copied = true
		else
			local material = hit.Material
			-- How flat it met the surface, in degrees off it: 0 grazing, 90 square.
			local angle = math.deg(math.asin(math.clamp(-d:Dot(hit.Normal), 0, 1)))
			local ric = w.ric

			local bounced = false
			if ric and w.bounces < ric.bounces and ric.maxAngle > 0 and angle < ric.maxAngle then
				local chance = ric.chance * (1 - angle / ric.maxAngle) * (BOUNCE[material] or 1)
				if chance > 0 and w.rng:NextNumber() < chance then
					d = scatter(d - 2 * d:Dot(hit.Normal) * hit.Normal, ric.spread, w.rng)
					from = hit.Position + hit.Normal * NUDGE
					w.mult *= ric.damage
					w.bounces += 1
					seg.kind = "ricochet"
					bounced = true
				end
			end

			if not bounced then
				local density = DENSITY[material] or DEFAULT_DENSITY
				if material == Enum.Material.Water or hit.Instance:IsA("Terrain") then density = math.huge end
				local pierced = false
				if w.power > 0 and density < math.huge then
					local exit = exitOf(hit.Instance, hit.Position, d, w.power / density + 0.05)
					if exit then
						local thickness = (exit - hit.Position).Magnitude
						local cost = thickness * density
						if cost <= w.power then
							w.power -= cost
							w.mult *= math.clamp(0.9 - 0.6 * cost / math.max(w.power0, 1e-3), 0.1, 1)
							seg.kind = "pierce"
							seg.exit = exit
							from = exit + d * NUDGE
							-- SOMETHING TOUCHING the far side -- a floor laid on
							-- the baseplate, two walls back to back: a ray from
							-- just past the exit starts inside it, and a ray never
							-- meets a part it starts inside, so the round went
							-- through it for nothing. A short look from just
							-- before the exit: another part there, and the next
							-- stretch starts before it, to meet it.
							local probe = workspace:Raycast(exit - d * NUDGE, d * (NUDGE * 2), w.params)
							if probe and probe.Instance ~= hit.Instance then
								from = exit - d * (NUDGE * 0.5)
							end
							w.travelled += thickness
							left -= thickness
							pierced = true
						end
					end
				end
				if not pierced then
					w.done = true
					break
				end
			end
		end
	end
	return from, d
end

-- The path from `origin` along `dir` (unit) for `range` studs, through the
-- world `params` sees. `isBody(instance)` says what is a body (default
-- BulletPath.IsBody). Returns a list of segments, in order:
--
--   { from, to, mult, dist,          -- the bullet's damage multiplier along
--                                    -- it, and the distance travelled at `from`
--     kind = "end" | "stop" | "body" | "pierce" | "ricochet",
--                                    -- (a "body" with more after it: the round
--                                    -- went through it -- COLLATERAL)
--     power,                         -- its penetration power left at `from`
--     hit = RaycastResult | nil,     -- what it met at `to`
--     exit = Vector3 | nil }         -- pierce: where it came out
function BulletPath.Trace(origin, dir, range, stats, params, seed, isBody)
	local w = newWalker(stats, params, seed, isBody)
	local segments = {}
	walk(w, origin, dir, range, segments, 0.05)
	local last = segments[#segments]
	if last and last.kind == "fly" then last.kind = "end" end
	return segments
end

--=====================================================================
-- FLIGHT: a bullet that travels, and drops
--=====================================================================
-- A real round: it leaves at `velocity`, gravity pulls it down, and it
-- takes time to get there. Stepped in FIXED steps (FLIGHT_STEP), never by
-- the frame, so every machine that flies the same shot -- the server, the
-- shooter, anyone watching -- puts it in the same place at the same age
-- and makes the same seeded rolls at the same surfaces.
--
-- WEAPON STATS (all optional; docs/BULLETS.md):
--   ballistic = false      this weapon stays hitscan (sv_ballistics 1)
--   bullet = {
--       speed = 2200,      studs/s it leaves at (sv_bullet_speed)
--       drop = 1,          of sv_gravity (sv_bullet_drop; 0: flies straight)
--       drag = 0.2,        AIR DRAG: the share of its speed lost a second
--                          (sv_bullet_drag; 0: none, up to 0.95). It slows
--                          as it flies, so it hangs longer and its path
--                          bends down harder the further it goes -- the
--                          real arc. A pistol round ~0.45, a rifle's 0.2,
--                          a sniper's 0.1.
--       dragDamage = false, its damage falls with that lost speed too
--                          (falloff already does this job; one or the other)
--       life = 3,          seconds before it is gone
--       size, color, model, trail -- how it looks (Player/Ballistics)
--   }
-- A blade (range under 20) is never ballistic.

BulletPath.FLIGHT_STEP = 1 / 120

-- Whether `stats` fires flying rounds.
-- SHOTGUNS: `pellets` rounds from one shot (2..32; 1 or none: the one round),
-- each its own path and its own `damage`, spread round the shot's direction
-- (the player's spread already in it) within `pelletSpread` degrees (the
-- cone's half-angle, 3 by default), evenly over the cone's face. Rolled from
-- the shot's seed, so the screen and the server get the same pellets. Each
-- pellet traces with seed + its number (its ricochets, its own).
function BulletPath.Pellets(stats)
	local n = math.floor(tonumber(type(stats) == "table" and stats.pellets) or 1)
	return math.clamp(n, 1, 32)
end

function BulletPath.PelletDirs(dir, stats, seed)
	local n = BulletPath.Pellets(stats)
	if n <= 1 then return { dir } end
	local half = math.rad(math.clamp(tonumber(stats.pelletSpread) or 3, 0, 45))
	local cf = CFrame.lookAt(Vector3.zero, dir)
	local out = {}
	for i = 1, n do
		local rng = Random.new((tonumber(seed) or 0) * 31 + i * 7919)
		local a = rng:NextNumber(0, math.pi * 2)
		local r = math.sqrt(rng:NextNumber()) * half
		out[i] = (cf.LookVector + cf.RightVector * math.tan(r * math.cos(a))
			+ cf.UpVector * math.tan(r * math.sin(a))).Unit
	end
	return out
end

-- A pellet's own seed (its ricochets) and its key among a shot's flights.
function BulletPath.PelletSeed(seed, i, n)
	if (n or 1) <= 1 then return seed end
	return (tonumber(seed) or 0) + i
end

-- A BLADE, a club, a pick: it is swung, and nothing leaves it -- no round, no streak behind
-- one, nothing to whiz past anybody.
function BulletPath.Blade(stats)
	return type(stats) == "table" and type(stats.projectile) ~= "table"
		and (stats.slot == "melee" or (tonumber(stats.range) or 500) < 20)
end

function BulletPath.Ballistic(stats)
	if type(stats) ~= "table" or Config.Values.sv_ballistics == false then return false end
	if stats.ballistic == false or type(stats.projectile) == "table" then return false end
	return not BulletPath.Blade(stats)
end

-- Its speed (studs/s), drop (of sv_gravity), life (seconds) and drag (the
-- share of speed lost a second).
function BulletPath.BulletOf(stats)
	local b = type(stats) == "table" and type(stats.bullet) == "table" and stats.bullet or {}
	local speed = math.max(num(b.speed, num(Config.Values.sv_bullet_speed, 2200)), 10)
	local drop = math.max(num(b.drop, num(Config.Values.sv_bullet_drop, 1)), 0)
	local life = math.clamp(num(b.life, 3), 0.1, 30)
	local drag = math.clamp(num(b.drag, num(Config.Values.sv_bullet_drag, 0.2)), 0, 0.95)
	return speed, drop, life, drag
end

-- The drag RATE (per second) for a share of speed lost a second.
function BulletPath.DragRate(share)
	share = math.clamp(tonumber(share) or 0, 0, 0.95)
	if share <= 0 then return 0 end
	return -math.log(1 - share)
end

-- A bullet leaving `origin` at `velocity`. Step it with StepFlight.
function BulletPath.NewFlight(origin, velocity, stats, params, seed, isBody)
	local w = newWalker(stats, params, seed, isBody)
	local _, drop, life, drag = BulletPath.BulletOf(stats)
	w.pos = origin
	w.vel = velocity
	w.drop = drop
	w.drag = BulletPath.DragRate(drag)
	w.dragDamage = type(stats) == "table" and type(stats.bullet) == "table" and stats.bullet.dragDamage == true
	w.life = life
	w.range = math.max(num(type(stats) == "table" and stats.range or nil, 500), 1)
	w.age = 0
	return w
end

-- One step of flight under `gravity` (studs/s^2; sv_gravity): the
-- segments it made, Trace's shape. Its last one is "end" when it ran out of
-- range or time. f.done once it is over.
--
-- `dt` is FLIGHT_STEP unless given. Every step ends exactly on the round's
-- true curve (gravity is constant, and the drag -- a pull back in step with
-- its speed, f.drag a second -- has an exact answer too), so a longer step
-- only cuts the corner between two points of it: by g * dt^2 / 8 -- at
-- 1/20 s, two hundredths of a stud. The server takes long steps (less
-- work); screens take short ones (a smooth trail), and both end each step
-- in the same place.
function BulletPath.StepFlight(f, gravity, dt)
	local segments = {}
	if f.done then return segments end
	dt = dt or BulletPath.FLIGHT_STEP
	f.age += dt
	local v0 = f.vel
	local fall = Vector3.new(0, -(gravity or 0) * f.drop, 0)
	local k = f.drag or 0
	local v1, move
	if k > 1e-6 then
		-- dv/dt = fall - k v: it tends to fall / k (how fast it would end
		-- up falling), closing the gap by e^(-k t).
		local e = math.exp(-k * dt)
		local terminal = fall / k
		v1 = terminal + (v0 - terminal) * e
		move = terminal * dt + (v0 - terminal) * ((1 - e) / k)
	else
		v1 = v0 + fall * dt
		move = (v0 + v1) * 0.5 * dt
	end
	local length = move.Magnitude
	local last = false
	if f.travelled + length >= f.range then
		length = math.max(f.range - f.travelled, 0)
		last = true
	end
	if f.age >= f.life then last = true end
	f.vel = v1
	if length > 1e-6 then
		local d = move.Unit
		local pos, dir = walk(f, f.pos, d, length, segments)
		f.pos = pos
		-- Its damage falling with the speed drag took (dragDamage).
		if f.dragDamage and k > 1e-6 then
			local left = math.exp(-k * f.age)
			for _, seg in ipairs(segments) do seg.mult *= left end
		end
		-- A ricochet turns it, and it comes off slower.
		if dir ~= d then f.vel = dir * (v1.Magnitude * 0.7) end
	end
	if last and not f.done then
		f.done = true
		local tail = segments[#segments]
		if tail and tail.kind == "fly" then tail.kind = "end" end
	end
	return segments
end

-- The point a path ends at, and the segment that ends it.
function BulletPath.End(segments)
	local last = segments[#segments]
	return last and last.to or nil, last
end

return BulletPath
