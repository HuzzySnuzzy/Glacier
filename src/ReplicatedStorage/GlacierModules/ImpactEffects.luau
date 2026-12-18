-- ModuleScript: ReplicatedStorage/GlacierModules/ImpactEffects
-- WHAT A SHOT THROWS UP WHERE IT LANDS, surface by surface (Player/ImpactFX
-- draws it). Data only: change a texture, a colour or a count here and every
-- gun's impacts on that surface change with it.
--
-- TEXTURES are Roblox's own built-in particle images until real ones go in:
-- put your own `rbxassetid://<id>` (or a plain number) in TEX below, or on
-- any one emitter's `texture`, and only that one changes.
--
-- Each surface is
--   hole = "rbxassetid://..."   its bullet hole's decal (cl_bulletHoleTexture
--                               when left out); false: no hole (water)
--   size = 0.25                 that hole's width, studs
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
local function dust(color, count, big)
	big = big or 1
	return { texture = TEX.dust, color = color, count = count or 3, life = { 0.6, 1.2 }, speed = { 2, 5 },
		spread = 30, size = { 0.3 * big, 1.4 * big }, fade = { 0.45, 1 }, drag = 3, fall = 1, spin = { -40, 40 } }
end

ImpactEffects.Surfaces = {
	default = {
		emit = {
			dust(rgb(175, 170, 160), 3),
			{ texture = TEX.chip, color = rgb(120, 116, 110), count = 4, life = { 0.3, 0.7 }, speed = { 8, 15 },
				spread = 40, size = { 0.12, 0.08 }, fade = { 0, 0.3 }, fall = 50 },
		},
	},
	concrete = {
		emit = {
			dust(rgb(178, 172, 162), 4),
			{ texture = TEX.chip, color = rgb(118, 114, 108), count = 7, life = { 0.4, 0.8 }, speed = { 9, 17 },
				spread = 45, size = { 0.13, 0.09 }, fade = { 0, 0.3 }, fall = 55, spin = { -300, 300 } },
		},
	},
	metal = {
		emit = {
			{ texture = TEX.spark, color = { rgb(255, 235, 170), rgb(255, 120, 40) }, count = 10, life = { 0.12, 0.35 },
				speed = { 16, 32 }, spread = 60, size = { 0.18, 0.02 }, fade = { 0, 0.2 }, fall = 70, glow = 1, streak = true },
			{ texture = TEX.flash, color = rgb(255, 210, 140), count = 1, life = { 0.05, 0.07 }, speed = { 0, 0 },
				spread = 0, size = { 0.7, 0.2 }, fade = { 0.1, 1 }, glow = 1, spin = { -200, 200 } },
			dust(rgb(95, 95, 98), 2, 0.6),
		},
	},
	wood = {
		emit = {
			dust(rgb(150, 118, 82), 3),
			{ texture = TEX.splint, color = rgb(126, 92, 58), count = 7, life = { 0.4, 0.8 }, speed = { 8, 15 },
				spread = 45, size = { 0.16, 0.1 }, fade = { 0, 0.3 }, fall = 45, streak = true },
		},
	},
	glass = {
		emit = {
			{ texture = TEX.shard, color = rgb(215, 232, 255), count = 12, life = { 0.5, 1 }, speed = { 6, 14 },
				spread = 55, size = { 0.14, 0.1 }, fade = { 0.1, 0.6 }, fall = 50, glow = 0.35, spin = { -400, 400 } },
			dust(rgb(225, 230, 235), 1, 0.6),
		},
	},
	dirt = {
		emit = {
			dust(rgb(128, 106, 80), 4, 1.3),
			{ texture = TEX.clump, color = rgb(92, 72, 52), count = 8, life = { 0.4, 0.8 }, speed = { 9, 17 },
				spread = 22, size = { 0.22, 0.14 }, fade = { 0, 0.4 }, fall = 50 },
		},
	},
	grass = {
		emit = {
			dust(rgb(120, 104, 78), 3, 1.2),
			{ texture = TEX.clump, color = rgb(88, 70, 50), count = 5, life = { 0.4, 0.8 }, speed = { 8, 15 },
				spread = 22, size = { 0.2, 0.14 }, fade = { 0, 0.4 }, fall = 50 },
			{ texture = TEX.leaf, color = rgb(84, 128, 52), count = 6, life = { 0.6, 1.1 }, speed = { 5, 10 },
				spread = 40, size = { 0.16, 0.12 }, fade = { 0, 0.5 }, fall = 20, drag = 2, spin = { -300, 300 } },
		},
	},
	sand = {
		emit = {
			dust(rgb(214, 194, 146), 5, 1.3),
			{ texture = TEX.clump, color = rgb(196, 174, 124), count = 10, life = { 0.4, 0.8 }, speed = { 8, 16 },
				spread = 25, size = { 0.12, 0.08 }, fade = { 0, 0.4 }, fall = 50 },
		},
	},
	snow = {
		emit = {
			dust(rgb(240, 245, 255), 6, 1.5),
			{ texture = TEX.clump, color = rgb(235, 242, 255), count = 6, life = { 0.5, 0.9 }, speed = { 6, 12 },
				spread = 30, size = { 0.2, 0.12 }, fade = { 0, 0.5 }, fall = 35 },
		},
	},
	ice = {
		emit = {
			{ texture = TEX.shard, color = rgb(200, 228, 255), count = 9, life = { 0.4, 0.8 }, speed = { 7, 14 },
				spread = 50, size = { 0.13, 0.09 }, fade = { 0.1, 0.6 }, fall = 50, glow = 0.3, spin = { -400, 400 } },
			dust(rgb(230, 240, 255), 3),
		},
	},
	water = {
		hole = false,
		emit = {
			{ texture = TEX.spray, color = rgb(225, 238, 250), count = 8, life = { 0.4, 0.8 }, speed = { 10, 18 },
				spread = 15, size = { 0.25, 0.55 }, fade = { 0.2, 1 }, fall = 40 },
			{ texture = TEX.drop, color = rgb(210, 230, 250), count = 8, life = { 0.4, 0.8 }, speed = { 6, 12 },
				spread = 35, size = { 0.1, 0.06 }, fade = { 0.1, 0.5 }, fall = 50, glow = 0.2 },
		},
	},
	plastic = {
		emit = {
			dust(rgb(205, 205, 205), 2, 0.8),
			{ texture = TEX.chip, color = rgb(170, 170, 170), count = 5, life = { 0.3, 0.6 }, speed = { 7, 13 },
				spread = 40, size = { 0.1, 0.07 }, fade = { 0, 0.3 }, fall = 45, spin = { -300, 300 } },
		},
	},
	fabric = {
		emit = {
			{ texture = TEX.lint, color = rgb(205, 198, 186), count = 5, life = { 0.8, 1.6 }, speed = { 2, 5 },
				spread = 40, size = { 0.15, 0.4 }, fade = { 0.3, 1 }, fall = 2, drag = 4, spin = { -60, 60 } },
		},
	},
	flesh = {
		hole = false,
		emit = {
			{ texture = TEX.blood, color = rgb(118, 12, 12), count = 4, life = { 0.2, 0.45 }, speed = { 2, 6 },
				spread = 35, size = { 0.3, 1 }, fade = { 0.25, 1 }, drag = 4 },
			{ texture = TEX.drop, color = rgb(105, 6, 6), count = 6, life = { 0.3, 0.6 }, speed = { 5, 11 },
				spread = 40, size = { 0.1, 0.06 }, fade = { 0, 0.3 }, fall = 50 },
		},
	},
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

return ImpactEffects
