-- ModuleScript: ReplicatedStorage/GlacierModules/ImpactEffects
-- WHAT A SHOT THROWS UP WHERE IT LANDS, surface by surface (Player/ImpactFX
-- draws it). Data only: change a texture, a colour or a count here and every
-- gun's impacts on that surface change with it.
--
-- TEXTURES. Each emitter names a `sheet`: one of the game's own pictures
-- (WeaponFX.SHEETS), many of them flipbooks. Until that one is uploaded
-- (WeaponFXImages) its `texture` stands in: Roblox's built-in smoke and
-- sparks. For a picture of your own, put its `rbxassetid://<id>` (or a plain
-- number) in `texture` and take the `sheet` and `painted` lines out.
--
-- Each surface is
--   hole = "rbxassetid://..."   its bullet hole's decal (left out: its
--                               `holeSheet`, else cl_bulletHoleTexture);
--                               false: no hole (water)
--   holeSheet = "hole_stone"    the painted one (WeaponFX.SHEETS), drawn
--   holeScale = 2               this many times the hole's width: there is a
--                               crater, or cracks, round the hole in it
--   upright = true              not turned at random (wood's grain)
--   size = 0.25                 that hole's width, studs
--   broken = "stone"            what shows where it broke (HOLES): with it the
--                               hole takes the colour of the part it is in
--   emit = { ... }              its particle emitters, each thrown once per
--                               impact:
--
--   texture   the image (TEX.* or an id)
--   color     a Color3, or { from, to } over its life
--   count     how many, at cl_impactParticles 8 (scaled by it: 16 is twice)
--   life      { min, max } seconds
--   speed     { min, max } studs/s, out of the surface
--   spread    degrees off straight out (0..180)
--   size      { start, finish } studs
--   fade      { start, finish } transparency
--   fall      studs/s^2 pulled down (negative floats up)
--   drag      slowing, per second
--   glow      0..1 light emission (sparks, glints)
--   streak    true: drawn along its flight, stretched (sparks, splinters)
--   spin      { min, max } degrees/s
--   flat      true: lying on the surface (a ring, a hot spot)
--   upright   true: the right way up, turning to face you (a splash)
--   lift      studs nearer you it is drawn, over what it lies on
--   sheet     the painted picture it uses once it is uploaded
--   painted   { ... } any of these fields again, as they are with that one
--   extra     true: only with "Extra weapon effects" on (cl_weaponfx), and
--             only near you
--
-- MATERIALS says which surface each Enum.Material is; one not listed is
-- `default`. A body (a player's, an NPC's, a ragdoll's) is `flesh`.

local ImpactEffects = {}

local TEX = {
	dust   = "rbxasset://textures/particles/smoke_main.dds",
	spark  = "rbxasset://textures/particles/sparkles_main.dds",
	flash  = "rbxasset://textures/particles/fire_main.dds",
	chip   = "rbxasset://textures/particles/sparkles_main.dds",
	splint = "rbxasset://textures/particles/sparkles_main.dds",
	shard  = "rbxasset://textures/particles/sparkles_main.dds",
	clump  = "rbxasset://textures/particles/smoke_main.dds",
	leaf   = "rbxasset://textures/particles/sparkles_main.dds",
	spray  = "rbxasset://textures/particles/smoke_main.dds",
	drop   = "rbxasset://textures/particles/sparkles_main.dds",
	lint   = "rbxasset://textures/particles/smoke_main.dds",
	blood  = "rbxasset://textures/particles/smoke_main.dds",
}
ImpactEffects.TEX = TEX

local rgb = Color3.fromRGB

-- A grey-brown dust puff, for the surfaces that are mostly dust.
-- Painted, it is one kick of dust, billowing out as it goes.
local function dust(color, count, big)
	big = big or 1
	return { texture = TEX.dust, color = color, count = count or 3, life = { 0.6, 1.2 }, speed = { 2, 5 },
		spread = 30, size = { 0.3 * big, 1.4 * big }, fade = { 0.7, 1 }, drag = 3, fall = 1, spin = { -40, 40 },
		sheet = "burst", painted = { count = 1, life = { 0.5, 0.8 }, speed = { 1, 2.5 }, spread = 20,
			size = { 1.5 * big, 2.1 * big }, fade = { 0.55, 0.85 }, spin = { -15, 15 } } }
end

-- The haze it leaves, hanging where the round went in.
local function haze(color, big)
	big = big or 1
	return { texture = TEX.dust, color = color, count = 1, life = { 1.2, 2 }, speed = { 0.8, 2 }, spread = 25,
		size = { 0.5 * big, 1.8 * big }, fade = { 0.87, 1 }, drag = 2, fall = -0.6, spin = { -20, 20 }, extra = true,
		sheet = "puff", painted = { size = { 1.1 * big, 2.4 * big }, fade = { 0.82, 0.96 } } }
end

-- Bits of the surface itself: `sheet` what they are.
local function bits(sheet, texture, color, count, size, fall)
	return { texture = texture, color = color, count = count, life = { 0.4, 0.8 }, speed = { 9, 17 }, spread = 45,
		size = { size, size * 0.7 }, fade = { 0, 0.3 }, fall = fall or 55, spin = { -300, 300 },
		sheet = sheet, painted = { size = { size * 1.15, size }, fade = { 0, 0.05 }, spin = { -720, 720 } } }
end

local GLOW = "rbxassetid://123412038886388"   -- FlareImages.glow: a soft round one

-- Where the round went in, left red hot for a moment.
local function hot(size, count)
	return { texture = GLOW, color = { rgb(255, 190, 100), rgb(255, 45, 8) }, count = count or 1, life = { 0.6, 1.1 },
		speed = { 0.02, 0.02 }, spread = 0, size = { size, size * 0.55 }, fade = { 0.05, 1 }, glow = 1, flat = true,
		lift = 0.06, extra = true }
end

ImpactEffects.Surfaces = {
	default = {
		holeSheet = "hole_stone", holeScale = 2.0,
		emit = {
			dust(rgb(175, 170, 160), 3),
			{ texture = TEX.chip, color = rgb(120, 116, 110), count = 4, life = { 0.3, 0.7 }, speed = { 8, 15 },
				spread = 40, size = { 0.12, 0.08 }, fade = { 0, 0.3 }, fall = 50,
				sheet = "chip", painted = { fade = { 0, 0.05 }, spin = { -720, 720 } } },
		},
	},
	concrete = {
		holeSheet = "hole_stone", holeScale = 2.4,
		emit = {
			dust(rgb(178, 172, 162), 4),
			bits("chip", TEX.chip, rgb(118, 114, 108), 7, 0.13),
			haze(rgb(186, 181, 172)),
			-- Now and then it strikes a spark.
			{ texture = TEX.spark, color = { rgb(255, 225, 160), rgb(255, 120, 40) }, count = 1.5, life = { 0.08, 0.2 },
				speed = { 14, 26 }, spread = 55, size = { 0.12, 0.02 }, fade = { 0, 0.3 }, fall = 60, glow = 1, streak = true,
				extra = true, sheet = "spark", painted = { size = { 0.55, 0.12 } } },
		},
	},
	metal = {
		holeSheet = "hole_metal", holeScale = 1.8, broken = "metal",
		emit = {
			{ texture = TEX.spark, color = { rgb(255, 235, 170), rgb(255, 120, 40) }, count = 10, life = { 0.12, 0.35 },
				speed = { 16, 32 }, spread = 60, size = { 0.18, 0.02 }, fade = { 0, 0.2 }, fall = 70, glow = 1, streak = true,
				sheet = "spark", painted = { count = 12, size = { 0.95, 0.15 }, life = { 0.12, 0.4 } } },
			{ texture = TEX.flash, color = rgb(255, 210, 140), count = 1, life = { 0.05, 0.07 }, speed = { 0, 0 },
				spread = 0, size = { 0.7, 0.2 }, fade = { 0.1, 1 }, glow = 1, spin = { -200, 200 },
				sheet = "flash", painted = { size = { 1.0, 0.6 } } },
			dust(rgb(95, 95, 98), 2, 0.6),
			hot(0.32),
		},
	},
	wood = {
		holeSheet = "hole_wood", holeScale = 2.1, upright = true, broken = "wood",
		emit = {
			dust(rgb(150, 118, 82), 3),
			{ texture = TEX.splint, color = rgb(126, 92, 58), count = 7, life = { 0.4, 0.8 }, speed = { 8, 15 },
				spread = 45, size = { 0.16, 0.1 }, fade = { 0, 0.3 }, fall = 45, streak = true,
				sheet = "splinter", painted = { count = 8, size = { 0.34, 0.28 }, fade = { 0, 0.05 }, streak = false,
					spin = { -640, 640 } } },
			haze(rgb(168, 138, 102), 0.7),
		},
	},
	glass = {
		holeSheet = "hole_glass", holeScale = 3.6, broken = "glass",
		emit = {
			{ texture = TEX.shard, color = rgb(215, 232, 255), count = 12, life = { 0.5, 1 }, speed = { 6, 14 },
				spread = 55, size = { 0.14, 0.1 }, fade = { 0.1, 0.6 }, fall = 50, glow = 0.35, spin = { -400, 400 },
				sheet = "shard", painted = { count = 14, size = { 0.24, 0.18 }, fade = { 0, 0.25 }, spin = { -760, 760 } } },
			dust(rgb(225, 230, 235), 1, 0.6),
		},
	},
	dirt = {
		emit = {
			dust(rgb(128, 106, 80), 4, 1.3),
			{ texture = TEX.clump, color = rgb(92, 72, 52), count = 8, life = { 0.4, 0.8 }, speed = { 9, 17 },
				spread = 22, size = { 0.22, 0.14 }, fade = { 0, 0.4 }, fall = 50,
				sheet = "chip", painted = { count = 10, size = { 0.18, 0.13 }, fade = { 0, 0.05 }, spin = { -500, 500 } } },
			haze(rgb(140, 118, 92)),
		},
	},
	grass = {
		emit = {
			dust(rgb(120, 104, 78), 3, 1.2),
			{ texture = TEX.clump, color = rgb(88, 70, 50), count = 5, life = { 0.4, 0.8 }, speed = { 8, 15 },
				spread = 22, size = { 0.2, 0.14 }, fade = { 0, 0.4 }, fall = 50,
				sheet = "chip", painted = { size = { 0.16, 0.12 }, fade = { 0, 0.05 }, spin = { -500, 500 } } },
			{ texture = TEX.leaf, color = rgb(84, 128, 52), count = 6, life = { 0.6, 1.1 }, speed = { 5, 10 },
				spread = 40, size = { 0.16, 0.12 }, fade = { 0, 0.5 }, fall = 20, drag = 2, spin = { -300, 300 },
				sheet = "leaf", painted = { size = { 0.26, 0.22 }, fade = { 0, 0.1 }, life = { 0.8, 1.5 } } },
		},
	},
	sand = {
		emit = {
			dust(rgb(214, 194, 146), 5, 1.3),
			{ texture = TEX.clump, color = rgb(196, 174, 124), count = 10, life = { 0.4, 0.8 }, speed = { 8, 16 },
				spread = 25, size = { 0.12, 0.08 }, fade = { 0, 0.4 }, fall = 50,
				sheet = "chip", painted = { size = { 0.07, 0.05 }, count = 14, fade = { 0, 0.1 } } },
			haze(rgb(222, 204, 160), 1.1),
		},
	},
	snow = {
		emit = {
			dust(rgb(240, 245, 255), 6, 1.5),
			{ texture = TEX.clump, color = rgb(235, 242, 255), count = 6, life = { 0.5, 0.9 }, speed = { 6, 12 },
				spread = 30, size = { 0.2, 0.12 }, fade = { 0, 0.5 }, fall = 35 },
			haze(rgb(242, 247, 255), 1.1),
		},
	},
	ice = {
		holeSheet = "hole_glass", holeScale = 3, broken = "glass",
		emit = {
			{ texture = TEX.shard, color = rgb(200, 228, 255), count = 9, life = { 0.4, 0.8 }, speed = { 7, 14 },
				spread = 50, size = { 0.13, 0.09 }, fade = { 0.1, 0.6 }, fall = 50, glow = 0.3, spin = { -400, 400 },
				sheet = "shard", painted = { size = { 0.22, 0.16 }, fade = { 0, 0.25 }, spin = { -760, 760 } } },
			dust(rgb(230, 240, 255), 3),
		},
	},
	water = {
		hole = false,
		emit = {
			{ texture = TEX.spray, color = rgb(225, 238, 250), count = 8, life = { 0.4, 0.8 }, speed = { 10, 18 },
				spread = 15, size = { 0.25, 0.55 }, fade = { 0.2, 1 }, fall = 40,
				-- Painted, a crown and a spout: it does its own rising and falling.
				sheet = "splash", painted = { count = 1, life = { 0.65, 0.8 }, speed = { 0.02, 0.02 }, spread = 0,
					size = { 3.4, 3.4 }, fade = { 0, 0.2 }, fall = 0, upright = true } },
			{ texture = TEX.drop, color = rgb(210, 230, 250), count = 8, life = { 0.4, 0.8 }, speed = { 6, 12 },
				spread = 35, size = { 0.1, 0.06 }, fade = { 0.1, 0.5 }, fall = 50, glow = 0.2 },
			{ texture = "rbxassetid://85573293792740", color = rgb(235, 245, 255), count = 1, life = { 0.6, 0.9 },
				speed = { 0.02, 0.02 }, spread = 0, size = { 0.2, 2.8 }, fade = { 0.45, 1 }, flat = true, extra = true, sheet = "ring" },
		},
	},
	plastic = {
		emit = {
			dust(rgb(205, 205, 205), 2, 0.8),
			{ texture = TEX.chip, color = rgb(170, 170, 170), count = 5, life = { 0.3, 0.6 }, speed = { 7, 13 },
				spread = 40, size = { 0.1, 0.07 }, fade = { 0, 0.3 }, fall = 45, spin = { -300, 300 },
				sheet = "chip", painted = { fade = { 0, 0.05 }, spin = { -720, 720 } } },
		},
	},
	fabric = {
		emit = {
			{ texture = TEX.lint, color = rgb(205, 198, 186), count = 5, life = { 0.8, 1.6 }, speed = { 2, 5 },
				spread = 40, size = { 0.15, 0.4 }, fade = { 0.3, 1 }, fall = 2, drag = 4, spin = { -60, 60 },
				sheet = "puff", painted = { count = 3, size = { 0.35, 0.8 }, fade = { 0.25, 0.6 } } },
		},
	},
	flesh = {
		hole = false,
		emit = {
			{ texture = TEX.blood, color = rgb(118, 12, 12), count = 4, life = { 0.2, 0.45 }, speed = { 2, 6 },
				spread = 35, size = { 0.3, 1 }, fade = { 0.25, 1 }, drag = 4,
				sheet = "blood", painted = { color = rgb(178, 18, 18), count = 1.5, life = { 0.35, 0.55 }, speed = { 1, 3.5 },
					size = { 1.3, 2.2 }, fade = { 0, 0.25 } } },
			{ texture = TEX.drop, color = rgb(105, 6, 6), count = 6, life = { 0.3, 0.6 }, speed = { 5, 11 },
				spread = 40, size = { 0.1, 0.06 }, fade = { 0, 0.3 }, fall = 50 },
		},
	},
}

-- A HOLE'S COLOUR is the part's, and some of what is under its face: `under`
-- that colour, `share` how much of it shows, `ink` the colour its picture is
-- painted in already (taken back out). Bare metal shines through paint, wood
-- tears pale, stone breaks a little lighter than it has weathered.
ImpactEffects.HOLES = {
	stone = { under = rgb(196, 192, 184), share = 0.27, ink = rgb(255, 247, 235) },
	metal = { under = rgb(214, 218, 226), share = 0.45 },
	wood  = { under = rgb(214, 172, 120), share = 0.50, ink = rgb(255, 204, 143) },
	glass = { under = rgb(255, 255, 255), share = 0.75 },
}

-- The colour to draw a hole in (its Decal's Color3) where the part is
-- `colour`; nil for a surface whose hole keeps its own.
function ImpactEffects.HoleColour(def, colour)
	local kind = type(def) == "table" and ImpactEffects.HOLES[def.broken or "stone"]
	if not kind or typeof(colour) ~= "Color3" then return nil end
	local c, ink = colour:Lerp(kind.under, kind.share), kind.ink
	if not ink then return c end
	return Color3.new(math.min(c.R / ink.R, 1), math.min(c.G / ink.G, 1), math.min(c.B / ink.B, 1))
end

-- THROWN BY THINGS OTHER THAN A SURFACE (ImpactFX.Throw), each a list of
-- emitters as above. Those marked `tint` are drawn in the colour they are
-- thrown with.
ImpactEffects.Sets = {
	-- An upgraded or a charge gun's round landing, in its colour.
	energy = {
		{ texture = TEX.spark, count = 0, sheet = "arcs", tint = true, life = { 0.14, 0.26 }, speed = { 0.02, 0.02 }, spread = 0,
			size = { 0.9, 1.5 }, fade = { 0, 0.6 }, glow = 1, lift = 0.3, painted = { count = 1.5 } },
		{ texture = "rbxassetid://85573293792740", sheet = "ring", tint = true, count = 1, life = { 0.22, 0.3 },
			speed = { 0.02, 0.02 }, spread = 0, size = { 0.15, 1.7 }, fade = { 0.1, 1 }, glow = 1, flat = true, lift = 0.1 },
		{ texture = TEX.spark, sheet = "spark", tint = true, count = 5, life = { 0.15, 0.4 }, speed = { 10, 22 }, spread = 60,
			size = { 0.16, 0.02 }, fade = { 0, 0.3 }, fall = 30, glow = 1, streak = true, painted = { size = { 0.8, 0.12 } } },
		{ texture = GLOW, tint = true, count = 1, life = { 0.35, 0.6 }, speed = { 0.02, 0.02 }, spread = 0,
			size = { 0.9, 0.4 }, fade = { 0.25, 1 }, glow = 1, flat = true, lift = 0.06 },
	},
	-- The breath of smoke out of a gun as it throws its case.
	eject = {
		{ texture = TEX.dust, sheet = "puff", color = rgb(190, 190, 190), count = 1, life = { 0.3, 0.55 }, speed = { 1.5, 3.5 },
			spread = 18, size = { 0.08, 0.35 }, fade = { 0.8, 1 }, drag = 5, fall = -1.5, spin = { -40, 40 },
			painted = { size = { 0.22, 0.5 }, fade = { 0.72, 0.9 } } },
	},
	-- Out of the back of a rocket launcher.
	backblast = {
		{ texture = TEX.flash, sheet = "flash", color = { rgb(255, 225, 160), rgb(255, 120, 40) }, count = 2, life = { 0.07, 0.12 },
			speed = { 6, 12 }, spread = 8, size = { 1.6, 2.6 }, fade = { 0, 0.8 }, glow = 1, painted = { size = { 2.4, 3.4 } } },
		{ texture = TEX.dust, sheet = "puff", color = rgb(200, 196, 190), count = 10, life = { 0.9, 1.9 }, speed = { 8, 34 },
			spread = 17, size = { 0.8, 4 }, fade = { 0.4, 1 }, drag = 4, fall = -1, spin = { -40, 40 },
			painted = { size = { 1.6, 5 }, fade = { 0.25, 0.7 } } },
		{ texture = TEX.spark, sheet = "spark", color = { rgb(255, 220, 150), rgb(255, 110, 30) }, count = 14, life = { 0.2, 0.55 },
			speed = { 25, 55 }, spread = 16, size = { 0.2, 0.03 }, fade = { 0, 0.3 }, fall = 40, drag = 2, glow = 1, streak = true,
			painted = { size = { 1.1, 0.2 } } },
	},
}

-- WHAT A BIG GUN'S BLAST RAISES off each surface round whoever fired it
-- (Player/MuzzleDust): its colour, how `much` (1: dry earth) and the colour of
-- the `grit` that jumps with it (left out: the same). `wet`: a spray, which
-- falls back, not a haze. "wet" is any of them out in the rain.
ImpactEffects.Dust = {
	default  = { color = rgb(172, 166, 156), much = 0.7, grit = rgb(120, 116, 110) },
	concrete = { color = rgb(184, 179, 170), much = 0.75, grit = rgb(118, 114, 108) },
	dirt     = { color = rgb(152, 130, 102), much = 1.1, grit = rgb(92, 72, 52) },
	grass    = { color = rgb(144, 130, 100), much = 0.7, grit = rgb(98, 106, 60) },
	sand     = { color = rgb(218, 200, 156), much = 1.4, grit = rgb(196, 174, 124) },
	snow     = { color = rgb(240, 245, 255), much = 1.3 },
	ice      = { color = rgb(226, 238, 252), much = 0.35 },
	wood     = { color = rgb(172, 148, 116), much = 0.5, grit = rgb(126, 92, 58) },
	metal    = { color = rgb(150, 148, 146), much = 0.35 },
	plastic  = { color = rgb(196, 194, 190), much = 0.3 },
	fabric   = { color = rgb(200, 193, 181), much = 0.35 },
	glass    = { color = rgb(222, 228, 234), much = 0.15 },
	water    = { color = rgb(214, 228, 238), much = 1.0, wet = true },
	wet      = { color = rgb(196, 206, 214), much = 0.8, wet = true },
}

-- Enum.Material name -> surface. Names Roblox does not have are skipped.
ImpactEffects.MATERIALS = {
	Concrete = "concrete", Brick = "concrete", Cobblestone = "concrete", Pavement = "concrete",
	Asphalt = "concrete", Slate = "concrete", Granite = "concrete", Marble = "concrete",
	Limestone = "concrete", Sandstone = "concrete", Basalt = "concrete", Rock = "concrete",
	Pebble = "concrete", CrackedLava = "concrete", Plaster = "concrete", CeramicTiles = "concrete",
	ClayRoofTiles = "concrete", RoofShingles = "concrete",
	Metal = "metal", DiamondPlate = "metal", CorrodedMetal = "metal", Foil = "metal",
	Wood = "wood", WoodPlanks = "wood", Cardboard = "wood",
	Glass = "glass",
	Ground = "dirt", Mud = "dirt",
	Grass = "grass", LeafyGrass = "grass",
	Sand = "sand", Salt = "sand",
	Snow = "snow",
	Ice = "ice", Glacier = "ice",
	Water = "water",
	Plastic = "plastic", SmoothPlastic = "plastic", Neon = "plastic", ForceField = "plastic", Rubber = "plastic",
	Fabric = "fabric", Carpet = "fabric", Leather = "fabric",
}

-- THE SOUND of a round landing on each surface (SoundKeys' impact sets),
-- matched to the nearest of them: grass is dirt, snow is sand, ice is
-- glass, plastic is a hollow wood knock, fabric a soft sand thump, water a
-- splash. A few materials sound unlike their surface's look and are set
-- apart below.
ImpactEffects.SOUNDS = {
	default = "impact_concrete", concrete = "impact_concrete", metal = "impact_metal",
	wood = "impact_wood", glass = "impact_glass", dirt = "impact_dirt", grass = "impact_dirt",
	sand = "impact_sand", snow = "impact_sand", ice = "impact_glass", water = "splash",
	plastic = "impact_wood", fabric = "impact_sand", flesh = "impact_flesh",
}
ImpactEffects.MATERIAL_SOUNDS = {
	Pebble = "impact_dirt",       -- gravel: a crunch, not a slab
	Neon = "impact_glass",        -- a lit tube
	ForceField = "impact_glass",
	Rubber = "impact_sand",       -- soft
	Leather = "impact_sand",
	Cardboard = "impact_sand",    -- dull, papery
	Salt = "impact_sand",
	Mud = "impact_dirt",
}

-- The surface a material is ("default" for one not listed; "flesh" for a body).
function ImpactEffects.SurfaceOf(material, isBody)
	if isBody then return "flesh" end
	local name = typeof(material) == "EnumItem" and material.Name or (type(material) == "string" and material) or nil
	return (name and ImpactEffects.MATERIALS[name]) or "default"
end

-- The sound key for a round landing on `material` (or a body).
function ImpactEffects.SoundOf(material, isBody)
	if isBody then return ImpactEffects.SOUNDS.flesh end
	local name = typeof(material) == "EnumItem" and material.Name or (type(material) == "string" and material) or nil
	if name and ImpactEffects.MATERIAL_SOUNDS[name] then return ImpactEffects.MATERIAL_SOUNDS[name] end
	return ImpactEffects.SOUNDS[ImpactEffects.SurfaceOf(material, false)] or ImpactEffects.SOUNDS.default
end

-- AN EMITTER AS IT IS DRAWN: `spec`, with its `painted` fields over it once
-- its sheet is uploaded (`own`).
function ImpactEffects.As(spec, own)
	if not (own and type(spec.painted) == "table") then return spec end
	local out = {}
	for k, v in pairs(spec) do out[k] = v end
	for k, v in pairs(spec.painted) do out[k] = v end
	return out
end

return ImpactEffects
