-- ModuleScript: Entropy_Station/Shared
--
-- What the server and the client must agree on: item info, how a container
-- of stacks behaves, which recipes exist, where stations are, and where a
-- placed thing goes. The client uses all of it to PREDICT -- to grey out a
-- recipe, tint a ghost red -- and the server uses the same code to DECIDE,
-- so the two can only disagree about the world, never about the rules.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local ItemRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))

local Shared = {}

Shared.BAG_SIZE = 24          -- stacks a player carries
Shared.REACH = 10             -- studs from a station or an open container
Shared.BUILD_REACH = 18       -- studs from the body to where a thing is placed

Shared.REMOTE_ACTION = "EntropyAction"   -- client -> server: (op, ...)
Shared.REMOTE_STATE = "EntropyState"     -- server -> client: (kind, ...)

-- Tags. On a map, EntropyLoot and EntropyCrafting are placed by hand (Map
-- Tools offers both); EntropyBuilt marks what players have placed.
Shared.TAG_LOOT = "EntropyLoot"
Shared.TAG_STATION = "EntropyCrafting"
Shared.TAG_BUILT = "EntropyBuilt"
-- The facility's fixtures, placed on a map by hand like the two above:
Shared.TAG_WATER = "EntropyWater"       -- a sink or a cooler: drink, fill bottles
Shared.TAG_TOILET = "EntropyToilet"     -- relieve yourself
Shared.TAG_BED = "EntropyBed"           -- sleep; where you wake up after dying
Shared.TAG_SALVAGE = "EntropySalvage"   -- junk to strip for parts (SalvageKind attribute)

-- SKILLS: what doing a thing gets better at. Each is levelled by XP
-- (Shared.SkillLevel) and has one perk (Server).
Shared.SKILLS = { "Crafting", "Reclamation", "Cooking" }
Shared.MAX_SKILL = 10

--=====================================================================
-- CVARS
--=====================================================================
-- Defined by both halves (Config.Define keeps whichever came first), so the
-- client knows the names the server replicates.

function Shared.DefineCvars(Config)
	local F = Config.FCVAR
	Config.Define("sv_entropy_needs", true, F.REPLICATED)            -- hunger and thirst at all
	Config.Define("sv_entropy_hunger_minutes", 30, F.REPLICATED)     -- full to empty
	Config.Define("sv_entropy_thirst_minutes", 20, F.REPLICATED)
	Config.Define("sv_entropy_starve_damage", 2, F.REPLICATED)       -- per 3 s at empty
	Config.Define("sv_entropy_loot_refill", 300, F.REPLICATED)       -- seconds before a searched box refills
	Config.Define("sv_entropy_hotbar", true, F.REPLICATED)           -- ten free slots (mp_slots / mp_slotrules)
	Config.Define("sv_entropy_shiftsprint", true, F.REPLICATED)      -- Shift sprints, Alt sneaks, while the pack is loaded
	Config.Define("sv_entropy_crouchsprint", true, F.REPLICATED)     -- sprinting works crouched (mv_crouchSprint)
	Config.Define("sv_entropy_groundstrafe", false, F.REPLICATED)    -- keep the engine's ground strafing (mv_groundStrafe)
	-- The facility's other needs.
	Config.Define("sv_entropy_fatigue_minutes", 45, F.REPLICATED)    -- rested to exhausted, awake
	Config.Define("sv_entropy_sleep_seconds", 30, F.REPLICATED)      -- exhausted to rested, on a sleeping bag (a bed is twice as fast)
	Config.Define("sv_entropy_bladder_minutes", 30, F.REPLICATED)    -- comfortable to bursting, on its own; drinking fills it faster
	Config.Define("sv_entropy_research", true, F.REPLICATED)         -- recipes with advanced parts need them analyzed first
	-- DISCOVERY: a recipe shows up once you have picked up what it takes.
	-- "any": one of its materials is enough; "all": every one; "off": all
	-- recipes from the start.
	Config.Define("sv_entropy_discovery", "any", F.REPLICATED)
	Config.Define("sv_entropy_salvage_refill", 600, F.REPLICATED)    -- seconds before stripped junk is back
	Config.Define("sv_entropy_breath_seconds", 15, F.REPLICATED)     -- head under water this long, and you start drowning; 0 = no breath
	Config.Define("sv_entropy_breath_refill", 3, F.REPLICATED)       -- seconds from empty to full, head out of the water
	Config.Define("sv_entropy_drown_damage", 10, F.REPLICATED)       -- every second out of breath under water
