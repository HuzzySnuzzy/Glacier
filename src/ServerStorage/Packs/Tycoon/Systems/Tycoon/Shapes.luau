-- ModuleScript: Tycoon/Shapes -- what the ice, what is made of it, the sleds and the
-- drones look like: a few plain parts each, made here on every screen and kept to use
-- again. Swap any of them for your own by changing its list.
--
--   local thing = Shapes.Take(folder, "ice", "rare")    kinds below; a kind of ice (Ice.TIERS)
--   Shapes.Size(thing, 0.8)                             to its full size's 1
--   Shapes.At(thing, cframe, parts, places)             into the two lists for BulkMoveTo
--   Shapes.Give(thing)                                  done with

local Ice = require(script.Parent:WaitForChild("Ice"))

local Shapes = {}

local AWAY = CFrame.new(0, -4000, 0)
local WHITE = Color3.fromRGB(236, 246, 255)
local STEEL, DARK, PALE = Color3.fromRGB(96, 106, 120), Color3.fromRGB(38, 42, 50), Color3.fromRGB(176, 188, 202)
local WOOD, PLANK = Color3.fromRGB(104, 74, 50), Color3.fromRGB(146, 108, 74)
local CYAN, WARM, RED = Color3.fromRGB(110, 226, 255), Color3.fromRGB(255, 206, 140), Color3.fromRGB(226, 74, 52)
local BLUE = Color3.fromRGB(96, 186, 240)
local A = CFrame.Angles
local function at(x, y, z) return CFrame.new(x, y, z) end

-- { size, where in it, colour, material, extra }. Colour "tier": the ice's own; "deep": darker.
local S = Ice.SIZE
local ICE = {
	common = { { { S * 0.84, S * 0.84, S * 0.84 }, at(0, 0, 0), "tier", "Ice" }, { { S * 0.7, S * 0.76, S * 0.8 }, at(0.12, 0.1, -0.08) * A(0.5, 0.7, 0.2), WHITE, "Glass", { Transparency = 0.45 } } },
	uncommon = { { { S * 0.62, S * 0.9, S * 0.62 }, at(0, 0, 0) * A(0.1, 0.4, 0.14), "tier", "Neon" }, { { S * 0.8, S * 0.7, S * 0.8 }, at(0, -0.06, 0) * A(0.3, 0.2, 0.5), "tier", "Glass", { Transparency = 0.5 } } },
	rare = { { { S * 0.86, S * 0.8, S * 0.86 }, at(0, 0, 0), "tier", "Glass", { Transparency = 0.05 } }, { { S * 0.9, S * 0.24, S * 0.62 }, at(0, 0.05, 0) * A(0.35, 0.6, 0.4), Color3.fromRGB(255, 108, 34), "Neon" } },
	mythic = { { { S * 0.56, S * 0.86, S * 0.56 }, at(0, 0, 0) * A(0.2, 0.5, 0.2), Color3.fromRGB(214, 160, 255), "Neon" }, { { S, S, S }, at(0, 0, 0), "tier", "ForceField", { Transparency = -0.4 } } },
	-- (A slab, clear through.)
	blue = { { { S * 0.92, S * 0.62, S * 0.8 }, at(0, -0.05, 0) * A(0.06, 0.2, 0.05), "tier", "Glass", { Transparency = 0.12 } }, { { S * 0.6, S * 0.16, S * 0.7 }, at(0, 0.5, 0) * A(0.05, 0.5, 0.05), WHITE, "Ice" } },
	-- (With something in it.)
	amber = { { { S * 0.82, S * 0.82, S * 0.82 }, at(0, 0, 0) * A(0.1, 0.3, 0.1), "tier", "Glass", { Transparency = 0.35 } }, { { S * 0.24, S * 0.16, S * 0.42 }, at(0, 0, 0) * A(0.4, 0.8, 0.2), Color3.fromRGB(48, 30, 18), "SmoothPlastic" } },
	gold = { { { S * 0.84, S * 0.8, S * 0.84 }, at(0, 0, 0), Color3.fromRGB(206, 226, 240), "Ice" }, { { S * 0.88, S * 0.16, S * 0.5 }, at(0, 0.1, 0) * A(0.4, 0.5, 0.5), "tier", "Foil" }, { { S * 0.3, S * 0.86, S * 0.3 }, at(0.3, 0, 0.3) * A(0.2, 0, 0.3), "tier", "Neon" } },
	aurora = { { { S * 0.4, S, S * 0.4 }, at(0, 0.05, 0) * A(0.05, 0.4, 0.08), "tier", "Neon" }, { { S * 0.34, S * 0.74, S * 0.34 }, at(0.42, -0.14, 0.1) * A(0.1, 0.3, -0.36), Color3.fromRGB(110, 190, 255), "Neon" }, { { S * 0.3, S * 0.64, S * 0.3 }, at(-0.42, -0.2, -0.1) * A(-0.1, 0.6, 0.4), Color3.fromRGB(196, 130, 255), "Neon" } },
	black = { { { S * 0.86, S * 0.86, S * 0.86 }, at(0, 0, 0) * A(0.3, 0.4, 0.2), "tier", "Glass" }, { { S * 0.9, S * 0.05, S * 0.9 }, at(0, 0.1, 0) * A(0.6, 0.3, 0.3), Color3.fromRGB(130, 90, 230), "Neon" } },
	tide = { { { S * 0.9, S * 0.84, S * 0.9 }, at(0, 0, 0), "tier", "Glass", { Transparency = 0.25 } }, { { S * 0.7, S * 0.3, S * 0.72 }, at(0, -0.2, 0) * A(0.2, 0.4, 0.14), Color3.fromRGB(190, 255, 246), "Neon", { Transparency = 0.3 } } },
	ancient = { { { S * 0.86, S * 0.7, S * 0.86 }, at(0, -0.08, 0), "tier", "Marble" }, { { S * 0.9, S * 0.1, S * 0.9 }, at(0, 0.12, 0), Color3.fromRGB(255, 214, 120), "Neon" }, { { S * 0.5, S * 0.24, S * 0.5 }, at(0, 0.62, 0) * A(0, 0.78, 0), "tier", "Marble" } },
	storm = { { { S * 0.5, S * 0.96, S * 0.5 }, at(0, 0, 0) * A(0.3, 0.2, 0.4), "tier", "Neon" }, { { S * 0.5, S * 0.96, S * 0.5 }, at(0, 0, 0) * A(-0.4, 0.9, -0.3), WHITE, "Neon", { Transparency = 0.35 } }, { { S * 0.9, S * 0.9, S * 0.9 }, at(0, 0, 0) * A(0.2, 0.5, 0.1), Color3.fromRGB(96, 110, 150), "Glass", { Transparency = 0.6 } } },
	zero = { { { S * 0.6, S * 0.6, S * 0.6 }, at(0, 0, 0) * A(0.6, 0.78, 0), WHITE, "Neon" }, { { S, S, S }, at(0, 0, 0), "tier", "ForceField", { Transparency = -0.6 } }, { { S * 0.76, S * 0.76, S * 0.76 }, at(0, 0, 0) * A(0.2, 0.2, 0.9), Color3.fromRGB(190, 236, 255), "Glass", { Transparency = 0.55 } } },
}

