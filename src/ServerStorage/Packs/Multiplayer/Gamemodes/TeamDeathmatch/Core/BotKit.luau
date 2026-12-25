-- ModuleScript: BotKit (Multiplayer/Gamemodes/TeamDeathmatch/Core)
--
-- WHO THE BOTS ARE: names, faces and clothes, what they wear over them, and
-- the classes they have made for themselves. Everything here is a list to
-- add to:
--
--   NAMES    what they are called on the scoreboard (tagged BOT there)
--   TAGS     clan tags
--   SKINS    #rrggbb
--   HAIR, FACES, SHIRTS, PANTS    asset ids from the catalog, all Roblox's own
--   CLOTH    colours of the kit: { main, straps, hard }
--   HEADS, BODIES, LIMBS   the kit itself, built of parts round the middle of
--            a body part (x right, y up, z back; an R6 torso is 2 x 2 x 1, a
--            limb 1 x 2 x 1, a head about 1.2 across)
--
-- The band on the left arm, and the patch on the chest, are the colour of
-- the side it is on.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local G            = require(ReplicatedStorage:WaitForChild("Glacier"))
local Modules      = ReplicatedStorage:WaitForChild("GlacierModules")
local ItemRegistry = require(Modules:WaitForChild("ItemRegistry"))
local Gunsmith     = require(Modules:WaitForChild("Gunsmith"))
local BotRules     = require(script.Parent:WaitForChild("BotRules"))

local BotKit = {}

BotKit.NAMES = {
	"Kestrel", "Moss", "Dutch", "Fable", "Tundra", "Rook", "Juniper", "Halfstep", "Marlow", "Sable", "Pike", "Ozzy",
	"Lantern", "Brisk", "Cobalt", "Wren", "Tally", "Gravel", "Nimbus", "Hollis", "Vesper", "Knox", "Bramble", "Static",
	"Odessa", "Flint", "Quill", "Harbor", "Mako", "Sorrel", "Denim", "Echo Nine", "Pepper", "Tinker", "Solstice", "Rusty",
	"Umber", "Finch", "Drift", "Copper", "Maple", "Zephyr", "Boots", "Cinder", "Lark", "Otis", "Pixel", "Winter",
}

-- Clan tags some of them wear.
BotKit.TAGS = { "ICE", "FRST", "GLCR", "COLD", "SNOW", "WOLF", "RAIN", "NVA", "OWL", "TEA", "MINT", "CRT" }

BotKit.SKINS = { "#f6d7b8", "#eec39a", "#d9a06b", "#c58c5c", "#a86f43", "#8a5a36", "#6b4226", "#4e2f1b", "#ffe0c4", "#b97c50" }
BotKit.HAIR = { 63690008, 62234425, 62724852, 48474294, 376524487, 451221329, 376526888, 376548738, 451220849, 20573078, 1772336109 }
BotKit.FACES = { 7074764, 7074786, 86487700, 86487766, 144075659, 406001167, 25166274, 7699174, 8560971 }
BotKit.SHIRTS = { 144076358, 144076436, 382537702, 382538059, 382538295, 398634295, 398635081, 398633584, 607785314, 4047884939, 3670737444, 88799608902488 }
BotKit.PANTS = { 144076512, 144076760, 382537569, 382538503, 398634487, 398635338, 398633812, 12893371045 }

BotKit.CLOTH = {
	{ "#4d5238", "#34382a", "#5a6044" },   -- olive
	{ "#8b7a56", "#6a5c40", "#9a8a66" },   -- tan
	{ "#26282b", "#17181a", "#33363a" },   -- black
	{ "#5b6066", "#3d4146", "#6d7278" },   -- grey
	{ "#31405a", "#232d40", "#3d4d69" },   -- navy
	{ "#c9d1d6", "#7f8a92", "#dbe2e6" },   -- snow
	{ "#5a4334", "#3c2c22", "#6b5140" },   -- brown
}

--=====================================================================
-- THE KIT, OUT OF PARTS
--=====================================================================

