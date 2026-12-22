-- ModuleScript: ReplicatedStorage.GlacierModules.WeaponTuning
-- Live edits to weapon module stats, in both VMs.
--
-- A weapon module is a ModuleScript that returns a table, and require() caches
-- that table per VM -- so writing a field into it changes the weapon for
-- everything in that VM that reads it, immediately and with no reload. That is
-- the whole mechanism. This module is the bookkeeping around it: which fields
-- may be edited, what they were before, and how to get the change into the
-- OTHER VM (WeaponTuneServer owns that half).
--
-- IT DOES NOT SAVE. Edits live until the server restarts. Export() prints the
-- changed fields as a paste-ready snippet, which is the point: tune it in
-- game, then put the numbers in the module.
--
-- Fields are addressed by dotted path -- "damage", "accuracy.moving",
-- "recoil.pattern" is refused (see EDITABLE below).
--
-- THE WEAPON LAB (`wedit`) is built on three more things here:
--   SCHEMA   the fields it knows: their group, range and what they mean. A
--            schema field the weapon does not have can be ADDED (a rifle
--            given a projectile, a pistol given pellets); its "original" is
--            then none, and restoring it takes the field away again -- and
--            any table that was made to hold it.
--   MODS     ready-made changes ("Rocket Launcher", "Laser Beam"...). Each is
--            worked out from what the weapon SHIPPED with, so turning one on
--            twice changes nothing more, and it is "on" exactly while the
--            weapon still has its values. Turning one off restores the
--            fields it changed.
--   Stats    the numbers the lab shows: damage a second, time to kill,
--            mag dump.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local WeaponRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("WeaponRegistry"))

local WeaponTuning = {}

-- [class] = { [path] = originalValue }. Only paths that have actually been
-- changed appear, and the value is what the module shipped with -- which is
-- what makes Reset and Export possible without re-reading the source.
local originals = {}

-- The original of a field that was not there: restoring it removes it.
local NONE = setmetatable({}, { __tostring = function() return "(none)" end })
WeaponTuning.NONE = NONE

-- [class] = { [tablePath] = what was there before (NONE, or false) }: the
-- tables made to hold an added field, taken away again with the last of
-- their changed fields.
local made = {}

--=====================================================================
-- PATHS
--=====================================================================

-- Only scalars. A weapon's recoil pattern is a hundred Vector2s and its
-- animation table is a set of asset ids; neither belongs behind a text box,
-- and letting a path reach them is how you end up with a half-written pattern
-- and no way back.
local function isEditable(value)
	local t = typeof(value)
	return t == "number" or t == "boolean" or t == "string"
end

WeaponTuning.IsEditable = isEditable

local function split(path)
	local parts = {}
	for part in string.gmatch(tostring(path), "[^%.]+") do
		table.insert(parts, part)
	end
	return parts
end

