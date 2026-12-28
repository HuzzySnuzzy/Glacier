-- ModuleScript: Tycoon/DevTools
--
-- THE TYCOON PACK'S PART OF GLACIER DEV TOOLS (its Hooks tab): a tycoon map
-- without typing a tag.
--
--   New map        ground, as many plots as you say, each with a hopper, a belt
--                  and the first things to buy, and ice between them to mine:
--                  it plays as it is
--   Ice and places something to mine, of any kind, where you look; somewhere it
--                  melts slower, or faster
--   This plot      the one you have something selected in (or are looking at)
--     Put down     a hopper, a belt, a crusher, a drone's dock, a sled, a pick...
--                  where you look
--     Button       makes a button for what is selected: it is bought from then on
--     Buttons      each with its price and what it comes after, to change
--     Copy         another like it where you look; or this one in place of
--                  all the others, each where it stands
--   Check          what is wrong with every plot, each with the parts to select;
--                  and how long this one takes to finish, button by button
--   Markers        plots, buttons and the way the blocks go, in the 3D view
--                  while this is open
--
-- What it says of a plot it works out with the game's own code (Systems/Tycoon: Rules,
-- Read). Dev Tools runs a copy of this (Studio only; the game never does). Plain Lua
-- 5.1, as the plugin is. docs/TYCOON.md.

local CollectionService = game:GetService("CollectionService")
local Selection = game:GetService("Selection")
local RunService = game:GetService("RunService")

local UI, History, Maps   -- Dev Tools' kits, from ctx each time it draws
local Rules, Read, Ice    -- the pack's own

local Tab = {}
Tab.Title = "Tycoon"

local UP = Vector3.new(0, 1, 0)
local SNOW, ICE, STEEL = Color3.fromRGB(232, 240, 248), Color3.fromRGB(170, 214, 240), Color3.fromRGB(92, 104, 118)
local DARK, GOLD, RED, CYAN = Color3.fromRGB(44, 50, 58), Color3.fromRGB(255, 206, 84), Color3.fromRGB(235, 80, 66), Color3.fromRGB(110, 226, 255)
local GREEN, GROUND = Color3.fromRGB(110, 220, 130), Color3.fromRGB(150, 160, 172)
local WOOD, PLANK, PALE = Color3.fromRGB(104, 74, 50), Color3.fromRGB(146, 108, 74), Color3.fromRGB(176, 188, 202)
local WIDE, APART, FIELD = 60, 12, 96      -- a plot, the room between two, the ice between the rows

local state = { newName = "", count = "6", price = "", marks = true, problems = nil, map = nil, plan = nil }

--=====================================================================
-- PIECES
--=====================================================================