-- A piece: { shape, size, place, colour, material }. shape "block", "ball"
-- (stretched to its size) or "tube" (its length along x). colour: "main",
-- "straps", "hard" (the cloth's), "side" (the team's) or a #rrggbb. place:
-- { x, y, z, pitch, yaw, roll } (degrees).
local FABRIC, PLASTIC, METAL = "Fabric", "SmoothPlastic", "Metal"

BotKit.HEADS = {
	{ name = "helmet", weight = 5, hair = false, pieces = {
		{ "ball", { 1.46, 1.08, 1.52 }, { 0, 0.4, 0.04 }, "hard", PLASTIC },
		{ "block", { 1.36, 0.16, 1.3 }, { 0, 0.32, 0.1 }, "straps", FABRIC },
		{ "block", { 0.3, 0.24, 0.1 }, { 0, 0.58, -0.7, 12 }, "#1c1d1f", METAL },
		{ "block", { 0.08, 0.16, 0.7 }, { 0.72, 0.38, 0.05 }, "#1c1d1f", PLASTIC },
		{ "block", { 0.08, 0.16, 0.7 }, { -0.72, 0.38, 0.05 }, "#1c1d1f", PLASTIC },
		{ "tube", { 0.2, 0.46, 0.46 }, { 0.68, -0.02, 0.06 }, "main", PLASTIC },
		{ "tube", { 0.2, 0.46, 0.46 }, { -0.68, -0.02, 0.06 }, "main", PLASTIC },
		{ "block", { 0.4, 0.12, 0.05 }, { 0, 0.5, 0.79 }, "side", FABRIC },
	} },
	{ name = "goggles", weight = 3, hair = false, pieces = {
		{ "ball", { 1.44, 1.04, 1.5 }, { 0, 0.42, 0.04 }, "hard", PLASTIC },
		{ "block", { 1.42, 0.14, 1.42 }, { 0, 0.4, 0.02 }, "straps", FABRIC },
		{ "block", { 0.98, 0.34, 0.24 }, { 0, 0.5, -0.68, 14 }, "#1a1b1d", PLASTIC },
		{ "block", { 0.84, 0.22, 0.05 }, { 0, 0.51, -0.81, 14 }, "#e0a640", "Glass" },
	} },
	{ name = "cap", weight = 3, hair = false, pieces = {
		{ "ball", { 1.4, 0.86, 1.42 }, { 0, 0.42, 0.02 }, "main", FABRIC },
		{ "block", { 1.0, 0.07, 0.62 }, { 0, 0.36, -0.86, 8 }, "straps", FABRIC },
		{ "block", { 0.36, 0.22, 0.04 }, { 0, 0.56, -0.66, 18 }, "side", FABRIC },
	} },
	{ name = "backwards", weight = 1.5, hair = false, pieces = {
		{ "ball", { 1.4, 0.86, 1.42 }, { 0, 0.42, 0 }, "main", FABRIC },
		{ "block", { 1.0, 0.07, 0.62 }, { 0, 0.32, 0.88, -10 }, "straps", FABRIC },
	} },
	{ name = "beanie", weight = 2.5, hair = false, pieces = {
		{ "ball", { 1.4, 1.14, 1.4 }, { 0, 0.38, 0.03 }, "main", FABRIC },
		{ "tube", { 0.26, 1.42, 1.42 }, { 0, 0.33, 0.02, 0, 0, 90 }, "straps", FABRIC },
	} },
	{ name = "headset", weight = 2, hair = true, pieces = {
		{ "tube", { 0.22, 0.5, 0.5 }, { 0.68, 0, 0.02 }, "#222427", PLASTIC },
		{ "tube", { 0.22, 0.5, 0.5 }, { -0.68, 0, 0.02 }, "#222427", PLASTIC },
		{ "block", { 1.36, 0.08, 0.16 }, { 0, 0.72, 0.02 }, "#222427", PLASTIC },
		{ "block", { 0.08, 0.72, 0.14 }, { 0.68, 0.38, 0.02 }, "#222427", PLASTIC },
		{ "block", { 0.08, 0.72, 0.14 }, { -0.68, 0.38, 0.02 }, "#222427", PLASTIC },
		{ "block", { 0.06, 0.06, 0.56 }, { -0.66, -0.24, -0.34, 0, -14 }, "#222427", PLASTIC },
	} },
	{ name = "none", weight = 2.5, hair = true, pieces = {} },
}