local KINDS = {
	Cubes = function()
		return { { { 0.74, 0.74, 0.74 }, at(-0.4, -0.42, 0.24) * A(0, 0.3, 0), "tier", "Ice" }, { { 0.74, 0.74, 0.74 }, at(0.42, -0.42, -0.2) * A(0, -0.4, 0), "tier", "Ice" },
			{ { 0.7, 0.7, 0.7 }, at(0, 0.28, 0.06) * A(0.1, 0.8, 0.1), WHITE, "Glass", { Transparency = 0.25 } } }
	end,
	Water = function()
		return { { { 1.5, 0.96, 0.96 }, at(0, -0.05, 0) * A(0, 0, math.pi / 2), BLUE, "Glass", { Shape = Enum.PartType.Cylinder, Transparency = 0.25 } },
			{ { 0.5, 1.02, 1.02 }, at(0, -0.1, 0) * A(0, 0, math.pi / 2), "tier", "SmoothPlastic", { Shape = Enum.PartType.Cylinder } },
			{ { 0.34, 0.5, 0.5 }, at(0, 0.86, 0) * A(0, 0, math.pi / 2), WHITE, "SmoothPlastic", { Shape = Enum.PartType.Cylinder } } }
	end,
	Sculpture = function()
		return { { { 1.3, 0.3, 1.3 }, at(0, -0.72, 0), DARK, "Metal" }, { { 0.62, 1.7, 0.62 }, at(0, 0.2, 0) * A(0, 0.78, 0), "tier", "Neon" },
			{ { 0.42, 1.1, 0.42 }, at(0.4, -0.05, 0.22) * A(0.2, 0.3, -0.34), WHITE, "Glass", { Transparency = 0.2 } }, { { 0.36, 0.9, 0.36 }, at(-0.38, -0.12, -0.2) * A(-0.2, 0.5, 0.4), WHITE, "Glass", { Transparency = 0.2 } } }
	end,
	-- ...and of the machines further on: cut square, in a crate, cast, struck, cut again.
	Block = function() return { { { 1.5, 1.2, 1.5 }, at(0, 0, 0), "tier", "Ice" }, { { 1.54, 0.12, 1.54 }, at(0, 0.3, 0), WHITE, "SmoothPlastic", { Transparency = 0.4 } } } end,
	Crate = function()
		return { { { 1.7, 1.2, 1.7 }, at(0, -0.1, 0), PLANK, "WoodPlanks" }, { { 1.4, 0.5, 1.4 }, at(0, 0.6, 0), "tier", "Ice" }, { { 1.8, 0.2, 1.8 }, at(0, -0.5, 0), WOOD, "Wood" }, { { 1.8, 0.2, 1.8 }, at(0, 0.36, 0), WOOD, "Wood" } }
	end,
	Ingot = function() return { { { 0.8, 0.5, 1.8 }, at(0, -0.3, 0), "tier", "Metal" }, { { 0.6, 0.3, 1.5 }, at(0, 0, 0), "tier", "Metal" }, { { 0.3, 0.06, 0.9 }, at(0, 0.17, 0), WHITE, "Neon", { Transparency = 0.3 } } } end,
	Coin = function()
		local out = {}
		for i = 0, 2 do table.insert(out, { { 0.24, 1.3, 1.3 }, at(i * 0.1 - 0.1, -0.5 + i * 0.26, 0) * A(0, 0, math.pi / 2), i == 1 and WHITE or "tier", "Metal", { Shape = Enum.PartType.Cylinder } }) end
		return out
	end,
	Gem = function() return { { { 0.94, 0.94, 0.94 }, at(0, 0.05, 0) * A(0.615, 0.785, 0), "tier", "Glass", { Transparency = 0.1 } }, { { 0.66, 0.66, 0.66 }, at(0, 0.05, 0) * A(0.615, 0.785, 0), WHITE, "Neon", { Transparency = 0.35 } } } end,
	Vial = function()
		return { { { 1.3, 0.66, 0.66 }, at(0, -0.1, 0) * A(0, 0, math.pi / 2), WHITE, "Glass", { Shape = Enum.PartType.Cylinder, Transparency = 0.55 } }, { { 0.9, 0.5, 0.5 }, at(0, -0.24, 0) * A(0, 0, math.pi / 2), "tier", "Neon", { Shape = Enum.PartType.Cylinder } },
			{ { 0.24, 0.72, 0.72 }, at(0, 0.62, 0) * A(0, 0, math.pi / 2), DARK, "Metal", { Shape = Enum.PartType.Cylinder } } }
	end,
	Cell = function()
		return { { { 0.9, 0.9, 0.9 }, at(0, 0, 0), "tier", "Neon", { Shape = Enum.PartType.Ball } }, { { 0.26, 1.2, 1.2 }, at(0, 0.6, 0) * A(0, 0, math.pi / 2), STEEL, "Metal", { Shape = Enum.PartType.Cylinder } }, { { 0.26, 1.2, 1.2 }, at(0, -0.6, 0) * A(0, 0, math.pi / 2), STEEL, "Metal", { Shape = Enum.PartType.Cylinder } },
			{ { 0.16, 1.1, 0.16 }, at(0.5, 0, 0), STEEL, "Metal" }, { { 0.16, 1.1, 0.16 }, at(-0.5, 0, 0), STEEL, "Metal" } }
	end,
	Core = function() return { { { 1.1, 1.1, 1.1 }, at(0, 0, 0), WHITE, "Neon", { Shape = Enum.PartType.Ball } }, { { 1.7, 1.7, 1.7 }, at(0, 0, 0), "tier", "ForceField", { Shape = Enum.PartType.Ball, Transparency = -0.4 } }, { { 0.14, 2, 2 }, at(0, 0, 0) * A(0.4, 0, 0.5), "tier", "Neon", { Shape = Enum.PartType.Cylinder, Transparency = 0.5 } } } end,
	-- What it is hauled on: its middle over the snow, its front to -Z.
	Wood = function()
		return { { { 3, 0.25, 4.8 }, at(0, 0.75, 0), PLANK, "WoodPlanks" }, { { 0.25, 0.5, 5.6 }, at(-1.2, 0.3, 0), WOOD, "Wood" }, { { 0.25, 0.5, 5.6 }, at(1.2, 0.3, 0), WOOD, "Wood" },
			{ { 2.65, 0.25, 0.25 }, at(0, 1.15, -2.6), WOOD, "Wood" }, { { 0.25, 0.9, 0.25 }, at(-1.2, 0.85, -2.6), WOOD, "Wood" }, { { 0.25, 0.9, 0.25 }, at(1.2, 0.85, -2.6), WOOD, "Wood" } }
	end,
	Steel = function()
		return { { { 3.4, 0.25, 5.6 }, at(0, 0.8, 0), STEEL, "DiamondPlate" }, { { 0.25, 0.6, 6.6 }, at(-1.4, 0.35, 0), DARK, "Metal" }, { { 0.25, 0.6, 6.6 }, at(1.4, 0.35, 0), DARK, "Metal" },
			{ { 0.2, 0.5, 5.6 }, at(-1.7, 1.15, 0), PALE, "Metal" }, { { 0.2, 0.5, 5.6 }, at(1.7, 1.15, 0), PALE, "Metal" }, { { 3.4, 0.25, 0.3 }, at(0, 1.5, -2.9), RED, "Metal" } }
	end,
	Insulated = function()
		return { { { 3.8, 0.4, 6.2 }, at(0, 0.8, 0), WHITE, "SmoothPlastic" }, { { 0.3, 0.7, 7 }, at(-1.5, 0.4, 0), DARK, "Metal" }, { { 0.3, 0.7, 7 }, at(1.5, 0.4, 0), DARK, "Metal" },
			{ { 0.35, 1.1, 6.2 }, at(-1.9, 1.5, 0), WHITE, "SmoothPlastic" }, { { 0.35, 1.1, 6.2 }, at(1.9, 1.5, 0), WHITE, "SmoothPlastic" }, { { 4.1, 1.1, 0.35 }, at(0, 1.5, -3.1), WHITE, "SmoothPlastic" },
			{ { 0.4, 0.18, 6.3 }, at(-1.9, 2.1, 0), CYAN, "Neon" }, { { 0.4, 0.18, 6.3 }, at(1.9, 2.1, 0), CYAN, "Neon" } }
	end,
	Motor = function()
		return { { { 4, 0.5, 7.4 }, at(0, 0.9, 0), DARK, "Metal" }, { { 0.9, 0.7, 6 }, at(0, 0.4, 0.6), Color3.fromRGB(24, 26, 30), "Fabric" }, { { 0.3, 0.6, 7.6 }, at(-1.7, 0.35, -0.4), PALE, "Metal" }, { { 0.3, 0.6, 7.6 }, at(1.7, 0.35, -0.4), PALE, "Metal" },
			{ { 0.35, 1, 6 }, at(-2, 1.6, -0.4), RED, "SmoothPlastic" }, { { 0.35, 1, 6 }, at(2, 1.6, -0.4), RED, "SmoothPlastic" }, { { 4.2, 1.2, 0.8 }, at(0, 1.7, -3.7), RED, "SmoothPlastic" },
			{ { 2.4, 1.3, 1.2 }, at(0, 1.7, 3.3), STEEL, "Metal" }, { { 2.6, 0.3, 0.2 }, at(0, 1.9, -4.15), WARM, "Neon" }, { { 0.3, 2.4, 2.4 }, at(0, 2.6, 4) * A(0, math.pi / 2, 0), PALE, "Metal", { Shape = Enum.PartType.Cylinder, Transparency = 0.4 } } }
	end,
	-- (Neither of these touches the ground.)
	Hover = function()
		local glow = Color3.fromRGB(90, 255, 190)
		return { { { 4.2, 0.5, 7.6 }, at(0, 1.3, 0), DARK, "Metal" }, { { 3.4, 0.3, 6.6 }, at(0, 0.85, 0), glow, "Neon" }, { { 0.4, 0.9, 7 }, at(-2.2, 1.9, 0), PALE, "Metal" }, { { 0.4, 0.9, 7 }, at(2.2, 1.9, 0), PALE, "Metal" },
			{ { 4.2, 1.1, 0.5 }, at(0, 2, -3.8), PALE, "Metal" }, { { 0.9, 0.9, 1.2 }, at(-2.2, 1.2, 3.9), glow, "Neon" }, { { 0.9, 0.9, 1.2 }, at(2.2, 1.2, 3.9), glow, "Neon" } }
	end,
	Cargo = function()
		local glow, gold = Color3.fromRGB(255, 240, 110), Color3.fromRGB(226, 172, 60)
		return { { { 4.8, 0.6, 9 }, at(0, 1.5, 0), DARK, "DiamondPlate" }, { { 3.8, 0.3, 8 }, at(0, 1, 0), glow, "Neon" }, { { 0.4, 1.2, 8.4 }, at(-2.5, 2.3, 0), gold, "Metal" }, { { 0.4, 1.2, 8.4 }, at(2.5, 2.3, 0), gold, "Metal" },
			{ { 4.8, 1.4, 0.5 }, at(0, 2.4, -4.4), gold, "Metal" }, { { 3, 1.6, 1 }, at(0, 2.1, 4.7), STEEL, "Metal" }, { { 1.1, 1.1, 1 }, at(-1.6, 1.6, 5), glow, "Neon" }, { { 1.1, 1.1, 1 }, at(1.6, 1.6, 5), glow, "Neon" } }
	end,
	Drone = function()
		local list = { { { 1.7, 0.6, 1.7 }, at(0, 0, 0), DARK, "Metal" }, { { 1, 0.5, 1 }, at(0, 0.42, 0), "tier", "Neon", { Shape = Enum.PartType.Ball } }, { { 0.3, 0.8, 0.3 }, at(0, -0.6, 0), STEEL, "Metal" } }
		for _, sx in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				table.insert(list, { { 0.2, 0.2, 1.5 }, at(sx * 1, 0.05, sz * 1) * A(0, sx * sz * math.pi / 4, 0), STEEL, "Metal" })
				table.insert(list, { { 0.08, 1.8, 1.8 }, at(sx * 1.45, 0.25, sz * 1.45) * A(0, 0, math.pi / 2), WHITE, "Glass", { Shape = Enum.PartType.Cylinder, Transparency = 0.6 } })
			end
		end
		return list
	end,
}