local function piece(parent, name, cf, size, colour, material, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Size, p.CFrame, p.Color, p.Material = size, cf, colour, material
	for k, v in pairs(props or {}) do p[k] = v end
	p.Parent = parent
	return p
end

local function tag(inst, name, attrs)
	for k, v in pairs(attrs or {}) do inst:SetAttribute(k, v) end
	CollectionService:AddTag(inst, name)
	return inst
end

local function freeName(parent, base)
	if not parent:FindFirstChild(base, true) then return base end
	local i = 2
	while parent:FindFirstChild(base .. i, true) do i = i + 1 end
	return base .. i
end

local GHOST = { CanCollide = false, CastShadow = false }

-- Each: (plot, its place on the floor, squared) -> what was made. Its front is the
-- way you look.
local MAKE = {}

function MAKE.dropper(plot, at)
	local m = Instance.new("Model")
	m.Name = freeName(plot, "Dropper")
	piece(m, "LegL", at * CFrame.new(-3, 3.5, 0), Vector3.new(0.7, 7, 1.4), STEEL, Enum.Material.Metal)
	piece(m, "LegR", at * CFrame.new(3, 3.5, 0), Vector3.new(0.7, 7, 1.4), STEEL, Enum.Material.Metal)
	piece(m, "Top", at * CFrame.new(0, 7.7, 0), Vector3.new(7, 1.4, 3), DARK, Enum.Material.Metal)
	tag(piece(m, "Chute", at * CFrame.new(0, 6.4, 0), Vector3.new(1.9, 1.2, 1.9), ICE, Enum.Material.Metal), "tycoon_dropper", { Value = 5, Every = 2 })
	m.Parent = plot
	return m
end

function MAKE.belt(plot, at)
	return tag(piece(plot, freeName(plot, "Belt"), at * CFrame.new(0, 1.75, 0), Vector3.new(4, 0.5, 12), DARK, Enum.Material.DiamondPlate), "tycoon_conveyor", { Speed = 8 })
end

function MAKE.upgrader(plot, at)
	local m = Instance.new("Model")
	m.Name = freeName(plot, "Upgrader")
	piece(m, "PostL", at * CFrame.new(-2.9, 2.7, 0), Vector3.new(0.8, 5.4, 1.4), STEEL, Enum.Material.Metal)
	piece(m, "PostR", at * CFrame.new(2.9, 2.7, 0), Vector3.new(0.8, 5.4, 1.4), STEEL, Enum.Material.Metal)
	piece(m, "Top", at * CFrame.new(0, 6, 0), Vector3.new(6.6, 1.2, 2), DARK, Enum.Material.Metal)
	tag(piece(m, "Field", at * CFrame.new(0, 3.6, 0), Vector3.new(4.8, 3.2, 0.9), CYAN, Enum.Material.Neon, { CanCollide = false, CastShadow = false, CanQuery = false, Transparency = 0.55 }),
		"tycoon_upgrader", { Times = 1.5 })
	m.Parent = plot
	return m
end

-- Machines: what goes through one comes out as something else, worth more.
local function machine(name, times, makes, colour)
	return function(plot, at)
		local m = MAKE.upgrader(plot, at)
		m.Name = freeName(plot, name)
		local field = m:FindFirstChild("Field")
		field.Color = colour
		field:SetAttribute("Times", times)
		field:SetAttribute("Makes", makes)
		return m
	end
end
MAKE.crusher = machine("Crusher", 1.5, "Cubes", CYAN)
MAKE.melter = machine("Melter", 2, "Water", Color3.fromRGB(96, 186, 240))
MAKE.sculptor = machine("Sculptor", 2.5, "Sculpture", Color3.fromRGB(236, 140, 220))

-- Where a load goes in: over the start of a belt.
function MAKE.hopper(plot, at)
	local m = Instance.new("Model")
	m.Name = freeName(plot, "Hopper")
	for i, d in ipairs({ { -2.6, -2.2 }, { 2.6, -2.2 }, { -2.6, 2.2 }, { 2.6, 2.2 } }) do
		piece(m, "Leg" .. i, at * CFrame.new(d[1], 2.5, d[2]), Vector3.new(0.6, 5, 0.6), STEEL, Enum.Material.Metal)
	end
	for i, d in ipairs({ { -2.4, 0, 0.5, 5.3 }, { 2.4, 0, 0.5, 5.3 }, { 0, -2.4, 4.3, 0.5 }, { 0, 2.4, 4.3, 0.5 } }) do
		piece(m, "Side" .. i, at * CFrame.new(d[1], 6.2, d[2]), Vector3.new(d[3], 2.6, d[4]), DARK, Enum.Material.Metal)
	end
	tag(piece(m, "Mouth", at * CFrame.new(0, 5.2, 0), Vector3.new(3.6, 0.6, 3.6), CYAN, Enum.Material.Metal), "tycoon_hopper", { Reach = 8 })
	m.Parent = plot
	return m
end

-- Where a drone brings its pieces.
function MAKE.drone(plot, at)
	local m = MAKE.dropper(plot, at)
	m.Name = freeName(plot, "Drone")
	local dock = m:FindFirstChild("Chute")
	dock:SetAttribute("Value", nil)
	dock:SetAttribute("Every", 4)
	dock:SetAttribute("Drone", "common")
	return m
end

local function sled(kind, long, colour, attrs)
	return function(plot, at)
		local m = Instance.new("Model")
		m.Name = freeName(plot, kind .. "Sled")
		piece(m, "Bed", at * CFrame.new(0, 0.9, 0), Vector3.new(3.4, 0.3, long), colour, kind == "Wood" and Enum.Material.WoodPlanks or Enum.Material.Metal)
		for i, x in ipairs({ -1.4, 1.4 }) do
			piece(m, "Runner" .. i, at * CFrame.new(x, 0.35, 0), Vector3.new(0.3, 0.7, long + 0.8), kind == "Wood" and WOOD or DARK, Enum.Material.Metal)
		end
		tag(m, "tycoon_perk", attrs)
		m:SetAttribute("Sled", kind)
		m.Parent = plot
		return m
	end
end
MAKE.wood = sled("Wood", 4.8, PLANK, { Carry = 6 })
MAKE.steel = sled("Steel", 5.6, STEEL, { Carry = 10, Melt = 0.7 })
MAKE.insulated = sled("Insulated", 6.2, SNOW, { Carry = 16, Melt = 0 })
MAKE.motor = sled("Motor", 7.4, RED, { Carry = 24, Melt = 0, Speed = 1.35 })

local function pick(name, colour, attrs)
	return function(plot, at)
		local m = Instance.new("Model")
		m.Name = freeName(plot, name)
		piece(m, "Bench", at * CFrame.new(0, 1.4, 0), Vector3.new(4.4, 2.8, 1.8), WOOD, Enum.Material.Wood)
		piece(m, "Handle", at * CFrame.new(0, 3, 0), Vector3.new(3.4, 0.3, 0.3), PLANK, Enum.Material.Wood)
		piece(m, "Head", at * CFrame.new(1.5, 3, 0), Vector3.new(0.4, 0.4, 2.2), colour, Enum.Material.Metal)
		tag(m, "tycoon_perk", attrs)
		m.Parent = plot
		return m
	end
end
MAKE.steelpick = pick("SteelPick", PALE, { Pick = 2, Power = 2 })
MAKE.strongpick = pick("ReinforcedPick", GOLD, { Pick = 3, Power = 4 })
MAKE.crystalpick = pick("CrystalPick", CYAN, { Pick = 4, Power = 8 })

function MAKE.collector(plot, at)
	return tag(piece(plot, freeName(plot, "Collector"), at * CFrame.new(0, 2.6, 0), Vector3.new(6, 5.2, 4), STEEL, Enum.Material.Metal), "tycoon_collector")
end

function MAKE.pad(plot, at)
	return tag(piece(plot, freeName(plot, "Pad"), at * CFrame.new(0, 0.1, 0), Vector3.new(5, 0.2, 5), GOLD, Enum.Material.Neon, GHOST), "tycoon_pad")
end

function MAKE.auto(plot, at)
	return tag(piece(plot, freeName(plot, "AutoCollector"), at * CFrame.new(0, 3, 0), Vector3.new(4, 6, 4), GOLD, Enum.Material.Metal), "tycoon_auto")
end

function MAKE.spawn(plot, at)
	return tag(piece(plot, freeName(plot, "Spawn"), at * CFrame.new(0, 0.1, 0), Vector3.new(5, 0.2, 5), CYAN, Enum.Material.Neon, { CanCollide = false, CastShadow = false, CanQuery = false, Transparency = 0.5 }), "tycoon_spawn")
end

function MAKE.sign(plot, at)
	return tag(piece(plot, freeName(plot, "Sign"), at * CFrame.new(0, 11, 0), Vector3.new(14, 4, 0.5), DARK, Enum.Material.Metal), "tycoon_sign", { Text = "%s'S TYCOON" })
end

local PIECES = {
	{ "hopper", "Hopper", "Where the owner's ice goes in. Stand it over the start of a belt." },
	{ "belt", "Belt", "Carries what is on it the way you are looking (players too). End it in the collector, or over the next belt." },
	{ "collector", "Collector", "The end of the line: what gets here is paid for." },
	{ "crusher", "Crusher", "Across a belt: ice cubes, worth 1.5 times as much." },
	{ "melter", "Melter", "Across a belt: bottled glacier water, worth twice as much." },
	{ "sculptor", "Sculptor", "Across a belt: ice sculptures, worth 2.5 times as much." },
	{ "drone", "Ice drone", "Over a belt: a drone flies out for ice and drops it here. Its Drone attribute is the kind of ice." },
	{ "wood", "Wooden sled", "Its owner hauls 6 pieces at once." },
	{ "steel", "Steel sled", "Its owner hauls 10, and they melt slower." },
	{ "insulated", "Insulated sled", "Its owner hauls 16, and nothing on it melts." },
	{ "motor", "Motor sled", "Its owner hauls 24, a third faster, and nothing melts." },
	{ "steelpick", "Steel pick", "Breaks deep frost ice too, in half the blows." },
	{ "strongpick", "Reinforced pick", "Breaks volcanic and cosmic ice too, in a quarter of the blows." },
	{ "crystalpick", "Crystal pick", "Breaks all of it, in an eighth of the blows." },
	{ "dropper", "Dropper", "Makes a block every so often out of nothing. Stand it over a belt." },
	{ "upgrader", "Upgrader", "Across a belt: what goes through is worth more, and looks the same." },
	{ "pad", "Collect pad", "With one, money waits at the collector until its owner steps on this. With none it is paid straight away." },
	{ "auto", "Auto collector", "While it is there the money comes by itself. Make a button for it." },
	{ "spawn", "Spawn", "Where the owner comes in, facing the way you look." },
	{ "sign", "Sign", "The owner's name." },
}

local function button(plot, cf, buys, price, after, label)
	local b = piece(plot, freeName(plot, "Button_" .. buys), cf, Vector3.new(3.6, 0.2, 3.6), RED, Enum.Material.Neon, GHOST)
	return tag(b, "tycoon_button", { Buys = buys, Price = price, After = after, Label = label })
end

-- OUT ON THE MAP: something to mine. Its shards are what goes as it is mined. How they look
-- is the kind's own (Ice.TIERS); this is its name on a button, and in the Explorer, and the
-- rock it stands on.
local STONE = { Color3.fromRGB(70, 96, 120), Enum.Material.Slate }
local KINDS = {
	common = { "Glacier ice", "Ice", { SNOW, Enum.Material.Snow } },
	blue = { "Lake ice", "Lake", { SNOW, Enum.Material.Snow } },
	uncommon = { "Deep frost", "Frost" },
	amber = { "Amber ice", "Amber", { Color3.fromRGB(86, 66, 48), Enum.Material.Ground } },
	rare = { "Permafrost", "Ember", { Color3.fromRGB(40, 36, 40), Enum.Material.Basalt } },
	gold = { "Gold-veined", "Gold" },
	mythic = { "Cosmic ice", "Star", { Color3.fromRGB(38, 30, 60), Enum.Material.Slate } },
	aurora = { "Aurora crystal", "Aurora" },
	black = { "Black ice", "Black", { Color3.fromRGB(24, 24, 30), Enum.Material.Basalt } },
	tide = { "Tide glass", "Tide" },
	ancient = { "Ancient ice", "Ancient", { Color3.fromRGB(150, 130, 96), Enum.Material.Sandstone } },
	storm = { "Thunder ice", "Storm", { Color3.fromRGB(40, 40, 52), Enum.Material.Basalt } },
	zero = { "Absolute zero", "Zero", { SNOW, Enum.Material.Snow } },
}
local function outcrop(map, at, tier)
	local kind, look = KINDS[tier], Ice.Of(tier)
	local rock, colour = kind[3] or STONE, Color3.fromRGB(look.colour[1], look.colour[2], look.colour[3])
	local m = Instance.new("Model")
	m.Name = freeName(map, kind[2])
	piece(m, "Rock", at * CFrame.new(0, 1.1, 0), Vector3.new(4.4, 2.6, 4.4), rock[1], rock[2])
	local chunks = tier == "mythic" and 4 or 6
	for k = 1, chunks do
		-- (The last to go stands in the middle; the rest lean out round it.)
		local turn = CFrame.Angles(0, k * 2.4, 0)
		local out, high, wide, lean = 2.2, 4 + (k % 3) * 0.6, 1.8, 0.35
		if k == 1 then out, high, wide, lean = 0, 7.2, 2.2, 0.05 end
		piece(m, "Shard" .. k, at * turn * CFrame.new(0, high * 0.42, out) * CFrame.Angles(lean, 0, 0), Vector3.new(wide, high, wide * 0.85), colour, Enum.Material[look.material],
			{ CanCollide = false, CastShadow = false, Transparency = look.material == "ForceField" and 0 or 0.08 })
	end
	tag(m, "tycoon_ice", { Tier = tier, Chunks = chunks, Regrow = tier == "mythic" and 12 or 7 })
	m.Parent = map
	return m
end

local OTHERS = {
	{ "cold", "Colder place", "Ice melts half as fast in it. Size it, and write its name in Label. With an Area (cave, say) it is a place to find." },
	{ "hot", "Hotter place", "Ice melts half as fast again in it." },
	{ "gate", "Gate", "Shut until you have been reborn as often as its Rebirths says. Stand it across the way in." },
	{ "post", "Outpost", "A board with a price: whoever builds it sells their ice there and can travel to it. Its Area is the place it is in." },
	{ "relic", "Relic", "Something to find, once a player: 5% more on everything they sell. Hide it well." },
}
-- Every kind of ice there is, then the rest: { what, its name, a word on it }.
local function places()
	local out = {}
	for i, tier in ipairs(Ice.ORDER) do
		local t = Ice.TIERS[tier]
		out[i] = { tier, KINDS[tier][1], ("%s a piece, gone in %d seconds. %s breaks it.%s"):format(Rules.Money(t.value), t.melt,
			t.pick == 1 and "Any pick" or t.pick == #Ice.PICKS and "Only the " .. string.lower(Ice.PICKS[t.pick]) or "The " .. string.lower(Ice.PICKS[t.pick]) .. " or better", tier == "mythic" and " Only there while a blizzard blows (Blizzard false: always)." or "") }
	end
	for _, p in ipairs(OTHERS) do table.insert(out, p) end
	return out
end

-- A gate, an outpost, a relic: the plainest there can be, to build over.
local WAYS = {}
function WAYS.gate(map, at)
	return tag(piece(map, freeName(map, "Gate"), at * CFrame.new(0, 8, 0), Vector3.new(16, 16, 1), CYAN, Enum.Material.ForceField, { CastShadow = false }), "tycoon_gate", { Rebirths = 1, Label = "NEW PLACE" })
end
function WAYS.post(map, at)
	local m = Instance.new("Model")
	m.Name = freeName(map, "Outpost")
	piece(m, "Pad", at * CFrame.new(0, 0.15, 0), Vector3.new(6, 0.3, 6), RED, Enum.Material.Neon)
	piece(m, "Pole", at * CFrame.new(0, 6, 4), Vector3.new(0.5, 12, 0.5), STEEL, Enum.Material.Metal)
	piece(m, "Flag", at * CFrame.new(2.2, 10.5, 4), Vector3.new(4, 2.4, 0.2), RED, Enum.Material.Fabric, GHOST)
	tag(m, "tycoon_post", { Area = m.Name, Label = "OUTPOST", Price = 2500 })
	m.Parent = map
	return m
end
function WAYS.relic(map, at)
	-- (The first number nobody has.)
	local taken, n = {}, 1
	for _, inst in ipairs(CollectionService:GetTagged("tycoon_relic")) do
		if inst:IsDescendantOf(map) then taken[Read.Relic(inst).number] = true end
	end
	while taken[n] do n = n + 1 end
	local m = Instance.new("Model")
	m.Name = freeName(map, "Relic")
	piece(m, "Stone", at * CFrame.new(0, 0.5, 0), Vector3.new(2.4, 1, 2.4), STONE[1], STONE[2])
	piece(m, "Find", at * CFrame.new(0, 2, 0) * CFrame.Angles(0.5, 0.6, 0), Vector3.new(1.3, 1.3, 1.3), Color3.fromRGB(255, 206, 84), Enum.Material.Neon, GHOST)
	tag(m, "tycoon_relic", { Number = n, Label = "SOMETHING OLD" })
	m.Parent = map
	return m
end

local function place(map, at, kind)
	if KINDS[kind] then return outcrop(map, at, kind) end
	if WAYS[kind] then return WAYS[kind](map, at) end
	local cold = kind == "cold"
	return tag(piece(map, freeName(map, cold and "Zone_Cold" or "Zone_Hot"), at * CFrame.new(0, 12, 0), Vector3.new(60, 26, 60), cold and CYAN or RED, Enum.Material.ForceField,
		{ CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Transparency = 1 }), "tycoon_zone", { Melt = cold and 0.5 or 1.5, Label = cold and "COLD PLACE" or "HOT PLACE" })
end

-- A PLOT THAT PLAYS: `at` is its middle on the floor, its front the side the ice is on.
local function starter(map, at, n)
	local plot = Instance.new("Model")
	plot.Name = "Plot" .. n
	plot.Parent = map
	tag(plot, "tycoon_plot", { Order = n })
	local turn = CFrame.Angles(0, math.pi, 0)
	piece(plot, "Ground", at * CFrame.new(0, -0.5, 0), Vector3.new(WIDE, 1, WIDE), GROUND, Enum.Material.Concrete)
	MAKE.spawn(plot, at * CFrame.new(0, 0, -24) * turn)
	MAKE.sign(plot, at * CFrame.new(0, 0, -29))
	for i, x in ipairs({ -7.5, 7.5 }) do
		piece(plot, "SignPost" .. i, at * CFrame.new(x, 6.5, -29), Vector3.new(1, 13, 1), STEEL, Enum.Material.Metal)
	end
	-- (In at the front, where they come from with it; the machines on the way; paid at the back.)
	local belt = MAKE.belt(plot, at * CFrame.new(16, 0, -1) * turn)
	belt.Size = Vector3.new(4, 0.5, 46)
	MAKE.hopper(plot, at * CFrame.new(16, 0, -20) * turn)
	MAKE.collector(plot, at * CFrame.new(16, 0, 23.5) * turn)
	local first = {
		{ "wood", CFrame.new(-10, 0, -20), CFrame.new(-10, 0.1, -13.5), 40, nil, "Wooden Sled" },
		{ "crusher", CFrame.new(16, 0, -6), CFrame.new(9, 0.1, -6), 110, "WoodSled", "Crusher x1.5" },
		{ "steelpick", CFrame.new(-22, 0, 0) * CFrame.Angles(0, math.pi / 2, 0), CFrame.new(-17, 0.1, 0), 260, "Crusher", "Steel Pick" },
		{ "drone", CFrame.new(16, 0, 0), CFrame.new(9, 0.1, 0), 700, "SteelPick", "Ice Drone" },
		{ "steel", CFrame.new(-17, 0, -20), CFrame.new(-17, 0.1, -13.5), 1500, "Drone", "Steel Sled" },
		{ "melter", CFrame.new(16, 0, 8), CFrame.new(9, 0.1, 8), 4000, "SteelSled", "Melter x2" },
	}
	for _, f in ipairs(first) do
		local made = MAKE[f[1]](plot, at * f[2] * turn)
		button(plot, at * f[3], made.Name, f[4], f[5], f[6])
	end
	return plot
end

--=====================================================================
-- THE MAP AND ITS PLOTS
--=====================================================================

local function plotsOf(map)
	local out = {}
	for _, inst in ipairs(CollectionService:GetTagged("tycoon_plot")) do
		if inst:IsDescendantOf(map) then table.insert(out, inst) end
	end
	table.sort(out, function(a, b)
		local x, y = tonumber(a:GetAttribute("Order")) or 1e9, tonumber(b:GetAttribute("Order")) or 1e9
		if x ~= y then return x < y end
		return a.Name < b.Name
	end)
	return out
end

local function within(plots, inst)
	for _, plot in ipairs(plots) do
		if inst == plot or inst:IsDescendantOf(plot) then return plot end
	end
	return nil
end

local function looking(map)
	local cam = workspace.CurrentCamera
	if not cam then return nil end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { map, workspace.Terrain }
	return workspace:Raycast(cam.CFrame.Position, cam.CFrame.LookVector * 800, params), cam
end

-- The plot worked on: what is selected is in it; or it is looked at; or the last one was.
local function thisPlot(map, plots)
	for _, inst in ipairs(Selection:Get()) do
		local plot = within(plots, inst)
		if plot then state.plot = plot return plot end
	end
	if state.plot and state.plot:IsDescendantOf(map) then return state.plot end
	local hit = looking(map)
	state.plot = hit and within(plots, hit.Instance) or plots[1]
	return state.plot
end

local function openMap(ctx)
	local map = Maps.Current()
	if not map then ctx.setStatus("Open a map first (or make one)", true) end
	return map
end

local function record(ctx, what, fn)
	local ok, why = History.Record("Glacier: " .. what, fn)
	if not ok then ctx.setStatus("Could not: " .. tostring(why), true) end
	state.problems, state.plan = nil, nil
	return ok
end

local function newMap(ctx)
	local name = string.match(state.newName or "", "^%s*(.-)%s*$")
	if name == "" then
		ctx.setStatus("Type the map's name first", true)
		return
	end
	if not string.find(name, "^TY_") then name = "TY_" .. name end
	local count = math.max(1, math.min(math.floor(tonumber(state.count) or 6), 20))
	local ok, why = Maps.New(name, ctx.pack and ctx.pack:FindFirstChild("Maps"))
	if not ok then
		ctx.setStatus("Could not: " .. tostring(why), true)
		return
	end
	local map = Maps.Current()
	if not map then return end
	record(ctx, "a new tycoon map", function()
		-- (What every new map comes with: this has its own.)
		for _, name in ipairs({ "Floor", "Spawn" }) do
			local plain = map:FindFirstChild(name)
			if plain then plain.Parent = nil end
		end
		local row = math.ceil(count / 2)
		local long = row * (WIDE + APART) + 40
		local deep = FIELD + 2 * WIDE + 60
		piece(map, "Snowfield", CFrame.new(0, -1.5, 0), Vector3.new(long, 2, deep), SNOW, Enum.Material.Snow)
		for n = 1, count do
			local side = n <= row and -1 or 1
			local i = side < 0 and n or n - row
			local x = (i - (row + 1) / 2) * (WIDE + APART)
			-- (Its front, the way a part looks, to the ice.)
			local at = CFrame.new(x, 0, side * (FIELD + WIDE) / 2)
			if side < 0 then at = at * CFrame.Angles(0, math.pi, 0) end
			starter(map, at, n)
			-- Its own ice outside the gate.
			for _, off in ipairs({ { -16, -44 }, { 14, -46 }, { -4, -54 } }) do outcrop(map, at * CFrame.new(off[1], -0.5, off[2]), "common") end
		end
		-- The better kinds along the middle, for everybody.
		for i = 1, row * 2 do
			outcrop(map, CFrame.new((i - row - 0.5) * (WIDE + APART) / 2, -0.5, 0), ({ "uncommon", "rare", "uncommon", "mythic" })[(i - 1) % 4 + 1])
		end
		for i = 1, 4 do
			local p = piece(map, "Spawn_Any" .. i, CFrame.new((i - 2.5) * 10, -0.35, 9), Vector3.new(4, 0.3, 4), CYAN, Enum.Material.SmoothPlastic,
				{ Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false })
			CollectionService:AddTag(p, "spawn_any")
		end
		local under = piece(map, "DeathBarrier", CFrame.new(0, -40, 0), Vector3.new(2048, 8, 2048), RED, Enum.Material.SmoothPlastic,
			{ Transparency = 1, CanCollide = false, CanQuery = false, CastShadow = false })
		tag(under, "DeathBarrier", { BarrierFor = "all", BarrierCause = "fell out of the world" })
	end)
	state.plot = nil
	ctx.setStatus(("%s is open, with %d plots and ice to mine: it plays as it is. Build one plot up, then put it in place of the others"):format(name, count))
	ctx.rebuild()
end

-- Square with the plot, the nearest way to how you look.
local function squared(plot, position, look)
	local spawn = Read.Tagged(plot, "tycoon_spawn")[1]
	local rot = spawn and spawn:IsA("BasePart") and spawn.CFrame.Rotation or CFrame.new()
	local best, most = rot, -math.huge
	for i = 0, 3 do
		local r = rot * CFrame.Angles(0, i * math.pi / 2, 0)
		local d = r.LookVector:Dot(look)
		if d > most then best, most = r, d end
	end
	return CFrame.new(position) * best
end

-- On the map, square with the world: ice, a colder place, a hotter one.
local function placeHere(ctx, map, kind, name)
	local hit = looking(map)
	if not hit then
		ctx.setStatus("Look at the ground where it goes", true)
		return
	end
	local made
	if record(ctx, "put down " .. string.lower(name), function() made = place(map, CFrame.new(hit.Position), kind) end) and made then
		Selection:Set({ made })
		ctx.setStatus(made.Name .. " is down. Ctrl+Z takes it back")
	end
	ctx.rebuild()
end

local OVER = { dropper = true, upgrader = true, hopper = true, drone = true, crusher = true, melter = true, sculptor = true }     -- (they stand over a belt)

local function putDown(ctx, map, plot, kind, name)
	local hit, cam = looking(map)
	if not hit then
		ctx.setStatus("Look at the floor where it goes", true)
		return
	end
	local at = hit.Position
	-- (Looked at a belt: over the middle of it, standing on what it stands on.)
	local on = hit.Instance
	local look = cam.CFrame.LookVector
	if on:IsA("BasePart") and CollectionService:HasTag(on, "tycoon_conveyor") and OVER[kind] then
		local p = on.CFrame:PointToObjectSpace(at)
		at = (on.CFrame * CFrame.new(0, 0, p.Z)).Position - UP * 1.75
		look = on.CFrame.LookVector
	end
	local made
	if record(ctx, "put down a " .. string.lower(name), function() made = MAKE[kind](plot, squared(plot, at, look)) end) and made then
		Selection:Set({ made })
		ctx.setStatus(made.Name .. " is down in " .. plot.Name .. ". Ctrl+Z takes it back")
	end
	ctx.rebuild()
end

--=====================================================================
-- BUTTONS
--=====================================================================

-- What a new one would cost and come after: a bit more than the dearest.
local function nextUp(plot)
	local last = nil
	for _, b in ipairs(Read.Buttons(plot)) do
		if #b.buys > 0 then last = b end
	end
	if not last then return 0, nil end
	local price = last.price <= 0 and 50 or last.price * 1.8
	local round = 10 ^ math.max(math.floor(math.log(price) / math.log(10)) - 1, 0) * 5
	return math.max(math.floor(price / round + 0.5) * round, 1), last.buys[1]
end

local function buttonFor(ctx, plot)
	local picked = {}
	for _, inst in ipairs(Selection:Get()) do
		-- (A part of a model in the plot: the model.)
		while inst.Parent and inst.Parent ~= plot and inst:IsDescendantOf(plot) do inst = inst.Parent end
		if inst.Parent == plot and not CollectionService:HasTag(inst, "tycoon_button") and not table.find(picked, inst) then table.insert(picked, inst) end
	end
	if #picked == 0 then
		ctx.setStatus("Select what it buys first: a model or parts in " .. plot.Name, true)
		return
	end
	local price, after = nextUp(plot)
	price = tonumber(state.price) or price
	local made, thing
	local ok = record(ctx, "a button", function()
		thing = picked[1]
		if #picked > 1 then
			-- (Several things: one, from now on.)
			thing = Instance.new("Model")
			thing.Name = freeName(plot, "Bought")
			thing.Parent = plot
			for _, inst in ipairs(picked) do inst.Parent = thing end
		else
			-- (Nothing else in the plot may be called the same: it would come up as well.)
			local same = 0
			for _, d in ipairs(plot:GetDescendants()) do if d.Name == thing.Name then same = same + 1 end end
			if same > 1 or string.find(thing.Name, "[,;]") then thing.Name = freeName(plot, (string.gsub(thing.Name, "[,;]", ""))) end
		end
		-- In front of it (the side the owner comes from), on the plot's floor.
		local box = Read.Box(thing)
		local at = Vector3.new(box.at.x, box.at.y, box.at.z)
		local spawn = Read.Tagged(plot, "tycoon_spawn")[1]
		local from = spawn and spawn:GetPivot().Position or at + Vector3.new(0, 0, 1)
		local to = Vector3.new(from.X - at.X, 0, from.Z - at.Z)
		if math.abs(to.X) > math.abs(to.Z) then to = Vector3.new(to.X > 0 and 1 or -1, 0, 0) else to = Vector3.new(0, 0, to.Z > 0 and 1 or -1) end
		local size = thing:IsA("Model") and thing:GetExtentsSize() or thing.Size
		local out = (math.abs(to.X) > 0 and size.X or size.Z) / 2 + 3
		local floor = spawn and spawn:GetPivot().Position.Y or at.Y - size.Y / 2
		local p = at + to * out
		made = button(plot, squared(plot, Vector3.new(p.X, floor, p.Z), to), thing.Name, math.max(math.floor(price), 0), after)
	end)
	if ok and made then
		state.price = ""
		Selection:Set({ made })
		ctx.setStatus(("%s is bought from now on, for %s%s. Move the button where you like"):format(thing.Name, Rules.Money(price), after and ", after " .. after or ""))
	end
	ctx.rebuild()
end

--=====================================================================
-- COPIES
--=====================================================================

local function anchorOf(plot)
	local s = Read.Tagged(plot, "tycoon_spawn")[1]
	return s and s:GetPivot() or nil
end

local function copyHere(ctx, map, plot)
	local hit, cam = looking(map)
	local mine = anchorOf(plot)
	if not (hit and mine) then
		ctx.setStatus(mine and "Look at the floor where it goes" or plot.Name .. " has no spawn: put one down first", true)
		return
	end
	local new
	local ok = record(ctx, "copy a plot", function()
		local box = Read.Box(plot)
		local back = cam.CFrame.LookVector
		-- (Its front to you: the way its owner looks is the way you do.)
		local facing = squared(plot, Vector3.new(0, 0, 0), back).Rotation
		local shift = mine:PointToObjectSpace(Vector3.new(box.at.x, mine.Position.Y, box.at.z))
		-- (On the same ground as the one it is of: at its height. Elsewhere: a step up.)
		local high = mine.Position.Y - 0.1
		if math.abs(high - hit.Position.Y) > 2 then high = hit.Position.Y + 0.5 end
		local place = CFrame.new(hit.Position.X, high + 0.1, hit.Position.Z) * facing * CFrame.new(shift * -1)
		new = plot:Clone()
		new:PivotTo(place * mine:Inverse() * plot:GetPivot())
		local n = #plotsOf(map) + 1
		new.Name = freeName(map, "Plot" .. n)
		new:SetAttribute("Order", n)
		new.Parent = map
	end)
	if ok and new then
		Selection:Set({ new })
		ctx.setStatus(new.Name .. " is down. Ctrl+Z takes it back")
	end
	ctx.rebuild()
end

-- This one in place of every other, each where it stood and turned as it was.
local function copyOver(ctx, map, plot, plots)
	local mine = anchorOf(plot)
	local n, missed = 0, {}
	if not mine then
		ctx.setStatus(plot.Name .. " has no spawn to line the others up by", true)
		return
	end
	local ok = record(ctx, "one plot over the others", function()
		for _, other in ipairs(plots) do
			if other ~= plot then
				local theirs = anchorOf(other)
				if theirs then
					local new = plot:Clone()
					new:PivotTo(theirs * mine:Inverse() * plot:GetPivot())
					new.Name = other.Name
					new:SetAttribute("Order", other:GetAttribute("Order"))
					new.Parent = other.Parent
					other.Parent = nil
					n = n + 1
				else
					table.insert(missed, other.Name)
				end
			end
		end
	end)
	if ok then
		ctx.setStatus(("%d plots are now as %s is%s. Ctrl+Z puts them back"):format(n, plot.Name, #missed > 0 and " (not " .. table.concat(missed, ", ") .. ": no spawn)" or ""), #missed > 0)
	end
	ctx.rebuild()
end

--=====================================================================
-- CHECK
--=====================================================================

-- Is it there with those things bought?
local function upWith(plot, things, have)
	local home = {}
	for name, list in pairs(things) do for _, inst in ipairs(list) do home[inst] = name end end
	return function(inst)
		local p = inst
		while p and p ~= plot do
			if home[p] and not have[home[p]] then return false end
			p = p.Parent
		end
		return true
	end
end

local function checkPlot(plot, say, ice)
	local buttons = Read.Buttons(plot)
	local things = Read.Things(plot, buttons)
	local set = {}
	for name, list in pairs(things) do
		set[name] = true
		if #list > 1 then say(("%s: %d things are called %s: they all come up together"):format(plot.Name, #list, name), list, false) end
	end
	for _, w in ipairs(Rules.Wrong(buttons, set)) do say(plot.Name .. ": " .. w[1], w[2] and { w[2].inst } or nil) end
	for _, need in ipairs({ { "tycoon_spawn", "nowhere for its owner to come in: put a Spawn down" },
		{ "tycoon_collector", "no collector: nothing is ever paid for" }, { "tycoon_button", "no buttons: there is nothing to buy" } }) do
		if #Read.Tagged(plot, need[1]) == 0 then say(plot.Name .. ": " .. need[2]) end
	end
	local hoppers = Read.Hoppers(plot)
	if #hoppers == 0 then
		if #ice.nodes > 0 then
			say(plot.Name .. ": no hopper: its owner cannot sell the ice they mine")
		elseif #Read.Tagged(plot, "tycoon_dropper") == 0 then
			say(plot.Name .. ": no hopper and no dropper: nothing is ever made")
		end
	end
	-- With all of it bought: where does each dropper's go?
	for _, l in ipairs(Read.Lines(plot)) do
		if l.way.ends ~= "paid" then
			local last = l.way.last and l.way.last.inst
			say(("%s: what %s drops %s"):format(plot.Name, l.inst.Parent == plot and l.inst.Name or l.inst.Parent.Name,
				l.way.ends == "round" and "goes round and round" or last and "falls off the end of " .. last.Name .. ": run it into the collector, or over another belt" or "lands on no belt"),
				last and { l.inst, last } or { l.inst })
		end
	end
	-- What is tipped in, with nothing bought and with everything.
	for _, only in ipairs({ upWith(plot, things, {}), function() return true end }) do
		for _, h in ipairs(Read.Hoppers(plot, only)) do
			if h.way.ends ~= "paid" then
				local last = h.way.last and h.way.last.inst
				say(("%s: what goes into %s %s"):format(plot.Name, h.inst.Parent == plot and h.inst.Name or h.inst.Parent.Name, last and "falls off the end of " .. last.Name .. ": run it into the collector" or "lands on no belt: stand it over the start of one"),
					last and { h.inst, last } or { h.inst })
				break
			end
		end
	end
	for _, l in ipairs(Read.Lines(plot)) do
		if l.tier then
			local any = false
			for _, n in ipairs(ice.nodes) do any = any or n.node.tier == l.tier end
			if not any then say(("%s: %s's drone goes for %s ice, and there is none on the map"):format(plot.Name, l.inst.Parent == plot and l.inst.Name or l.inst.Parent.Name, l.tier), { l.inst }, false) end
		end
	end
	local function earns(have)
		local only = upWith(plot, things, have)
		return Read.Income(Read.Lines(plot, only)) + (Read.ByHand(plot, only, ice))
	end
	local order, left = Rules.Play(buttons, earns)
	if #left > 0 and #Rules.Wrong(buttons, set) == 0 then
		say(("%s: nobody ever has the money for %s: put ice on the map and a hopper on the plot, or let the first button be free and buy a dropper that pays"):format(plot.Name, left[1].label), { left[1].inst })
	end
	local plan, have = {}, {}
	for _, o in ipairs(order) do
		for _, name in ipairs(o.button.buys) do have[name] = true end
		table.insert(plan, { inst = o.button.inst, text = ("%d:%02d   %s   %s, then %s a second"):format(math.floor(o.at / 60), math.floor(o.at % 60), o.button.label, Rules.Money(o.button.price), Rules.Rate(earns(have))) })
	end
	return plan, Read.Perks(plot).pick
end

local function check(map)
	local out, plan = {}, nil
	local function say(text, parts, isBad) table.insert(out, { text = text, parts = parts or {}, bad = isBad ~= false }) end
	local plots = plotsOf(map)
	local ice = Read.Ice(map)
	for _, n in ipairs(ice.nodes) do
		local shard = string.sub(n.inst.Name, 1, 5) == "Shard"
		for _, d in ipairs(n.inst:GetDescendants()) do shard = shard or string.sub(d.Name, 1, 5) == "Shard" end
		if not shard then say(n.inst.Name .. ": no part of it is called Shard, so it looks the same mined or not", { n.inst }, false) end
		if within(plots, n.inst) then say(n.inst.Name .. " is inside a plot: ice belongs out on the map", { n.inst }) end
	end
	if #ice.nodes == 0 then say("No ice on the map: there is nothing to mine (Ice and places)", nil, false) end
	local hardest, soft = 1, {}
	for _, n in ipairs(ice.nodes) do hardest = math.max(hardest, Ice.Of(n.node.tier).pick) end
	for _, plot in ipairs(plots) do
		if #plot:GetDescendants() == 0 then
			say(plot.Name .. " is empty", { plot })
		else
			local p, pick = checkPlot(plot, say, ice)
			if pick < hardest then table.insert(soft, plot.Name) end
			if plot == state.plot then plan = p end
			local above = within(plots, plot.Parent)
			if above then say(plot.Name .. " is inside " .. above.Name, { plot }) end
		end
	end
	if #plots == 0 then say("No plots yet") end
	-- What there is to find: a number each, and a place behind every gate that knows it.
	local numbers, areas = {}, {}
	for _, inst in ipairs(Read.Tagged(map, "tycoon_relic")) do
		local n = Read.Relic(inst).number
		if n < 1 then say(inst.Name .. ": a relic with no Number (1, 2, 3...): nobody can pick it up", { inst })
		elseif numbers[n] then say(("%s and %s are both relic %d: whoever has one has the other"):format(numbers[n].Name, inst.Name, n), { numbers[n], inst }) end
		numbers[n] = numbers[n] or inst
	end
	for _, z in ipairs(ice.zones) do if z.area then areas[z.area] = z end end
	for _, inst in ipairs(Read.Tagged(map, "tycoon_gate")) do
		local g = Read.Gate(inst)
		local z = g.area and areas[g.area]
		if g.area and not z then say(("%s: it is the gate of %s, and no zone has that Area"):format(inst.Name, g.area), { inst }, false)
		elseif z and z.times < g.times then say(("%s: it opens after %d rebirths, and the ice behind it can be mined after %d: give %s the same Rebirths"):format(inst.Name, g.times, z.times, z.inst.Name), { inst, z.inst }, false) end
	end
	if #soft > 0 then
		say(("%s: no %s to buy, so not all of the ice on the map can be broken"):format(#soft == #plots and "Every plot" or table.concat(soft, ", "), string.lower(Ice.PICKS[hardest])), nil, false)
	end
	local any = false
	for _, p in ipairs(CollectionService:GetTagged("spawn_any")) do any = any or p:IsDescendantOf(map) end
	if not any then say("No spawn_any: with every plot taken, whoever joins has nowhere to stand (Tag tab: Spawn, anyone)", nil, false) end
	return out, plan
end

--=====================================================================
-- MARKERS
--=====================================================================
-- Not saved, not played (Archivable off); made again as you move things.

local marks = { folder = nil, conn = nil, since = 0, key = nil }

local function board(parent, on, text, colour, size, up)
	local b = Instance.new("BillboardGui")
	b.Adornee, b.Size, b.AlwaysOnTop, b.MaxDistance = on, UDim2.fromOffset(240, 20), true, size > 12 and 700 or 140
	b.StudsOffsetWorldSpace = UP * up
	local t = Instance.new("TextLabel")
	t.Size, t.BackgroundTransparency, t.Font, t.TextSize, t.TextStrokeTransparency = UDim2.fromScale(1, 1), 1, Enum.Font.GothamBold, size, 0.3
	t.Text, t.TextColor3 = text, colour
	t.Parent = b
	b.Parent = parent
end

local function drawMarks()
	local map = Maps and Maps.Current()
	if marks.folder then marks.folder:Destroy() end
	marks.folder = nil
	if not map then return end
	local f = Instance.new("Folder")
	f.Name = "GlacierTycoonMarkers"
	f.Archivable = false
	for _, plot in ipairs(plotsOf(map)) do
		if plot:IsA("Model") and #plot:GetDescendants() > 0 then
			local mine = plot == state.plot
			local sel = Instance.new("SelectionBox")
			sel.Adornee, sel.LineThickness, sel.Color3, sel.Transparency = plot, 0.08, mine and GREEN or ICE, mine and 0 or 0.6
			sel.Parent = f
			board(f, plot, plot.Name .. (mine and "  (this one)" or ""), mine and GREEN or ICE, 15, 6)
			if mine then
				for _, b in ipairs(Read.Buttons(plot)) do
					board(f, b.inst, b.label .. "  " .. Rules.Money(b.price), GOLD, 11, 2)
				end
				-- The way of the blocks, with everything bought.
				for _, l in ipairs(Read.Lines(plot)) do
					local pts = l.way.points
					for i = 2, #pts do
						local a, b = Vector3.new(pts[i - 1].at.x, pts[i - 1].at.y, pts[i - 1].at.z), Vector3.new(pts[i].at.x, pts[i].at.y, pts[i].at.z)
						if (b - a).Magnitude > 0.05 then
							local line = Instance.new("LineHandleAdornment")
							line.Adornee = workspace.Terrain
							line.CFrame = CFrame.lookAt(a, b, math.abs((b - a).Unit.Y) > 0.99 and Vector3.new(1, 0, 0) or UP)
							line.Length, line.Thickness, line.AlwaysOnTop, line.ZIndex = (b - a).Magnitude, 4, true, 2
							line.Color3 = l.way.ends == "paid" and GREEN or RED
							line.Parent = f
						end
					end
				end
			end
		end
	end
	f.Parent = workspace
	marks.folder = f
end

local function showMarks(on)
	if on then
		if not marks.conn then
			marks.conn = RunService.Heartbeat:Connect(function(dt)
				marks.since = marks.since + dt
				if marks.since >= 1 then
					marks.since = 0
					local ok, err = pcall(drawMarks)
					if not ok then warn("[Tycoon Dev Tools] markers: " .. tostring(err)) end
				end
			end)
		end
		pcall(drawMarks)
	else
		if marks.conn then marks.conn:Disconnect() end
		marks.conn = nil
		if marks.folder then pcall(function() marks.folder:Destroy() end) end
		marks.folder = nil
	end
end

-- Leaving the Hooks tab (or Dev Tools closing): the markers come down.
function Tab.Leave()
	showMarks(false)
end

--=====================================================================
-- THE TAB
--=====================================================================

-- The pack's own rules: a copy, as this is one.
local kit = { from = nil, copy = nil }
local function rules(pack)
	local systems = pack and pack:FindFirstChild("Systems")
	local source = systems and systems:FindFirstChild("Tycoon")
	if not source then return false end
	if kit.from ~= source then
		kit.from, kit.copy = source, source:Clone()
		Rules, Read, Ice = require(kit.copy.Rules), require(kit.copy.Read), require(kit.copy.Ice)
	end
	return true
end

local function setAttr(ctx, inst, key, value)
	record(ctx, "set " .. key, function() inst:SetAttribute(key, value) end)
end

local function onTyped(box, fn)
	box.FocusLost:Connect(function() fn(string.match(box.Text, "^%s*(.-)%s*$")) end)
end

function Tab.Render(body, ctx)
	UI, History, Maps = ctx.UI, ctx.History, ctx.Maps
	if not rules(ctx.pack) then
		UI.Label(body, "This pack's Systems > Tycoon is missing: install the pack again.", { small = true, color = "ErrorText" })
		return
	end
	local map = Maps.Current()
	if map ~= state.map then state.map, state.problems, state.plan, state.plot = map, nil, nil, nil end
	showMarks(state.marks and map ~= nil)

	local new = UI.Section(body, "New tycoon map", map ~= nil)
	local r = UI.Row(new)
	local box = UI.TextBox(r, "Its name", UDim.new(1, -210))
	box.Text = state.newName
	onTyped(box, function(text) state.newName = text end)
	local count = UI.TextBox(r, "6", UDim.new(0, 50))
	count.Text = state.count
	onTyped(count, function(text) state.count = text end)
	UI.Label(r, "plots", { width = UDim.new(0, 40), dim = true })
	UI.Button(r, "Make it", function()
		state.newName, state.count = string.match(box.Text, "^%s*(.-)%s*$"), count.Text
		newMap(ctx)
	end, { width = 90, kind = "go" })
	if not map then
		UI.Label(body, "Open a map (Maps tab), or make one here: it comes with plots and ice that already play.", { small = true, dim = true })
		return
	end

	local plots = plotsOf(map)
	local plot = #plots > 0 and thisPlot(map, plots) or nil
	local sec = UI.Section(body, map.Name .. ": " .. #plots .. (#plots == 1 and " plot" or " plots"))
	local rm = UI.Row(sec)
	UI.Button(rm, "Check the plots", function()
		if not openMap(ctx) then return end
		state.problems, state.plan = check(map)
		local bad = 0
		for _, p in ipairs(state.problems) do if p.bad then bad = bad + 1 end end
		ctx.setStatus(bad == 0 and "Nothing wrong found" or (bad .. " thing" .. (bad == 1 and "" or "s") .. " to look at"), bad > 0)
		ctx.rebuild()
	end, { width = 130, kind = "go" })
	UI.Button(rm, state.marks and "Markers: on" or "Markers: off", function()
		state.marks = not state.marks
		showMarks(state.marks)
		ctx.rebuild()
	end, { width = 110, active = state.marks })
	for _, p in ipairs(state.problems or {}) do
		UI.Item(sec, (p.bad and "! " or "") .. p.text, { small = true, color = p.bad and "WarningText" or "DimmedText" },
			#p.parts > 0 and function() Selection:Set(p.parts) end or nil)
	end
	local out = UI.Section(body, "Ice and places", false)
	local spots
	for i, k in ipairs(places()) do
		if i % 3 == 1 then spots = UI.Row(out) end
		UI.Button(spots, k[2], function() placeHere(ctx, map, k[1], k[2]) end, { width = 104, tip = k[3] })
	end
	UI.Label(out, "They go on the map where you look, not on a plot. Any model of yours will do for ice: tag it (Tag tab), and call the parts that go as it is mined Shard1, Shard2...", { small = true, dim = true })
	if not plot then
		UI.Button(sec, "Put a plot down where you look", function()
			local hit = looking(map)
			if not hit then
				ctx.setStatus("Look at the floor where it goes", true)
				return
			end
			record(ctx, "a tycoon plot", function() state.plot = starter(map, CFrame.new(hit.Position + UP * 0.5), 1) end)
			ctx.rebuild()
		end, { kind = "go" })
		return
	end

	local this = UI.Section(body, "This plot: " .. plot.Name)
	UI.Label(this, "The one you have something selected in.", { small = true, dim = true })
	local grid
	for i, k in ipairs(PIECES) do
		if i % 3 == 1 then grid = UI.Row(this) end
		UI.Button(grid, k[2], function() putDown(ctx, map, plot, k[1], k[2]) end, { width = 104, tip = k[3] })
	end
	UI.Label(this, "They go down where you look, square with the plot. A belt runs the way you are looking. What the owner gets by a sled, a pick or a drone is in its attributes.", { small = true, dim = true })

	local rb = UI.Row(this)
	local suggested, after = nextUp(plot)
	local price = UI.TextBox(rb, tostring(suggested), UDim.new(0, 80))
	price.Text = state.price
	onTyped(price, function(text) state.price = text end)
	UI.Button(rb, "Make a button for what is selected", function()
		state.price = price.Text
		buttonFor(ctx, plot)
	end, { width = 230, kind = "go" })
	UI.Label(this, after and ("Its price (or %s), after %s."):format(Rules.Money(suggested), after) or "The first: free.", { small = true, dim = true })

	local list = UI.Section(body, "Its buttons", false)
	local buttons = Read.Buttons(plot)
	for _, b in ipairs(buttons) do
		local row = UI.Row(list)
		UI.Button(row, b.label, function() Selection:Set({ b.inst }) end, { width = 130 })
		local p = UI.TextBox(row, "price", UDim.new(0, 70))
		p.Text = tostring(b.price)
		onTyped(p, function(text)
			local n = tonumber(text)
			if n and n ~= b.price then
				setAttr(ctx, b.inst, "Price", math.max(math.floor(n), 0))
				ctx.rebuild()
			end
		end)
		local a = UI.TextBox(row, "after nothing", UDim.new(1, -210))
		a.Text = table.concat(b.after, ", ")
		onTyped(a, function(text)
			if text ~= table.concat(b.after, ", ") then
				setAttr(ctx, b.inst, "After", text ~= "" and text or nil)
				ctx.rebuild()
			end
		end)
	end
	if #buttons == 0 then UI.Label(list, "None yet.", { small = true, dim = true }) end

	if state.plan then
		local plan = UI.Section(body, "How it goes, buying the cheapest each time")
		for _, step in ipairs(state.plan) do
			UI.Item(plan, step.text, { small = true }, function() Selection:Set({ step.inst }) end)
		end
		UI.Label(plan, "Minutes and seconds, for somebody who takes their time over it: mining the best ice their pick breaks, and what the drones and droppers bring.", { small = true, dim = true })
	end

	local copies = UI.Section(body, "Copies of it", false)
	local rc = UI.Row(copies)
	UI.Button(rc, "One where you look", function() copyHere(ctx, map, plot) end, { width = 150 })
	if #plots > 1 then
		UI.Button(rc, "In place of the other " .. (#plots - 1), function() copyOver(ctx, map, plot, plots) end, { width = 180 })
	end
	UI.Label(copies, "Build one plot, then put it in place of the others: each stays where it is, turned as it is. What was only in them goes (Ctrl+Z brings it back).", { small = true, dim = true })
end

return Tab