BotKit.BODIES = {
	{ name = "plates", weight = 5, pieces = {
		{ "block", { 1.62, 1.4, 0.2 }, { 0, 0.12, -0.6 }, "main", FABRIC },
		{ "block", { 1.62, 1.4, 0.14 }, { 0, 0.12, 0.57 }, "main", FABRIC },
		{ "block", { 0.34, 0.12, 1.3 }, { 0.58, 1.02, 0 }, "straps", FABRIC },
		{ "block", { 0.34, 0.12, 1.3 }, { -0.58, 1.02, 0 }, "straps", FABRIC },
		{ "block", { 2.06, 0.52, 1.06 }, { 0, -0.14, 0 }, "straps", FABRIC },
		{ "block", { 0.44, 0.56, 0.2 }, { -0.5, -0.28, -0.79 }, "hard", FABRIC },
		{ "block", { 0.44, 0.56, 0.2 }, { 0, -0.28, -0.79 }, "hard", FABRIC },
		{ "block", { 0.44, 0.56, 0.2 }, { 0.5, -0.28, -0.79 }, "hard", FABRIC },
		{ "block", { 0.26, 0.5, 0.18 }, { 0.6, 0.46, -0.77 }, "#202224", PLASTIC },
		{ "tube", { 0.6, 0.05, 0.05 }, { 0.68, 0.98, -0.77, 0, 0, 90 }, "#202224", PLASTIC },
		{ "block", { 0.54, 0.2, 0.05 }, { -0.28, 0.5, -0.72 }, "side", FABRIC },
	} },
	{ name = "rig", weight = 4, pieces = {
		{ "block", { 0.26, 1.1, 0.08 }, { 0.56, 0.5, -0.53 }, "straps", FABRIC },
		{ "block", { 0.26, 1.1, 0.08 }, { -0.56, 0.5, -0.53 }, "straps", FABRIC },
		{ "block", { 0.26, 0.08, 1.12 }, { 0.56, 1.03, 0 }, "straps", FABRIC },
		{ "block", { 0.26, 0.08, 1.12 }, { -0.56, 1.03, 0 }, "straps", FABRIC },
		{ "block", { 2.05, 0.2, 1.05 }, { 0, -0.2, 0 }, "straps", FABRIC },
		{ "block", { 0.4, 0.6, 0.24 }, { -0.68, -0.22, -0.63 }, "main", FABRIC },
		{ "block", { 0.4, 0.6, 0.24 }, { -0.23, -0.22, -0.63 }, "main", FABRIC },
		{ "block", { 0.4, 0.6, 0.24 }, { 0.23, -0.22, -0.63 }, "main", FABRIC },
		{ "block", { 0.4, 0.6, 0.24 }, { 0.68, -0.22, -0.63 }, "main", FABRIC },
		{ "block", { 0.2, 0.3, 0.05 }, { -0.56, 0.62, -0.6 }, "side", FABRIC },
	} },
	{ name = "light", weight = 2, pieces = {
		{ "block", { 0.3, 2.35, 0.08 }, { 0, 0.1, -0.54, 0, 0, 38 }, "straps", FABRIC },
		{ "block", { 0.46, 0.4, 0.22 }, { 0.42, -0.42, -0.62 }, "main", FABRIC },
		{ "block", { 0.36, 0.2, 0.05 }, { -0.5, 0.56, -0.54 }, "side", FABRIC },
	} },
}