-- Where the i-th of what is on a sled stands: two across, so many along, and up; past
-- MOST of them no more are drawn (it is a full sled either way).
Shapes.DECK = { Wood = { y = 0.9, long = 2 }, Steel = { y = 0.95, long = 3 }, Insulated = { y = 1.05, long = 3 }, Motor = { y = 1.2, long = 3 }, Hover = { y = 1.6, long = 4 }, Cargo = { y = 1.85, long = 5 } }
Shapes.MOST = 30
function Shapes.OnDeck(sled, i)
	local d = Shapes.DECK[sled] or Shapes.DECK.Wood
	local layer = math.floor((i - 1) / (d.long * 2))
	local k = (i - 1) % (d.long * 2)
	local x, z = k % 2 * 1.6 - 0.8, (math.floor(k / 2) - (d.long - 1) / 2) * 1.7
	return CFrame.new(x * (layer % 2 == 0 and 1 or 0.86), d.y + 0.72 + layer * 1.3, z * (layer % 2 == 0 and 1 or 0.86)) * A(0, (i * 2.4) % 6.28, 0)
end

function Shapes.Colour(tier)
	local c = Ice.Of(tier).colour
	return Color3.fromRGB(c[1], c[2], c[3])
end

-- ...and on a screen, where what is dark in the world would not be seen.
function Shapes.Mark(tier)
	local c = Ice.Of(tier).mark
	return Color3.fromRGB(c[1], c[2], c[3])