end

--=====================================================================
-- ITEMS
--=====================================================================
-- Any registry item can go in a bag, survival item or not: one with no
-- `survival` block is a stack of one in the "Other" category.

function Shared.Info(class)
	local canonical, stats = ItemRegistry.Resolve(class)
	if not canonical then return nil end
	local s = type(stats.survival) == "table" and stats.survival or {}
	local action = ItemRegistry.Action(stats)
	return {
		class = canonical,
		name = (type(stats.name) == "string" and stats.name ~= "") and stats.name or canonical,
		category = s.category or (action == "fire" and "Weapon" or "Other"),
		stack = math.max(1, math.floor(tonumber(s.stack) or 1)),
		description = s.description or "",
		consume = type(s.consume) == "table" and s.consume or nil,
		place = type(s.place) == "table" and s.place or nil,
		recipe = type(s.recipe) == "table" and s.recipe or nil,
		-- What taking one apart gives: { { class, count }, ... }.
		salvage = type(s.salvage) == "table" and s.salvage or nil,
		-- An advanced part: recipes using it are locked until it is analyzed.
		research = s.research == true,
		-- What is left after using one (a bottle once it is drunk).
		returns = type(s.returns) == "string" and s.returns or nil,
		-- WORN, not held: { slot = "head"|"body"|"legs"|"accessory",
		-- bonuses = { [class] = { [key] = n } } } (ReplicatedStorage.GlacierModules.Classes).
		gear = type(stats.gear) == "table" and stats.gear or nil,
		-- Weapons, usable items and things to build go into the hands (the
		-- engine's hotbar) -- a thing to build is placed FROM the hands;
		-- resources and food stay in the bag.
		equip = s.equip == true or action ~= nil or type(s.place) == "table",
	}
end

function Shared.Name(class)
	local info = Shared.Info(class)
	return info and info.name or tostring(class)
end

--=====================================================================
-- CONTAINERS
--=====================================================================
-- A container is { size = n, slots = { [i] = { class, count } } }. Bags,
-- crates, loot boxes and the bag you drop when you die are all one of these.
--
-- A slot of ONE PARTICULAR THING also carries `inst` -- { id, ammo, reserve,
-- data } -- so a rifle put in a crate comes out with the magazine it went in
-- with, not a new one. Without it every trip through a bag was a free
-- reload and a full reserve. Only on things that do not stack (a stack of
-- ten bandages has no one identity), and a slot with one is never merged.

function Shared.NewBox(size)
	return { size = size, slots = {} }
end

function Shared.Count(box, class)
	local n = 0
	for i = 1, box.size do
		local s = box.slots[i]
		if s and s.class == class then n += s.count end
	end
	return n
end

-- How many more of `class` would fit.
function Shared.Room(box, class)
	local info = Shared.Info(class)
	if not info then return 0 end
	local room = 0
	for i = 1, box.size do
		local s = box.slots[i]
		if not s then
			room += info.stack
		elseif s.class == class then
			room += math.max(info.stack - s.count, 0)
		end
	end
	return room
end

-- Adds up to n, topping up existing stacks before starting new ones.
-- Returns how many went in. `inst` (one thing that does not stack) goes into
-- the first free slot, whole, or not at all.
function Shared.Add(box, class, n, inst)
	local info = Shared.Info(class)
	if not info or n <= 0 then return 0 end
	class = info.class
	if inst and n == 1 and info.stack == 1 then
		for i = 1, box.size do
			if not box.slots[i] then
				box.slots[i] = { class = class, count = 1, inst = inst }
				return 1
			end
		end
		return 0
	end
	local left = n
	for i = 1, box.size do
		local s = box.slots[i]
		if s and s.class == class and s.count < info.stack then
			local put = math.min(info.stack - s.count, left)
			s.count += put
			left -= put
			if left == 0 then return n end
		end
	end
	for i = 1, box.size do
		if not box.slots[i] then
			local put = math.min(info.stack, left)
			box.slots[i] = { class = class, count = put }
			left -= put
			if left == 0 then return n end
		end
	end
	return n - left
end

-- Removes up to n of `class`, from the last stacks first. Returns how many.
function Shared.Remove(box, class, n)
	local left = n
	for i = box.size, 1, -1 do
		local s = box.slots[i]
		if s and s.class == class then
			local take = math.min(s.count, left)
			s.count -= take
			left -= take
			if s.count <= 0 then box.slots[i] = nil end
			if left == 0 then break end
		end
	end
	return n - left
end

function Shared.Copy(box)
	local copy = Shared.NewBox(box.size)
	for i, s in pairs(box.slots) do copy.slots[i] = { class = s.class, count = s.count, inst = s.inst } end
	return copy
end

function Shared.IsEmpty(box)
	return next(box.slots) == nil
end

-- Merged and ordered: every stack of a thing combined into as few slots as
-- its stack size allows, by category and then name. Never needs more slots
-- than it started with, so it cannot lose anything.
local SORT_ORDER = { Weapon = 1, Medical = 2, Food = 3, Build = 4, Resource = 5, Other = 6 }

function Shared.Sort(box)
	local totals, classes, singles = {}, {}, {}
	for i = 1, box.size do
		local s = box.slots[i]
		if s then
			if not totals[s.class] then
				totals[s.class] = 0
				singles[s.class] = {}
				table.insert(classes, s.class)
			end
			-- One particular thing keeps its own slot, and its state.
			if s.inst then
				table.insert(singles[s.class], s)
			else
				totals[s.class] += s.count
			end
		end
	end
	table.sort(classes, function(a, b)
		local ia, ib = Shared.Info(a), Shared.Info(b)
		local ca = ia and SORT_ORDER[ia.category] or 9
		local cb = ib and SORT_ORDER[ib.category] or 9
		if ca ~= cb then return ca < cb end
		return Shared.Name(a) < Shared.Name(b)
	end)
	box.slots = {}
	local at = 1
	for _, class in ipairs(classes) do
		local info = Shared.Info(class)
		local stack = info and info.stack or 1
		for _, single in ipairs(singles[class]) do
			if at > box.size then break end
			box.slots[at] = single
			at += 1
		end
		local left = totals[class]
		while left > 0 and at <= box.size do
			local n = math.min(stack, left)
			box.slots[at] = { class = class, count = n }
			left -= n
			at += 1
		end
	end
end

--=====================================================================
-- RECIPES
--=====================================================================
-- Declared ON THE ITEM THEY MAKE (survival.recipe), so an item is one file
-- and a pack that adds an item with a recipe needs nothing else:
--
--   recipe = { station = "Workbench", inputs = { { "ScrapMetal", 3 } }, count = 1 }
--
-- No station means it can be made anywhere, by hand.

local CATEGORY_ORDER = { Resource = 1, Medical = 2, Food = 3, Build = 4, Weapon = 5, Other = 6 }

function Shared.Recipes()
	local list = {}
	for class in pairs(ItemRegistry.All()) do
		local info = Shared.Info(class)
		local r = info and info.recipe
		if r and type(r.inputs) == "table" and #r.inputs > 0 then
			local inputs, ok = {}, true
			for _, pair in ipairs(r.inputs) do
				local input = type(pair) == "table" and Shared.Info(pair[1])
				local count = type(pair) == "table" and tonumber(pair[2])
				if not (input and count and count > 0) then ok = false break end
				table.insert(inputs, { class = input.class, count = math.floor(count) })
			end
			if ok then
				table.insert(list, {
					class = info.class,
					name = info.name,
					category = info.category,
					count = math.max(1, math.floor(tonumber(r.count) or 1)),
					station = type(r.station) == "string" and r.station or nil,
					inputs = inputs,
				})
			end
		end
	end
	table.sort(list, function(a, b)
		local ca, cb = CATEGORY_ORDER[a.category] or 9, CATEGORY_ORDER[b.category] or 9
		if ca ~= cb then return ca < cb end
		return a.name < b.name
	end)
	return list
end

function Shared.Recipe(class)
	for _, recipe in ipairs(Shared.Recipes()) do
		if recipe.class == class then return recipe end
	end
	return nil
end

-- What a recipe still needs researched by someone who knows `known`
-- ({ [class] = true }): the first advanced input they have not analyzed, or
-- nil when it is open to them. `on` false (sv_entropy_research 0) opens all.
function Shared.LockedBy(recipe, known, on)
	if on == false then return nil end
	for _, input in ipairs(recipe.inputs) do
		local info = Shared.Info(input.class)
		if info and info.research and not (known and known[info.class]) then
			return info.class
		end
	end
	return nil
end

-- DISCOVERED: whether someone who has had `seen` ({ [class] = true }) in
-- their hands or bag knows this recipe. `mode` is sv_entropy_discovery:
-- "any" (one of its materials), "all" (every one), "off" (always).
function Shared.Discovered(recipe, seen, mode)
	if mode == "off" or mode == false then return true end
	seen = seen or {}
	if mode == "all" then
		for _, input in ipairs(recipe.inputs) do
			if not seen[input.class] then return false end
		end
		return true
	end
	for _, input in ipairs(recipe.inputs) do
		if seen[input.class] then return true end
	end
	return false
end

-- Every recipe `seen` knows: { [class] = recipe }.
function Shared.KnownRecipes(seen, mode)
	local out = {}
	for _, recipe in ipairs(Shared.Recipes()) do
		if Shared.Discovered(recipe, seen, mode) then out[recipe.class] = recipe end
	end
	return out
end

-- A skill's level from its XP: 30, 120, 270 ... (30 x level squared).
function Shared.SkillLevel(xp)
	return math.clamp(math.floor(math.sqrt(math.max(tonumber(xp) or 0, 0) / 30)), 0, Shared.MAX_SKILL)
end

-- XP at which `level` starts.
function Shared.SkillXP(level)
	return 30 * level * level
end

-- A PLAYER'S LEVEL, the one on the card over their head: 1, plus every
-- skill level they have earned, so it climbs whenever any skill does
-- (1 to 1 + #SKILLS x MAX_SKILL). `xpBySkill` is { [skill] = xp }.
-- The server publishes it on the Player as LEVEL_ATTR, which every client
-- can read.
Shared.LEVEL_ATTR = "EntropyLevel"

-- BREATH, 0 to 1, on the Player (the server's to write): spent with your
-- head under water (the engine's Water), refilled out of it. The HUD draws
-- it only while it is not full.
Shared.BREATH_ATTR = "EntropyBreath"

function Shared.PlayerLevel(xpBySkill)
	local level = 1
	for _, name in ipairs(Shared.SKILLS) do
		level += Shared.SkillLevel(type(xpBySkill) == "table" and xpBySkill[name] or 0)
	end
	return level
end

-- Whether `box` holds every input, and what it would be after crafting --
-- nil if it lacks something or the result would not fit.
function Shared.AfterCraft(box, recipe)
	local after = Shared.Copy(box)
	for _, input in ipairs(recipe.inputs) do
		if Shared.Remove(after, input.class, input.count) < input.count then return nil, "missing" end
	end
	if Shared.Add(after, recipe.class, recipe.count) < recipe.count then return nil, "full" end
	return after
end

--=====================================================================
-- WHERE THINGS ARE
--=====================================================================

function Shared.CenterOf(instance)
	if instance:IsA("BasePart") then return instance.Position end
	if instance:IsA("Model") then
		local ok, cf = pcall(instance.GetBoundingBox, instance)
		return ok and cf.Position or nil
	end
	return nil
end

-- The set of station names within reach of `position`: { Workbench = true }.
function Shared.StationsNear(position, reach)
	local found = {}
	for _, inst in ipairs(CollectionService:GetTagged(Shared.TAG_STATION)) do
		local name = inst:GetAttribute("Station")
		if type(name) == "string" and not found[name] and inst:IsDescendantOf(workspace) then
			local at = Shared.CenterOf(inst)
			if at and (at - position).Magnitude <= reach then found[name] = true end
		end
	end
	return found
end

--=====================================================================
-- PLACEMENT
--=====================================================================
-- Where a model sits is decided by its BOUNDING BOX, not its pivot, so a
-- replacement model whose pivot is somewhere odd still lands on the floor.
-- `rel` is the box's frame relative to the pivot, which does not change as
-- the model moves; measured once per model.

local footprints = setmetatable({}, { __mode = "k" })

function Shared.Footprint(model)
	local cached = footprints[model]
	if cached then return cached.rel, cached.size end
	local bb, size = model:GetBoundingBox()
	local rel = model:GetPivot():ToObjectSpace(bb)
	footprints[model] = { rel = rel, size = size }
	return rel, size
end

-- The box's frame for a placement: centred on `center`, turned `yaw` degrees.
function Shared.BoxFrame(center, yaw)
	return CFrame.new(center) * CFrame.Angles(0, math.rad(yaw), 0)
end

-- The pivot that puts `model`'s box at `boxFrame`.
function Shared.PivotFor(model, boxFrame)
	local rel = Shared.Footprint(model)
	return boxFrame * rel:Inverse()
end

-- Where a box of `size`, turned `yaw`, rests on a surface hit at `point`
-- with normal `normal`, snapped to `grid` along the surface.
function Shared.RestOn(point, normal, size, yaw, grid)
	local frame = Shared.BoxFrame(Vector3.zero, yaw)
	local half = 0.5 * (math.abs(normal:Dot(frame.RightVector)) * size.X
		+ math.abs(normal:Dot(frame.UpVector)) * size.Y
		+ math.abs(normal:Dot(frame.LookVector)) * size.Z)
	local center = point + normal * half

	if grid and grid > 0 then
		local ax, ay, az = math.abs(normal.X), math.abs(normal.Y), math.abs(normal.Z)
		local function snap(v) return math.floor(v / grid + 0.5) * grid end
		-- The axis the surface faces along is kept, so the box stays resting
		-- on it; the other two snap.
		if ay >= ax and ay >= az then
			center = Vector3.new(snap(center.X), center.Y, snap(center.Z))
		elseif ax >= az then
			center = Vector3.new(center.X, snap(center.Y), snap(center.Z))
		else
			center = Vector3.new(snap(center.X), snap(center.Y), center.Z)
		end
	end
	return center
end

-- Whether a box there would be inside something. Shrunk a little, so
-- resting on a floor or against a wall is not "inside" it.
function Shared.Blocked(boxFrame, size, ignore)
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore or {}
	local shrunk = Vector3.new(
		math.max(size.X - 0.3, 0.05), math.max(size.Y - 0.3, 0.05), math.max(size.Z - 0.3, 0.05))
	local hits = workspace:GetPartBoundsInBox(boxFrame, shrunk, params)
	for _, part in ipairs(hits) do
		if part.CanCollide then return true, part end
	end
	return false
end

-- Whether a player is standing where the box would go. Player hulls do not
-- collide in the Roblox sense (Glacier moves them itself), so Blocked does
-- not see them; this does.
function Shared.PlayerInside(boxFrame, size)
	local Players = game:GetService("Players")
	local half = size / 2 + Vector3.new(1, 2.5, 1)
	for _, plr in ipairs(Players:GetPlayers()) do
		-- The puppet, which is where a player IS on every machine: on the
		-- server their hull never moves from the spawn point, and on another
		-- client it is the puppet that is drawn where they are.
		local body = workspace:FindFirstChild(plr.UserId .. "RawBody")
		local puppet = body and body:FindFirstChild("Puppet")
		local root = (puppet and puppet:IsA("Model") and puppet.PrimaryPart) or body
		if root and root:IsA("BasePart") then
			local p = boxFrame:PointToObjectSpace(root.Position)
			if math.abs(p.X) < half.X and math.abs(p.Y) < half.Y and math.abs(p.Z) < half.Z then
				return true
			end
		end
	end
	return false
end

return Shared