BotKit.BELT = {
	{ "block", { 2.08, 0.24, 1.1 }, { 0, -0.88, 0 }, "straps", FABRIC },
	{ "block", { 0.3, 0.2, 0.08 }, { 0, -0.88, -0.58 }, "#8d8f92", METAL },
	{ "block", { 0.42, 0.44, 0.22 }, { -0.72, -0.86, -0.62 }, "main", FABRIC },
	{ "block", { 0.6, 0.5, 0.26 }, { 0.4, -0.84, 0.62 }, "main", FABRIC },
}

BotKit.LIMBS = {
	band = { { "block", { 1.08, 0.3, 1.08 }, { 0, 0.42, 0 }, "side", FABRIC } },
	glove = {
		{ "block", { 1.05, 0.44, 1.05 }, { 0, -0.8, 0 }, "#1f2123", FABRIC },
		{ "block", { 1.08, 0.1, 1.08 }, { 0, -0.55, 0 }, "straps", FABRIC },
	},
	watch = { { "block", { 1.06, 0.12, 1.06 }, { 0, -0.56, 0 }, "#1c1c1e", PLASTIC }, { "block", { 0.08, 0.26, 0.28 }, { -0.55, -0.56, 0 }, "#30343a", METAL } },
	boot = { { "block", { 1.06, 0.6, 1.08 }, { 0, -0.72, 0 }, "#2a2421", FABRIC }, { "block", { 1.1, 0.12, 1.16 }, { 0, -0.95, -0.02 }, "#151515", PLASTIC } },
	knee = {
		{ "block", { 0.76, 0.5, 0.16 }, { 0, 0.05, -0.55 }, "hard", PLASTIC },
		{ "block", { 1.04, 0.12, 1.04 }, { 0, 0.05, 0 }, "straps", FABRIC },
	},
}

local function colourOf(name, cloth, side)
	if name == "main" then name = cloth[1] elseif name == "straps" then name = cloth[2] elseif name == "hard" then name = cloth[3] end
	if name == "side" then return side end
	return Color3.fromHex(name)
end

-- The pieces as one model round its Handle, which sits at the middle of the
-- body part.
local function build(name, pieces, cloth, side)
	if #pieces == 0 then return nil end
	local model = Instance.new("Model")
	model.Name = name
	local handle = Instance.new("Part")
	handle.Name, handle.Size, handle.Transparency = "Handle", Vector3.new(0.05, 0.05, 0.05), 1
	handle.CFrame = CFrame.identity
	handle.Anchored, handle.CanCollide, handle.CanQuery, handle.CanTouch, handle.Massless = true, false, false, false, true
	handle.Parent = model
	model.PrimaryPart = handle
	for i, piece in ipairs(pieces) do
		local shape, size, at = piece[1], piece[2], piece[3]
		local p = Instance.new("Part")
		p.Name = name .. i
		p.Size = Vector3.new(size[1], size[2], size[3])
		if shape == "tube" then
			p.Shape = Enum.PartType.Cylinder
		elseif shape == "ball" then
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
		end
		p.CFrame = CFrame.new(at[1], at[2], at[3]) * CFrame.Angles(math.rad(at[4] or 0), math.rad(at[5] or 0), math.rad(at[6] or 0))
		p.Color = colourOf(piece[4], cloth, side)
		p.Material = Enum.Material[piece[5] or "SmoothPlastic"]
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.Massless = true, false, false, false, true
		p.Parent = model
	end
	return model
end

-- What one of them wears, picked once: { [point] = { pieces... } }.
local function outfit(random)
	local function join(...)
		local all = {}
		for _, list in ipairs({ ... }) do
			for _, piece in ipairs(list) do table.insert(all, piece) end
		end
		return all
	end
	local head = BotRules.Weighted(BotKit.HEADS, function(h) return h.weight end, random)
	local body = BotRules.Weighted(BotKit.BODIES, function(b) return b.weight end, random)
	local L = BotKit.LIMBS
	local gloves, knees, boots = random() < 0.6, random() < 0.5, random() < 0.7
	local none = {}
	return {
		head = head.pieces,
		chest = join(body.pieces, random() < 0.75 and BotKit.BELT or none),
		arm_left = join(L.band, gloves and L.glove or L.watch),
		arm_right = join(gloves and L.glove or none),
		leg_left = join(boots and L.boot or none, knees and L.knee or none),
		leg_right = join(boots and L.boot or none, knees and L.knee or none),
	}, head.hair