end

local pools = {}         -- [kind|tier] = { things }

function Shapes.Take(folder, kind, tier)
	tier = Ice.Tier(tier)
	local key = kind .. "|" .. tier
	local pool = pools[key]
	local thing = pool and table.remove(pool)
	if thing then
		-- (It stays in the folder it was made in, Haul's or Blocks's: both are there for good.)
		return thing
	end
	local list = kind == "ice" and ICE[tier] or (KINDS[kind] or KINDS.Cubes)()
	local colour = Shapes.Colour(tier)
	thing = { key = key, kind = kind, tier = tier, parts = {}, offs = {}, sizes = {}, scale = 1 }
	for i, spec in ipairs(list) do
		local p = Instance.new("Part")
		p.Name = kind
		p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = true, false, false, false, kind ~= "ice" and i <= 2
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		local size = Vector3.new(spec[1][1], spec[1][2], spec[1][3])
		p.Size = size
		p.Color = spec[3] == "tier" and colour or spec[3]
		p.Material = Enum.Material[spec[4]]
		for k, v in pairs(spec[5] or {}) do p[k] = v end
		p.CFrame = AWAY
		p.Parent = folder
		thing.parts[i], thing.offs[i], thing.sizes[i] = p, spec[2], size
	end
	return thing
end

-- (In steps: a size is a new shape for the engine, a place is not.)
function Shapes.Size(thing, scale)
	if math.abs(scale - thing.scale) < 0.02 then return end
	thing.scale = scale
	for i, p in ipairs(thing.parts) do p.Size = thing.sizes[i] * scale end