-- Returns the table holding the final key, and that key. With `create`
-- (a class name), missing tables on the way are made -- and a `false` in the
-- way (ricochet = false) replaced -- and remembered in `made`, so Reset can
-- put them back.
local function resolve(stats, path, create)
	local parts = split(path)
	if #parts == 0 then return nil end

	local holder = stats
	for i = 1, #parts - 1 do
		local nextHolder = holder[parts[i]]
		if type(nextHolder) ~= "table" then
			if not create or (nextHolder ~= nil and nextHolder ~= false) then return nil end
			local tablePath = table.concat(parts, ".", 1, i)
			made[create] = made[create] or {}
			if made[create][tablePath] == nil then
				made[create][tablePath] = (nextHolder == nil) and NONE or nextHolder
			end
			nextHolder = {}
			holder[parts[i]] = nextHolder
		end
		holder = nextHolder
	end
	return holder, parts[#parts]
end

--=====================================================================
-- SCHEMA: the fields the weapon lab knows
--=====================================================================
-- kind     "number" | "bool" | "choice"
-- min/max  the slider's range (typing in All fields can go past it)
-- step     the slider's notch; `whole` rounds to a whole number
-- floor/ceil   hard limits Set keeps any value inside
-- default  what the engine uses when the weapon leaves it out (shown only)
-- parentOnly   only set where its table already is: accuracy.* and recoil.*
--          are read with no defaults, so a lone accuracy.base on a knife
--          would break its next swing
-- text     what it does, under the slider

WeaponTuning.GROUPS = { "Damage", "Firing", "Accuracy & recoil", "Bullet flight", "Hitscan beam",
	"Projectile", "Movement" }

WeaponTuning.SCHEMA = {
	-- DAMAGE
	{ path = "damage", group = "Damage", label = "Damage", kind = "number", min = 0, max = 500, step = 1,
		floor = 0, default = 25, text = "hit points a round takes off, body shot, before armour" },
	{ path = "range", group = "Damage", label = "Range", kind = "number", min = 10, max = 5000, step = 10,
		floor = 1, default = 500, text = "studs a round reaches" },
	{ path = "pellets", group = "Damage", label = "Pellets", kind = "number", min = 1, max = 32, step = 1,
		whole = true, floor = 1, ceil = 32, default = 1, text = "rounds each shot fires, a shotgun's spread" },
	{ path = "pelletSpread", group = "Damage", label = "Pellet spread", kind = "number", min = 0, max = 45, step = 0.5,
		floor = 0, default = 3, text = "degrees the pellets scatter" },
	{ path = "penetration", group = "Damage", label = "Penetration", kind = "number", min = 0, max = 100, step = 0.5,
		floor = 0, default = 3, text = "studs of wood a round goes through; a body costs 2.5" },
	{ path = "collateral", group = "Damage", label = "Collateral", kind = "number", min = 0, max = 20, step = 1,
		whole = true, floor = 0, default = 3, text = "bodies one round goes through" },
	{ path = "armorRatio", group = "Damage", label = "Through armour", kind = "number", min = 0, max = 1, step = 0.05,
		floor = 0, default = 0.5, text = "share of the damage that gets past kevlar" },
	{ path = "piercesHelmet", group = "Damage", label = "Pierces helmets", kind = "bool", default = false,
		text = "a headshot through a helmet still counts double" },

	-- FIRING
	{ path = "fireRate", group = "Firing", label = "Fire rate", kind = "number", min = 30, max = 3000, step = 10,
		floor = 1, default = 600, text = "rounds a minute" },
	{ path = "isAuto", group = "Firing", label = "Automatic", kind = "bool", default = false,
		text = "hold to keep firing" },
	{ path = "bottomless", group = "Firing", label = "Bottomless mag", kind = "bool", default = false,
		text = "fires without spending a round: never empties, never reloads" },
	{ path = "stuckTrigger", group = "Firing", label = "Trigger sticks", kind = "bool", default = false,
		text = "fire it once and it fires by itself until you lose it; put away, it waits" },
	{ path = "magSize", group = "Firing", label = "Magazine", kind = "number", min = 1, max = 500, step = 1,
		whole = true, floor = 1, default = 30, text = "rounds a load (reload to fill a bigger one)" },
	{ path = "reloadTime", group = "Firing", label = "Reload time", kind = "number", min = 0.05, max = 10, step = 0.05,
		floor = 0.05, default = 2.5, text = "seconds" },
	{ path = "equipTime", group = "Firing", label = "Draw time", kind = "number", min = 0, max = 5, step = 0.05,
		floor = 0, default = 1, text = "seconds after drawing it before it fires" },

	-- ACCURACY & RECOIL (radians for the cone, degrees for the kick)
	{ path = "accuracy.base", group = "Accuracy & recoil", label = "Spread, still", kind = "number", min = 0, max = 0.1,
		step = 0.0005, floor = 0, parentOnly = true, text = "the cone standing still, first shot" },
	{ path = "accuracy.moving", group = "Accuracy & recoil", label = "Spread, running", kind = "number", min = 0, max = 0.5,
		step = 0.005, floor = 0, parentOnly = true, text = "added at a full run" },
	{ path = "accuracy.air", group = "Accuracy & recoil", label = "Spread, in the air", kind = "number", min = 0, max = 1,
		step = 0.01, floor = 0, parentOnly = true, text = "added while jumping" },
	{ path = "accuracy.perShot", group = "Accuracy & recoil", label = "Spread per shot", kind = "number", min = 0, max = 0.05,
		step = 0.0005, floor = 0, parentOnly = true, text = "how a spray opens up" },
	{ path = "accuracy.max", group = "Accuracy & recoil", label = "Spread at most", kind = "number", min = 0, max = 1,
		step = 0.01, floor = 0, parentOnly = true, text = "the widest a spray gets" },
	{ path = "recoil.scale", group = "Accuracy & recoil", label = "Recoil", kind = "number", min = 0, max = 5, step = 0.05,
		floor = 0, parentOnly = true, default = 1, text = "how far the pattern climbs (0: none)" },
	{ path = "recoil.jitterDegrees", group = "Accuracy & recoil", label = "Recoil shake", kind = "number", min = 0, max = 5,
		step = 0.05, floor = 0, parentOnly = true, default = 0, text = "degrees of random wobble a shot" },
	{ path = "recoil.firstShotKick", group = "Accuracy & recoil", label = "First-shot kick", kind = "number", min = 0, max = 15,
		step = 0.25, floor = 0, parentOnly = true, default = 0, text = "degrees the view jolts on the first shot" },

	-- BULLET FLIGHT
	{ path = "ballistic", group = "Bullet flight", label = "Rounds fly", kind = "bool", default = true,
		text = "off: hitscan, there the instant you fire" },
	{ path = "bullet.speed", group = "Bullet flight", label = "Speed", kind = "number", min = 50, max = 6000, step = 10,
		floor = 10, default = 2200, text = "studs a second it leaves at" },
	{ path = "bullet.drop", group = "Bullet flight", label = "Drop", kind = "number", min = 0, max = 5, step = 0.05,
		floor = 0, default = 1, text = "of gravity; 0 flies flat" },
	{ path = "bullet.drag", group = "Bullet flight", label = "Drag", kind = "number", min = 0, max = 0.95, step = 0.01,
		floor = 0, ceil = 0.95, default = 0.2, text = "share of its speed lost a second" },
	{ path = "ricochet.chance", group = "Bullet flight", label = "Ricochet chance", kind = "number", min = 0, max = 1,
		step = 0.05, floor = 0, ceil = 1, default = 0.25, text = "of a grazing hit glancing off" },
	{ path = "ricochet.maxAngle", group = "Bullet flight", label = "Ricochet angle", kind = "number", min = 0, max = 90,
		step = 1, floor = 0, default = 20, text = "degrees off the surface it can still glance" },
	{ path = "ricochet.bounces", group = "Bullet flight", label = "Ricochets", kind = "number", min = 0, max = 10,
		step = 1, whole = true, floor = 0, default = 1, text = "most glances a shot" },
	{ path = "ricochet.damage", group = "Bullet flight", label = "Ricochet damage", kind = "number", min = 0, max = 1,
		step = 0.05, floor = 0, default = 0.6, text = "of what it carried, after a glance" },
	{ path = "ricochet.spread", group = "Bullet flight", label = "Ricochet scatter", kind = "number", min = 0, max = 45,
		step = 0.5, floor = 0, default = 3, text = "degrees off the mirror direction" },

	-- HITSCAN BEAM
	{ path = "beam.width", group = "Hitscan beam", label = "Beam width", kind = "number", min = 0.01, max = 3, step = 0.01,
		floor = 0.01, default = 0.12, text = "studs" },
	{ path = "beam.life", group = "Hitscan beam", label = "Beam fade", kind = "number", min = 0, max = 4, step = 0.05,
		floor = 0, default = 0.8, text = "seconds it takes to fade" },
	{ path = "beam.transparency", group = "Hitscan beam", label = "Beam see-through", kind = "number", min = 0, max = 0.95,
		step = 0.05, floor = 0, ceil = 0.95, default = 0.1, text = "how see-through it starts" },
	{ path = "beam.glow", group = "Hitscan beam", label = "Beam glows", kind = "bool", default = true, text = "neon" },
	{ path = "beam.shrink", group = "Hitscan beam", label = "Beam thins", kind = "bool", default = true,
		text = "it thins as it fades" },

	-- PROJECTILE
	{ path = "projectile.speed", group = "Projectile", label = "Speed", kind = "number", min = 10, max = 1500, step = 5,
		floor = 1, default = 120, text = "studs a second it is launched at" },
	{ path = "projectile.gravity", group = "Projectile", label = "Gravity", kind = "number", min = 0, max = 3, step = 0.05,
		floor = 0, default = 0.5, text = "of gravity; 0 flies straight, as a rocket" },
	{ path = "projectile.radius", group = "Projectile", label = "Size", kind = "number", min = 0, max = 4, step = 0.05,
		floor = 0, ceil = 4, default = 0.25, text = "how fat it is for hitting" },
	{ path = "projectile.life", group = "Projectile", label = "Life", kind = "number", min = 0.2, max = 20, step = 0.1,
		floor = 0.1, default = 3, text = "seconds before it is gone (or goes off)" },
	{ path = "projectile.launchSpeed", group = "Projectile", label = "Launch speed", kind = "number", min = 0,
		max = 1500, step = 5, floor = 0, text = "studs a second it leaves the tube at; below Speed, a motor takes it up" },
	{ path = "projectile.ignite", group = "Projectile", label = "Motor lights after", kind = "number", min = 0, max = 2,
		step = 0.01, floor = 0, default = 0.15, text = "seconds it coasts first" },
	{ path = "projectile.thrust", group = "Projectile", label = "Thrust", kind = "number", min = 10, max = 5000, step = 10,
		floor = 1, text = "studs a second it gains each second once lit" },
	{ path = "projectile.pierce", group = "Projectile", label = "Pierce", kind = "number", min = 0, max = 10, step = 1,
		whole = true, floor = 0, default = 0, text = "bodies it goes through" },
	{ path = "projectile.heal", group = "Projectile", label = "Heals", kind = "number", min = 0, max = 100, step = 1,
		floor = 0, default = 0, text = "hit points it gives a teammate it reaches" },
	{ path = "projectile.explode.grade", group = "Projectile", label = "Blast size", kind = "choice",
		options = { "small", "medium", "large" }, default = "medium", text = "the look and the sound" },
	{ path = "projectile.explode.radius", group = "Projectile", label = "Blast radius", kind = "number", min = 1, max = 80,
		step = 1, floor = 0, default = 20, text = "studs it reaches" },
	{ path = "projectile.explode.damage", group = "Projectile", label = "Blast damage", kind = "number", min = 0, max = 1000,
		step = 5, floor = 0, default = 98, text = "hit points at its centre" },
	{ path = "projectile.explode.selfDamage", group = "Projectile", label = "Blast on yourself", kind = "number", min = 0,
		max = 1, step = 0.05, floor = 0, default = 0.85, text = "share you take from your own" },
	{ path = "projectile.explode.armorRatio", group = "Projectile", label = "Blast through armour", kind = "number",
		min = 0, max = 1, step = 0.05, floor = 0, default = 0.75, text = "share that gets past kevlar" },
	{ path = "projectile.explode.onExpire", group = "Projectile", label = "Goes off in the air", kind = "bool",
		default = true, text = "also when its life runs out, not only on a hit" },

	-- MOVEMENT
	{ path = "maxPlayerSpeed", group = "Movement", label = "Run speed", kind = "number", min = 2, max = 60, step = 0.5,
		floor = 0.5, default = 22.7, text = "studs a second while it is in your hands" },

	-- Used by mods; listed under All fields once a weapon has them.
	{ path = "scope.zoom", group = "Scope", label = "Scope zoom", kind = "number", min = 1, max = 90, step = 1,
		floor = 1, default = 40, text = "field of view while scoped" },
	{ path = "scope.overlay", group = "Scope", label = "Scope picture", kind = "bool", default = false,
		text = "a black lens over the screen" },
	{ path = "scope.spread", group = "Scope", label = "Scoped spread", kind = "number", min = 0, max = 2, step = 0.05,
		floor = 0, default = 0.6, text = "inaccuracy while scoped, times this" },
	{ path = "scope.sensitivity", group = "Scope", label = "Scoped look speed", kind = "number", min = 0.05, max = 2,
		step = 0.05, floor = 0.05, default = 0.7, text = "look speed while scoped, times this" },
	{ path = "tracer.chance", group = "Bullet flight", label = "Tracers", kind = "number", min = 0, max = 1, step = 0.05,
		floor = 0, ceil = 1, default = 1, text = "share of rounds that glow" },
	-- Player/BarrelHeat: drawn on each screen, never sent anywhere.
	{ path = "barrelGlow", group = "Barrel heat", label = "Barrel glows", kind = "bool", default = false,
		text = "parts named Barrel glow red to orange through a long burst" },
	{ path = "heat.perShot", group = "Barrel heat", label = "Heat a shot", kind = "number", min = 0, max = 0.5, step = 0.01,
		floor = 0, ceil = 1, default = 0.06, text = "smoke shows past 0.25 once you stop" },
	{ path = "heat.cool", group = "Barrel heat", label = "Cools", kind = "number", min = 0.01, max = 2, step = 0.01,
		floor = 0, ceil = 10, default = 0.22, text = "heat lost a second" },
}

WeaponTuning.SCHEMA_BY_PATH = {}
for _, field in ipairs(WeaponTuning.SCHEMA) do WeaponTuning.SCHEMA_BY_PATH[field.path] = field end

--=====================================================================
-- MODS: ready-made changes
--=====================================================================
-- edits(base) returns { [path] = value }, worked out from `base(path)`:
-- what the weapon SHIPPED with (or nil). So a mod is the same however often
-- it is turned on, and it is "on" exactly while the weapon still has every
-- one of its values. `roll` mods (Chaos) are rolled on the server, fresh each
-- press, and are never "on".

local function num(v, default)
	if type(v) == "number" and v == v then return v end
	return default
end

local function round(v, step)
	step = step or 1
	return math.floor(v / step + 0.5) * step
end

WeaponTuning.MODS = {
	{ id = "laser", name = "Laser Beam", colour = Color3.fromRGB(255, 92, 130),
		text = "Hitscan, dead on, no kick -- and a beam you can see.",
		edits = function(base)
			return {
				ballistic = false, range = math.max(num(base("range"), 500), 2000),
				["accuracy.base"] = 0, ["accuracy.moving"] = 0, ["accuracy.air"] = 0, ["accuracy.perShot"] = 0,
				["recoil.scale"] = 0, ["recoil.jitterDegrees"] = 0,
				["beam.width"] = 0.16, ["beam.life"] = 0.45, ["beam.glow"] = true, ["beam.shrink"] = true,
			}
		end },
	{ id = "minigun", name = "Minigun", colour = Color3.fromRGB(255, 170, 60),
		text = "Triple the rate, a belt for a magazine, and it barely climbs.",
		edits = function(base)
			return {
				isAuto = true, fireRate = math.min(round(num(base("fireRate"), 600) * 3, 10), 2400),
				magSize = math.max(round(num(base("magSize"), 30) * 5), 150),
				["recoil.scale"] = round(num(base("recoil.scale"), 1) * 0.35, 0.05),
			}
		end },
	{ id = "upgrade", name = "Upgrade (Pack-a-Punch)", colour = Color3.fromRGB(190, 90, 255),
		text = "Double the damage and the magazine, a quarter faster, a third less kick.",
		edits = function(base)
			return {
				damage = round(num(base("damage"), 25) * 2),
				magSize = math.max(round(num(base("magSize"), 30) * 2), 1),
				fireRate = math.min(round(num(base("fireRate"), 600) * 1.25, 10), 2400),
				["recoil.scale"] = round(num(base("recoil.scale"), 1) * 0.67, 0.05),
			}
		end },
	{ id = "shotgun", name = "Shotgun Everything", colour = Color3.fromRGB(230, 120, 80),
		text = "Nine pellets a shot, each a third of a round.",
		edits = function(base)
			return {
				pellets = 9, pelletSpread = 6,
				damage = math.max(round(num(base("damage"), 25) * 0.4), 6),
				fireRate = math.min(num(base("fireRate"), 600), 90), isAuto = false,
			}
		end },
	{ id = "trench", name = "Trench Gun Madness", colour = Color3.fromRGB(205, 125, 60),
		text = "Twelve pellets, 2400 rounds a minute, a bottomless mag. The server will not thank you.",
		edits = function(base)
			return {
				pellets = 12, pelletSpread = 8, isAuto = true, fireRate = 2400, bottomless = true,
				damage = math.max(round(num(base("damage"), 25) * 0.5), 5),
				["recoil.scale"] = 0.15,
			}
		end },
	-- The old mod menus' glitch: a rapid-fire loop left running on one gun.
	{ id = "stuck", name = "Stuck Trigger", colour = Color3.fromRGB(215, 95, 45),
		text = "Fire it once and it never stops. Swap away and it waits; swap back and it is off again.",
		edits = function(base)
			return {
				stuckTrigger = true, bottomless = true,
				fireRate = math.max(num(base("fireRate"), 600), math.min(round(num(base("fireRate"), 600) * 4, 10), 1200)),
			}
		end },
	{ id = "onetap", name = "One Tap", colour = Color3.fromRGB(240, 70, 70),
		text = "Anything it touches dies. Range does not matter.",
		edits = function()
			return { damage = 999, armorRatio = 1, piercesHelmet = true }
		end },
	{ id = "railgun", name = "Railgun", colour = Color3.fromRGB(120, 200, 255),
		text = "Hitscan through walls and every body in a line. Slow to fire.",
		edits = function(base)
			return {
				ballistic = false, damage = math.max(round(num(base("damage"), 25) * 4), 200),
				penetration = 100, collateral = 12, isAuto = false, fireRate = 40,
				range = math.max(num(base("range"), 500), 4000),
				["beam.width"] = 0.32, ["beam.life"] = 1.4, ["beam.glow"] = true, ["beam.shrink"] = true,
			}
		end },
	{ id = "rocket", name = "Rocket Launcher", colour = Color3.fromRGB(255, 120, 40),
		text = "Kicked out slow, then the motor lights. Goes off big. Mind your feet.",
		edits = function()
			return {
				["projectile.speed"] = 170, ["projectile.launchSpeed"] = 30, ["projectile.ignite"] = 0.12,
				["projectile.thrust"] = 600, ["projectile.gravity"] = 0.15, ["projectile.radius"] = 0.4,
				["projectile.life"] = 6, ["projectile.explode.grade"] = "large",
				["projectile.explode.radius"] = 24, ["projectile.explode.damage"] = 140,
				["projectile.explode.selfDamage"] = 0.5, ["projectile.explode.onExpire"] = true,
				fireRate = 60, isAuto = false,
			}
		end },
	{ id = "grenade", name = "Grenade Launcher", colour = Color3.fromRGB(150, 200, 90),
		text = "Lobbed rounds that burst where they land.",
		edits = function()
			return {
				["projectile.speed"] = 90, ["projectile.gravity"] = 1, ["projectile.radius"] = 0.3,
				["projectile.life"] = 4, ["projectile.explode.grade"] = "medium",
				["projectile.explode.radius"] = 16, ["projectile.explode.damage"] = 100,
				["projectile.explode.selfDamage"] = 0.5, ["projectile.explode.onExpire"] = true,
				fireRate = 90, isAuto = false,
			}
		end },
	{ id = "explosive", name = "Explosive Rounds", colour = Color3.fromRGB(255, 200, 70),
		text = "Every round goes off where it hits. Keeps its fire rate.",
		edits = function()
			return {
				["projectile.speed"] = 700, ["projectile.gravity"] = 0.15, ["projectile.radius"] = 0.15,
				["projectile.life"] = 2, ["projectile.explode.grade"] = "small",
				["projectile.explode.radius"] = 8, ["projectile.explode.damage"] = 45,
				["projectile.explode.selfDamage"] = 0.25, ["projectile.explode.onExpire"] = false,
			}
		end },
	{ id = "moon", name = "Moon Bullets", colour = Color3.fromRGB(190, 180, 255),
		text = "Slow, floaty rounds you can watch the whole way.",
		edits = function()
			return { ballistic = true, ["bullet.speed"] = 160, ["bullet.drop"] = 0.08, ["bullet.drag"] = 0,
				["tracer.chance"] = 1 }
		end },
	{ id = "banana", name = "Banana Arc", colour = Color3.fromRGB(255, 230, 90),
		text = "Rounds lobbed like a mortar. Aim high.",
		edits = function()
			return { ballistic = true, ["bullet.speed"] = 240, ["bullet.drop"] = 3, ["bullet.drag"] = 0,
				["tracer.chance"] = 1 }
		end },
	{ id = "ricochet", name = "Pinball", colour = Color3.fromRGB(110, 230, 200),
		text = "Rounds bounce off nearly anything, six times over.",
		edits = function()
			return { ["ricochet.chance"] = 1, ["ricochet.maxAngle"] = 85, ["ricochet.bounces"] = 6,
				["ricochet.damage"] = 0.9, ["ricochet.spread"] = 6 }
		end },
	{ id = "bottomless", name = "Bottomless Mag", colour = Color3.fromRGB(120, 170, 255),
		text = "The magazine never runs dry: no round spent, so no reload.",
		edits = function()
			return { bottomless = true }
		end },
	{ id = "speed", name = "Speed Demon", colour = Color3.fromRGB(90, 230, 140),
		text = "Run fast with it out, draw and reload in a blink.",
		edits = function(base)
			return { maxPlayerSpeed = 40, equipTime = 0.1,
				reloadTime = math.max(round(num(base("reloadTime"), 2.5) * 0.35, 0.05), 0.05) }
		end },
	{ id = "mule", name = "Kicks Like a Mule", colour = Color3.fromRGB(200, 140, 255),
		text = "Four times the recoil and a jolt on every first shot.",
		edits = function(base)
			return { ["recoil.scale"] = round(num(base("recoil.scale"), 1) * 4, 0.05),
				["recoil.firstShotKick"] = 8, ["recoil.jitterDegrees"] = 1.5 }
		end },
	{ id = "scope", name = "Scope It", colour = Color3.fromRGB(150, 160, 175),
		text = "A zoom on right mouse, and steady while in.",
		edits = function()
			return { ["scope.zoom"] = 25, ["scope.overlay"] = false, ["scope.spread"] = 0.2,
				["scope.sensitivity"] = 0.5 }
		end },
	{ id = "chaos", name = "Chaos", colour = Color3.fromRGB(255, 255, 255), roll = true,
		text = "Every number rolled at random. Press again to reroll.",
		edits = function(base, rng)
			local function scale(path, lo, hi, default, step)
				return round(num(base(path), default) * (lo + rng:NextNumber() * (hi - lo)), step or 0.0001)
			end
			local out = {
				damage = math.max(scale("damage", 0.4, 3, 25, 1), 1),
				fireRate = math.clamp(scale("fireRate", 0.4, 2.5, 600, 10), 30, 2400),
				magSize = math.max(scale("magSize", 0.5, 4, 30, 1), 1),
				reloadTime = math.max(scale("reloadTime", 0.2, 2, 2.5, 0.05), 0.05),
				["recoil.scale"] = scale("recoil.scale", 0, 3, 1, 0.05),
				["accuracy.base"] = scale("accuracy.base", 0, 4, 0.004, 0.0005),
				["bullet.speed"] = math.max(scale("bullet.speed", 0.15, 1.6, 2200, 10), 60),
				["bullet.drop"] = scale("bullet.drop", 0, 4, 1, 0.05),
				isAuto = rng:NextNumber() < 0.6,
				pellets = rng:NextNumber() < 0.3 and rng:NextInteger(3, 12) or 1,
			}
			return out
		end },
}

WeaponTuning.MOD_BY_ID = {}
for _, mod in ipairs(WeaponTuning.MODS) do WeaponTuning.MOD_BY_ID[mod.id] = mod end

-- A mod by id or by name ("rocket", "Rocket Launcher", "rocket launcher").
function WeaponTuning.FindMod(name)
	if type(name) ~= "string" then return nil end
	local lower = string.lower(name)
	if WeaponTuning.MOD_BY_ID[lower] then return WeaponTuning.MOD_BY_ID[lower] end
	for _, mod in ipairs(WeaponTuning.MODS) do
		if string.lower(mod.name) == lower then return mod end
	end
	for _, mod in ipairs(WeaponTuning.MODS) do
		if string.find(string.lower(mod.name), lower, 1, true) then return mod end
	end
	return nil
end

--=====================================================================
-- READ
--=====================================================================

function WeaponTuning.Get(class, path)
	local stats = WeaponRegistry.Stats(class)
	if not stats then return nil end
	local holder, key = resolve(stats, path)
	if not holder then return nil end
	return holder[key]
end

-- Every editable path on a weapon, sorted, two levels of nesting deep: that
-- covers accuracy.*, projectile.explode.*, without walking into the recoil
-- pattern's array or the asset tables (animations, sounds), which belong in
-- Dev Tools rather than behind a text box.
local SKIP = { viewmodelAnims = true, puppetAnims = true, sounds = true, animations = true,
	server = true, client = true, pattern = true }

function WeaponTuning.Fields(class)
	local stats = WeaponRegistry.Stats(class)
	if not stats then return {} end

	local out = {}
	local function walk(tbl, prefix, depth)
		for key, value in pairs(tbl) do
			if type(key) == "string" and not SKIP[key] then
				local path = prefix and (prefix .. "." .. key) or key
				if isEditable(value) then
					table.insert(out, path)
				elseif type(value) == "table" and depth < 2 then
					walk(value, path, depth + 1)
				end
			end
		end
	end
	walk(stats, nil, 0)

	table.sort(out)
	return out
end

function WeaponTuning.IsChanged(class, path)
	return originals[class] ~= nil and originals[class][path] ~= nil
end

function WeaponTuning.Original(class, path)
	local byClass = originals[class]
	return byClass and byClass[path] or nil
end

-- Every changed path of a weapon, sorted.
function WeaponTuning.ChangedPaths(class)
	local canonical = WeaponRegistry.Class(class) or class
	local out = {}
	for path in pairs(originals[canonical] or {}) do table.insert(out, path) end
	table.sort(out)
	return out
end

-- What the weapon shipped with at a path: its original when changed, else
-- what it has now. nil when it never had one.
function WeaponTuning.Base(class, path)
	local canonical = WeaponRegistry.Class(class) or class
	local original = originals[canonical] and originals[canonical][path]
	if original == NONE then return nil end
	if original ~= nil then return original end
	return WeaponTuning.Get(canonical, path)
end

--=====================================================================
-- WRITE
--=====================================================================

-- Returns ok, applied | reason. The value is coerced to the type the field
-- already has, so a text box can hand this a string and get a number.
--
-- `create`: a field the weapon does not have may be ADDED -- when it is in
-- SCHEMA (its type is the schema's), or always when true is given (what the
-- server has already agreed to, arriving on a client). Its original is then
-- NONE.
function WeaponTuning.Set(class, path, value, create)
	local canonical, stats = WeaponRegistry.Resolve(class)
	if not stats then return false, ("no weapon named '%s'"):format(tostring(class)) end

	local schema = WeaponTuning.SCHEMA_BY_PATH[path]
	local mayCreate = create == true or (create ~= false and schema ~= nil)

	-- Found first WITHOUT making anything: nothing is added to the weapon
	-- until the value has been checked, or a refused value could leave an
	-- empty projectile table behind (and every shot a projectile).
	local holder, key = resolve(stats, path)
	local current = holder and holder[key]
	local adding = current == nil and mayCreate
	if not holder and not adding then
		return false, ("no field '%s' on %s"):format(tostring(path), canonical)
	end
	if adding and not holder and create ~= true and schema and schema.parentOnly then
		return false, ("%s has no %s table to add '%s' to"):format(canonical, path:match("^[^%.]+"), path)
	end
	if not adding and not isEditable(current) then
		return false, ("'%s' is a %s -- only numbers, booleans and strings are editable")
			:format(tostring(path), typeof(current))
	end

	-- Coerce to the field's OWN type. A weapon whose damage became the string
	-- "36" would pass every arithmetic in Lua and then fail somewhere far away.
	-- A field being added takes its schema's type, or the value's own.
	local wanted
	if adding then
		local kind = schema and schema.kind
		wanted = (kind == "bool" and "boolean") or ((kind == "choice" or kind == "text") and "string")
			or (kind == "number" and "number") or typeof(value)
	else
		wanted = typeof(current)
	end
	if type(value) == "string" then
		if wanted == "number" then
			local n = tonumber(value)
			if not n then return false, ("'%s' wants a number"):format(path) end
			value = n
		elseif wanted == "boolean" then
			local lower = string.lower(value)
			if lower == "true" or lower == "1" then value = true
			elseif lower == "false" or lower == "0" then value = false
			else return false, ("'%s' wants true or false"):format(path) end
		end
	end
	if typeof(value) ~= wanted or not isEditable(value) then
		return false, ("'%s' wants a %s, got %s"):format(path, wanted, typeof(value))
	end
	if type(value) == "number" and value ~= value then
		return false, ("'%s' wants a number"):format(path)
	end

	if schema and type(value) == "number" then
		if schema.whole then value = math.floor(value + 0.5) end
		if schema.floor ~= nil then value = math.max(value, schema.floor) end
		if schema.ceil ~= nil then value = math.min(value, schema.ceil) end
	end
	if schema and schema.kind == "choice" and type(value) == "string" then
		local ok = false
		for _, option in ipairs(schema.options) do if option == value then ok = true end end
		if not ok then return false, ("'%s' wants one of: %s"):format(path, table.concat(schema.options, ", ")) end
	end

	if adding and not holder then
		holder, key = resolve(stats, path, canonical)
		if not holder then return false, ("no field '%s' on %s"):format(tostring(path), canonical) end
	end

	-- Remembered on the FIRST change only, so repeated edits still know what
	-- the module actually shipped with.
	local byClass = originals[canonical]
	if not byClass then
		byClass = {}
		originals[canonical] = byClass
	end
	if byClass[path] == nil then
		if current == nil then byClass[path] = NONE else byClass[path] = current end
	end

	holder[key] = value
	return true, value
end

-- Tables made to hold added fields, put back as they were once nothing under
-- them is changed any more: the deepest first.
local function unmake(canonical, stats)
	local byClass = made[canonical]
	if not byClass then return end
	local changed = originals[canonical] or {}
	local paths = {}
	for tablePath in pairs(byClass) do table.insert(paths, tablePath) end
	table.sort(paths, function(a, b) return #a > #b end)
	for _, tablePath in ipairs(paths) do
		local prefix = tablePath .. "."
		local busy = false
		for path in pairs(changed) do
			if path:sub(1, #prefix) == prefix then busy = true break end
		end
		if not busy then
			local holder, key = resolve(stats, tablePath)
			if holder then
				local before = byClass[tablePath]
				if before == NONE then holder[key] = nil else holder[key] = before end
			end
			byClass[tablePath] = nil
		end
	end
	if next(byClass) == nil then made[canonical] = nil end
end

-- Returns ok, restored | reason.
function WeaponTuning.Reset(class, path)
	local canonical, stats = WeaponRegistry.Resolve(class)
	if not stats then return false, "no such weapon" end

	local byClass = originals[canonical]
	local original = byClass and byClass[path]
	if original == nil then return false, ("'%s' was never changed"):format(tostring(path)) end

	local holder, key = resolve(stats, path)
	if not holder then
		byClass[path] = nil
		if next(byClass) == nil then originals[canonical] = nil end
		unmake(canonical, stats)
		return false, "field is gone"
	end

	if original == NONE then holder[key] = nil else holder[key] = original end
	byClass[path] = nil
	if next(byClass) == nil then originals[canonical] = nil end
	unmake(canonical, stats)

	return true, original
end

function WeaponTuning.ResetAll(class)
	local canonical = WeaponRegistry.Class(class)
	local byClass = canonical and originals[canonical]
	if not byClass then return 0 end

	local n = 0
	-- Snapshotted: Reset deletes from the table being walked.
	local paths = {}
	for path in pairs(byClass) do table.insert(paths, path) end
	for _, path in ipairs(paths) do
		if (WeaponTuning.Reset(canonical, path)) then n += 1 end
	end
	return n
end

--=====================================================================
-- EXPORT
--=====================================================================

-- The changed fields as Lua, ready to paste back into the weapon module. This
-- is what makes the editor more than a toy: nothing here persists, so the
-- session's work has to leave as source.
local function literal(value)
	if type(value) == "string" then return ('%q'):format(value) end
	return tostring(value)
end

function WeaponTuning.Export(class)
	local canonical = WeaponRegistry.Class(class)
	local byClass = canonical and originals[canonical]
	if not byClass then return nil end

	local paths = {}
	for path in pairs(byClass) do table.insert(paths, path) end
	if #paths == 0 then return nil end
	table.sort(paths)

	local lines = { ("-- %s"):format(canonical) }
	for _, path in ipairs(paths) do
		local was = byClass[path]
		table.insert(lines, ("%s = %s,   -- %s")
			:format(path, literal(WeaponTuning.Get(canonical, path)),
				was == NONE and "added" or ("was " .. literal(was))))
	end
	return table.concat(lines, "\n")
end

function WeaponTuning.ChangedClasses()
	local out = {}
	for class in pairs(originals) do table.insert(out, class) end
	table.sort(out)
	return out
end

--=====================================================================
-- MODS ON A WEAPON
--=====================================================================

-- Whether a path can be set on this weapon: a parentOnly field needs its
-- table (a knife has no accuracy to make perfect).
function WeaponTuning.CanSet(class, path)
	local schema = WeaponTuning.SCHEMA_BY_PATH[path]
	if not (schema and schema.parentOnly) then return true end
	local stats = WeaponRegistry.Stats(class)
	local holder = stats and resolve(stats, path)
	return holder ~= nil
end

-- A mod's edits for this weapon, leaving out what cannot apply to it. `rng`
-- only for a roll.
function WeaponTuning.ModEdits(class, mod, rng)
	local canonical = WeaponRegistry.Class(class) or class
	local function base(path) return WeaponTuning.Base(canonical, path) end
	local ok, edits = pcall(mod.edits, base, rng or Random.new())
	if not ok or type(edits) ~= "table" then return {} end
	local out = {}
	for path, value in pairs(edits) do
		if WeaponTuning.CanSet(canonical, path) then out[path] = value end
	end
	return out
end

-- Whether the weapon has every one of a mod's values right now.
function WeaponTuning.ModOn(class, mod)
	if mod.roll then return false end
	local edits = WeaponTuning.ModEdits(class, mod)
	local any = false
	for path, value in pairs(edits) do
		any = true
		local now = WeaponTuning.Get(class, path)
		if type(value) == "number" and type(now) == "number" then
			if math.abs(now - value) > 1e-6 then return false end
		elseif now ~= value then
			return false
		end
	end
	return any
end

--=====================================================================
-- THE NUMBERS THE LAB SHOWS
--=====================================================================
-- Rough on purpose: body shots on a bare 100 HP target, no falloff, no
-- headshots. Good for "is this twice as deadly as it was", not for a wiki.
local BLAST_DAMAGE = { small = 55, medium = 98, large = 160 }

function WeaponTuning.Stats(class)
	local s = WeaponRegistry.Stats(class)
	if not s then return nil end
	local pellets = math.max(math.floor(num(s.pellets, 1)), 1)
	local rate = math.max(num(s.fireRate, 600), 1)
	local proj = type(s.projectile) == "table" and s.projectile or nil
	local boom = proj and proj.explode
	local blast = 0
	if boom == true then
		blast = 98
	elseif type(boom) == "table" then
		blast = num(boom.damage, BLAST_DAMAGE[boom.grade] or 98)
	end
	local perShot = num(s.damage, 0) * pellets + blast
	local shots = perShot > 0 and math.ceil(100 / perShot) or nil
	local mag = math.max(math.floor(num(s.magSize, 0)), 0)

	local kind, speed
	if proj then
		kind = boom and "Explosive" or "Projectile"
		speed = num(proj.speed, 120)
	elseif s.ballistic == false or num(s.range, 500) < 20 or s.slot == "melee" then
		kind = "Hitscan"
	else
		kind = "Bullet"
		speed = type(s.bullet) == "table" and num(s.bullet.speed, nil) or nil
	end

	return {
		perShot = perShot,
		blast = blast,
		dps = perShot * rate / 60,
		shotsToKill = shots,
		timeToKill = shots and (shots - 1) * 60 / rate or nil,
		mag = mag,
		dumpTime = mag * 60 / rate,
		rate = rate,
		kind = kind,
		speed = speed,
		pellets = pellets,
	}
end

return WeaponTuning
