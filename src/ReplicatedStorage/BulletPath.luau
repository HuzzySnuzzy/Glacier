-- ModuleScript: ReplicatedStorage.BulletPath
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

local Config = require(ReplicatedStorage:WaitForChild("Config"))

local BulletPath = {}

local MAX_STEPS = 16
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
	isBody = isBody or BulletPath.IsBody
	local power0 = BulletPath.Power(stats)
	local power = power0
	local ric = BulletPath.Ricochet(stats)
	local rng = Random.new((tonumber(seed) or 0) + 104729)

	local segments = {}
	local from, d = origin, dir
	local left = range
	local travelled = 0
	local mult = 1
	local bounces = 0

	local copied = false
	local bodies = 0
	local bodyCost, bodyMost = BulletPath.BodyCost(stats)
	for _ = 1, MAX_STEPS do
		if left <= 0.05 then break end
		local hit = workspace:Raycast(from, d * left, params)
		-- THE DEAD are not in the way: straight through, at no cost. (Only
		-- where the trace leaves things out, as every caller's does.)
		local skipped = 0
		while hit and skipped < 8 and params.FilterType == Enum.RaycastFilterType.Exclude do
			local corpse = BulletPath.CorpseOf(hit.Instance)
			if not corpse then break end
			params = without(params, corpse, copied)
			copied = true
			skipped += 1
			hit = workspace:Raycast(from, d * left, params)
		end
		if not hit then
			table.insert(segments, { from = from, to = from + d * left, mult = mult, dist = travelled, kind = "end", power = power })
			break
		end
		local seg = { from = from, to = hit.Position, mult = mult, dist = travelled, hit = hit, kind = "stop", power = power }
		table.insert(segments, seg)
		travelled += hit.Distance
		left -= hit.Distance

		if isBody(hit.Instance) then
			seg.kind = "body"
			-- Through it, while the round has the power and has not gone
			-- through its most: on from where it went in, the body left out.
			local model = bodyModel(hit.Instance)
			if not (bodyCost and model and bodies < bodyMost and power >= bodyCost
				and params.FilterType == Enum.RaycastFilterType.Exclude) then
				break
			end
			bodies += 1
			power -= bodyCost
			mult *= BulletPath.BodyMult(bodyCost, power0)
			params = without(params, model, copied)
			copied = true
			from = hit.Position
		else
			local material = hit.Material
			-- How flat it met the surface, in degrees off it: 0 grazing, 90 square.
			local angle = math.deg(math.asin(math.clamp(-d:Dot(hit.Normal), 0, 1)))

			local bounced = false
			if ric and bounces < ric.bounces and ric.maxAngle > 0 and angle < ric.maxAngle then
				local chance = ric.chance * (1 - angle / ric.maxAngle) * (BOUNCE[material] or 1)
				if chance > 0 and rng:NextNumber() < chance then
					d = scatter(d - 2 * d:Dot(hit.Normal) * hit.Normal, ric.spread, rng)
					from = hit.Position + hit.Normal * NUDGE
					mult *= ric.damage
					bounces += 1
					seg.kind = "ricochet"
					bounced = true
				end
			end

			if not bounced then
				local density = DENSITY[material] or DEFAULT_DENSITY
				if material == Enum.Material.Water or hit.Instance:IsA("Terrain") then density = math.huge end
				local pierced = false
				if power > 0 and density < math.huge then
					local exit = exitOf(hit.Instance, hit.Position, d, power / density + 0.05)
					if exit then
						local thickness = (exit - hit.Position).Magnitude
						local cost = thickness * density
						if cost <= power then
							power -= cost
							mult *= math.clamp(0.9 - 0.6 * cost / math.max(power0, 1e-3), 0.1, 1)
							seg.kind = "pierce"
							seg.exit = exit
							from = exit + d * NUDGE
							travelled += thickness
							left -= thickness
							pierced = true
						end
					end
				end
				if not pierced then break end
			end
		end
	end
	return segments
end

-- The point a path ends at, and the segment that ends it.
function BulletPath.End(segments)
	local last = segments[#segments]
	return last and last.to or nil, last
end

return BulletPath