end

function Shapes.At(thing, cf, parts, places)
	local k = thing.scale
	for i, p in ipairs(thing.parts) do
		local off = thing.offs[i]
		table.insert(parts, p)
		table.insert(places, cf * (k == 1 and off or CFrame.new(off.Position * k) * off.Rotation))
	end
	thing.away = false
end

function Shapes.Hide(thing, parts, places)
	if thing.away then return end
	thing.away = true
	for _, p in ipairs(thing.parts) do
		table.insert(parts, p)
		table.insert(places, AWAY)
	end
end

function Shapes.Give(thing)
	for _, p in ipairs(thing.parts) do p.CFrame = AWAY end
	Shapes.Size(thing, 1)
	thing.away = true
	pools[thing.key] = pools[thing.key] or {}
	if #pools[thing.key] < 30 then
		table.insert(pools[thing.key], thing)
	else
		for _, p in ipairs(thing.parts) do p:Destroy() end
	end
end

-- What rises off ice still in the ground: smoke and embers off the volcanic kind, sparkles
-- off the cosmic. (Ice.TIERS: fire, sparkle.) `part`: what it comes off.
local PARTICLES = "rbxasset://textures/particles/"
local function keys(...)
	local list = {}
	for _, k in ipairs({ ... }) do table.insert(list, NumberSequenceKeypoint.new(k[1], k[2])) end
	return NumberSequence.new(list)
