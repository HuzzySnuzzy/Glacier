-- ModuleScript: ReplicatedStorage/GlacierModules/WeaponFX
-- THE WEAPON EFFECTS' PICTURES: how each one is laid out, what stands in for
-- it until it is uploaded, and how a gun flashes. Player/MuzzleFlash,
-- Player/ImpactFX, Player/Projectiles and Player/Explosions draw with it;
-- the ids are in WeaponFXImages.
--
-- A FLIPBOOK is one picture of many: `grid` of them across and down.
--   play = "once"   run through, first to last, over the particle's life
--   play = "one"    each particle is one of them, picked at random, and still
--   play = "loop"   round and round from a random one, `rate` a second
--
-- Read by Dev Tools and by tools/test_weaponfx.lua too, so nothing here
-- needs the game running until it is used.

local WeaponFX = {}

local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local FIRE  = "rbxasset://textures/particles/fire_main.dds"

-- `stock`: the picture that stands in while the id is 0 (none: the effect
-- that uses it is left out, or keeps what it had).
WeaponFX.SHEETS = {
	flash      = { grid = 2, play = "one", stock = FIRE },
	jet        = { grid = 2, play = "one", stock = FIRE },
	puff       = { grid = 4, play = "once", stock = SMOKE },
	haze       = { grid = 2, play = "one", stock = SMOKE },
	burst      = { grid = 4, play = "once", stock = SMOKE },
	blood      = { grid = 4, play = "once", stock = SMOKE },
	splash     = { grid = 4, play = "once", stock = SMOKE },
	arcs       = { grid = 4, play = "loop", rate = 24, stock = SPARK },
	ring       = { stock = "rbxassetid://85573293792740" },   -- FlareImages.ring: a thinner one
	spark      = { stock = SPARK },
	chip       = { stock = SPARK },
	splinter   = { stock = SPARK },
	shard      = { stock = SPARK },
	leaf       = { stock = SPARK },
	hole_stone = {},
	hole_metal = {},
	hole_wood  = {},
	hole_glass = {},
}

-- HOW EACH KIND OF GUN FLASHES, over the weapon's own muzzleFlash settings:
--   size     times the flash
--   jet      studs of flame straight out of the barrel (0: none)
--   side     studs of flame out of both sides of it: a muzzle brake (0: none)
--   sparks   thrown forward each shot (a fraction: now and then)
--   gas      puffs of smoke each shot: few for what fires fast, or you could
--            not see past your own barrel
--   thick    how solid that smoke is, 0..1
--   dust     how much its blast raises off the ground round whoever fired it
--            (Player/MuzzleDust; 1: a sniper rifle)
WeaponFX.STYLES = {
	pistol  = { size = 0.80, jet = 0.7, side = 0,   sparks = 1.5, gas = 0.8, thick = 0.16, dust = 0 },
	smg     = { size = 0.85, jet = 0.8, side = 0,   sparks = 1.5, gas = 0.4, thick = 0.13, dust = 0 },
	rifle   = { size = 1.00, jet = 1.1, side = 0.8, sparks = 2.5, gas = 0.45, thick = 0.15, dust = 0.22 },
	lmg     = { size = 1.15, jet = 1.3, side = 0.9, sparks = 3,   gas = 0.45, thick = 0.15, dust = 0.4 },
	shotgun = { size = 1.35, jet = 1.5, side = 0,   sparks = 12,  gas = 3, thick = 0.42, dust = 0.65 },
	sniper  = { size = 1.40, jet = 1.6, side = 1.8, sparks = 6,   gas = 3, thick = 0.40, dust = 1 },
	heavy   = { size = 1.30, jet = 1.4, side = 0,   sparks = 9,   gas = 4, thick = 0.55, dust = 0.9 },   -- a hand cannon, black powder
	energy  = { size = 1.20, jet = 1.6, side = 0,   sparks = 5,   gas = 1, thick = 0.20, dust = 1.2, arcs = true },   -- a charge gun
}

local CLASS = { pistol = "pistol", smg = "smg", ar = "rifle", lmg = "lmg", shotgun = "shotgun", sniper = "sniper" }

-- Which of STYLES a weapon is: its muzzleFlash.style, else by what it is.
function WeaponFX.StyleOf(stats)
	if type(stats) ~= "table" then return "rifle" end
	local mf = type(stats.muzzleFlash) == "table" and stats.muzzleFlash or {}
	if type(mf.style) == "string" and WeaponFX.STYLES[string.lower(mf.style)] then return string.lower(mf.style) end
	if stats.fireMode == "charge" then return "energy" end
	if (tonumber(stats.pellets) or 1) > 1 then return "shotgun" end
	local class = type(stats.ammoType) == "string" and CLASS[string.lower(stats.ammoType)] or nil
	if not class and type(stats.limbClass) == "string" then class = CLASS[string.lower(stats.limbClass)] end
	local hits = tonumber(stats.damage) or 0
	if class == "pistol" and hits >= 70 then return "heavy" end
	if class then return class end
	-- No class named: by its punch.
	if hits >= 80 then return "sniper" end
	if tonumber(stats.magSize) and stats.magSize >= 60 and stats.magSize < math.huge then return "lmg" end
	return "rifle"