end

--=====================================================================
-- ONE OF THEM
--=====================================================================

-- What there is to pick a class from, in this server.
local function onOffer()
	local ok, there = pcall(G.ClassParts)
	return ok and type(there) == "table" and there or {}
end

local function optionsFor(class)
	local out = {}
	local ok, options = pcall(Gunsmith.OptionsFor, class)
	for slot, list in pairs(ok and options or {}) do
		out[slot] = {}
		for _, a in ipairs(list) do table.insert(out[slot], a.name) end
	end
	return out
end

local function camos()
	local out = {}
	local ok, list = pcall(Gunsmith.Camos)
	for _, c in ipairs(ok and list or {}) do
		if not Gunsmith.Hidden(c) then table.insert(out, c.name) end
	end
	return out
end

-- A gun done up its own way: the class to hand it, itself if that fails.
local function kitted(class, random, plain)
	if not class then return nil end
	local on, camo = BotRules.Kit(plain and {} or optionsFor(class), camos(), random)
	local ok, made = pcall(G.GunWith, class, on, camo)
	return ok and made or class
end

-- A class of its own making, ready to hold: { primary, secondary, melee,
-- grenade } and the primary's sort.
function BotKit.Class(random)
	local class = BotRules.Class(onOffer(), ItemRegistry.Stats, random)
	local gun = class.primary or class.secondary
	class.sort = gun and BotRules.SortOf(ItemRegistry.Stats(gun)) or "other"
	class.primary = kitted(class.primary, random)
	class.secondary = kitted(class.secondary, random, true)
	return class
end

-- Somebody new: a name nobody has, a look, their kit, two classes. `friend`
-- ({ id, name }, Glacier.OfflineFriend): them, in their own avatar, with no more
-- over it than their side's band on the arm.
function BotKit.Someone(taken, random, friend)
	local free = {}
	for _, name in ipairs(BotKit.NAMES) do
		if not taken[name] then table.insert(free, name) end
	end
	local pieces, hair = outfit(random)
	local look = {
		skin = { BotRules.Pick(BotKit.SKINS, random) },
		shirt = { BotRules.Pick(BotKit.SHIRTS, random) },
		pants = { BotRules.Pick(BotKit.PANTS, random) },
		face = { BotRules.Pick(BotKit.FACES, random) },
	}
	if hair then look.hair = { BotRules.Pick(BotKit.HAIR, random) } end
	if friend then look, pieces = { avatar = { friend.id }, otherwise = look }, { arm_left = BotKit.LIMBS.band } end
	return {
		friend = friend and friend.id or nil,
		name = friend and friend.name or #free > 0 and BotRules.Pick(free, random) or "Recruit " .. math.floor(random() * 900 + 100),
		look = look,
		pieces = pieces,
		cloth = BotRules.Pick(BotKit.CLOTH, random),
		skill = BotRules.Skill(random),
		temper = BotRules.Temper(random),
		classes = {},
		worn = {},      -- [side] = { [point] = model }
		-- As far along as the people it stands in for: most of them not very.
		rank = math.floor(random() * 11) + 1, prestige = random() < 0.35 and math.floor(random() ^ 2 * 6) + 1 or 0,
		tag = random() < 0.4 and BotRules.Pick(BotKit.TAGS, random) or nil,
	}
end

-- The models it wears on a side, made the first time.
function BotKit.Worn(who, side, colour)
	local set = who.worn[side]
	if not set then
		set = {}
		for point, pieces in pairs(who.pieces) do set[point] = build("Kit_" .. point, pieces, who.cloth, colour) end
		who.worn[side] = set
	end
	return set
end

return BotKit