end
local AIR = {
	fire = {
		{ Name = "Smoke", Enabled = true, Texture = PARTICLES .. "smoke_main.dds", Color = ColorSequence.new(Color3.fromRGB(58, 48, 52)), Rate = 3,
			Lifetime = NumberRange.new(2.6, 4.4), Speed = NumberRange.new(1.6, 3), Size = keys({ 0, 1.4 }, { 1, 5 }), Transparency = keys({ 0, 1 }, { 0.2, 0.62 }, { 1, 1 }),
			LightEmission = 0, LightInfluence = 1, Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-20, 20), SpreadAngle = Vector2.new(14, 14) },
		{ Name = "Embers", Enabled = true, Texture = PARTICLES .. "fire_main.dds", Color = ColorSequence.new(Color3.fromRGB(255, 176, 74), Color3.fromRGB(255, 74, 26)), Rate = 7,
			Lifetime = NumberRange.new(1, 2.2), Speed = NumberRange.new(2.4, 5), Size = keys({ 0, 0.5 }, { 1, 0.1 }), Transparency = keys({ 0, 0.1 }, { 0.7, 0.3 }, { 1, 1 }),
			LightEmission = 1, LightInfluence = 0, Rotation = NumberRange.new(0, 360), SpreadAngle = Vector2.new(24, 24) },
	},
	sparkle = {
		{ Name = "Stars", Enabled = true, Texture = PARTICLES .. "sparkles_main.dds", Color = ColorSequence.new(Color3.fromRGB(236, 214, 255), Color3.fromRGB(150, 110, 255)), Rate = 14,
			Lifetime = NumberRange.new(0.8, 2), Speed = NumberRange.new(0.6, 2.4), Size = keys({ 0, 0 }, { 0.25, 0.7 }, { 1, 0 }), Transparency = keys({ 0, 0 }, { 0.8, 0.2 }, { 1, 1 }),
			LightEmission = 1, LightInfluence = 0, Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-90, 90), SpreadAngle = Vector2.new(180, 180) },
	},
}
function Shapes.Air(part, tier)
	local out, t = {}, Ice.Of(tier)
	for _, kind in ipairs({ "fire", "sparkle" }) do
		for _, props in ipairs(t[kind] and AIR[kind] or {}) do
			local e = Instance.new("ParticleEmitter")
			for k, v in pairs(props) do e[k] = v end
			e.Parent = part
			table.insert(out, e)
		end
	end
	return out
end

return Shapes