end

-- HOW MUCH DUST its blast raises: its style's, times its muzzleFlash.dust
-- (false: none). A rifle with a big round (50 or more a hit) raises more than
-- the rest. One that throws or launches raises none here: `launcher` is what
-- a rocket's launch raises instead.
WeaponFX.BIG_ROUND = 50
function WeaponFX.DustOf(stats, launcher)
	if type(stats) ~= "table" or stats.muzzleFlash == false then return 0 end
	local mf = type(stats.muzzleFlash) == "table" and stats.muzzleFlash or {}
	if mf.dust == false then return 0 end
	local much = tonumber(launcher)
	if not much then
		if type(stats.projectile) == "table" then return 0 end
		local name = WeaponFX.StyleOf(stats)
		much = WeaponFX.STYLES[name].dust or 0
		if name == "rifle" and (tonumber(stats.damage) or 0) >= WeaponFX.BIG_ROUND then much = 0.6 end
	end
	-- (A pistol asked for some gets some.)
	if much == 0 and tonumber(mf.dust) then much = 0.2 end
	return math.min(much * math.max(tonumber(mf.dust) or 1, 0), 3)
end

-- A weapon's effects colour (`fxColor`, plain numbers: an upgraded gun's, a
-- camo's), 0..255 each; nil when it has none.
function WeaponFX.Tint(stats)
	local c = type(stats) == "table" and stats.fxColor or nil
	if type(c) == "table" and tonumber(c[1]) then
		return tonumber(c[1]), tonumber(c[2]) or 0, tonumber(c[3]) or 0
	end
	return nil
end

--=====================================================================
-- THE PICTURES
--=====================================================================

local images = nil

-- The ids to use (Dev Tools gives it a fresh copy); left alone, WeaponFXImages'.
function WeaponFX.Use(list)
	images = type(list) == "table" and list or {}
end

local function idOf(name)
	if images == nil then
		images = {}
		local folder = script and script.Parent
		local module = folder and folder:FindFirstChild("WeaponFXImages")
		if module then
			local ok, list = pcall(require, module)
			if ok and type(list) == "table" then images = list end
		end
	end
	local v = images[name]
	if type(v) == "number" and v > 0 then return "rbxassetid://" .. string.format("%.0f", v) end
	if type(v) == "string" then
		if v:match("^%d+$") then return tonumber(v) > 0 and "rbxassetid://" .. v or nil end
		if v ~= "" then return v end
	end
	return nil
end

-- Its own picture, or nil when it has not been uploaded.
function WeaponFX.Painted(name)
	return WeaponFX.SHEETS[name] ~= nil and idOf(name) or nil
end

-- The picture to draw it with, whichever there is; and whether it is its own.
function WeaponFX.Image(name)
	local sheet = WeaponFX.SHEETS[name]
	if not sheet then return nil, false end
	local own = idOf(name)
	return own or sheet.stock, own ~= nil
end

-- Every one that is uploaded, for loading before the first shot.
function WeaponFX.All()
	local out = {}
	for name in pairs(WeaponFX.SHEETS) do
		local own = idOf(name)
		if own then table.insert(out, own) end
	end
	return out
end

-- A streak (a spark, a tongue of flame) laid along the way it flies. The
-- pictures are drawn upright, and Roblox lays a picture's WIDTH along the
-- flight (VelocityParallel): so it is turned a quarter.
function WeaponFX.AlongFlight(emitter)
	emitter.Orientation = Enum.ParticleOrientation.VelocityParallel
	emitter.Rotation = NumberRange.new(90)
	emitter.RotSpeed = NumberRange.new(0)
end

-- A ParticleEmitter given one of them: the picture, and how it is played.
-- Returns whether it is its own (a stand-in is a single picture).
function WeaponFX.Dress(emitter, name)
	local sheet = WeaponFX.SHEETS[name]
	local image, own = WeaponFX.Image(name)
	if not image then return false end
	emitter.Texture = image
	if not (own and sheet.grid) then
		emitter.FlipbookLayout = Enum.ParticleFlipbookLayout.None
		return own
	end
	emitter.FlipbookLayout = sheet.grid == 2 and Enum.ParticleFlipbookLayout.Grid2x2
		or sheet.grid == 8 and Enum.ParticleFlipbookLayout.Grid8x8 or Enum.ParticleFlipbookLayout.Grid4x4
	if sheet.play == "once" then
		emitter.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		emitter.FlipbookStartRandom = false
		-- Sixteen pictures over a second or two: each run into the next.
		pcall(function() emitter.FlipbookBlendFrames = true end)
	else
		emitter.FlipbookMode = Enum.ParticleFlipbookMode.Loop
		emitter.FlipbookStartRandom = true
		emitter.FlipbookFramerate = NumberRange.new(sheet.play == "loop" and (sheet.rate or 24) or 0)
	end
	return true
end

return WeaponFX
