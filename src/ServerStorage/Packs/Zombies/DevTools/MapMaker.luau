-- ModuleScript: Zombies/DevTools/MapMaker
--
-- MAKING A ZOMBIES MAP, in Dev Tools' Hooks tab (the Zombies section's
-- "Make a map"). Every piece is put down where the camera looks, into the
-- map being edited (or the folder selected), tagged and set up as the game
-- reads it, selected for Studio's own tools, and undone with one Ctrl+Z:
--
--   New map        a map in the pack's Maps folder (Zombies_<name>), open
--                  to edit, with a floor and four player spawns
--   Zone           the zone new pieces belong to (Start, then each door's)
--   Window         look at a wall from INSIDE: the gap is cut in it (a
--                  plain block wall) and filled with a barricaded window,
--                  its zombie spawn 16 studs out behind a cover wall
--   Door           the same with a door's gap: bought, it opens its zone
--   Wall buy       a gun on the wall you look at
--   Perk machine   on the floor, facing you
--   Power switch   on the wall you look at
--   Spawns         a player spawn; a dig spawn (zombies rise out of the
--                  ground there); another zombie spawn for a selected window
--   Facing         a red arrow out of every window to the side its zombies
--                  come from (amber: set by hand); Flip selected turns it
--                  round (the window's Outside), Auto lets the game decide.
--                  A blue one out of every teleporter camera (where the
--                  scene looks) and a green one out of every destination
--                  (the way you face on arriving)
--   Clips          the selected parts made into player-only walls (keep
--                  players in or off), NPC-only walls, or see-through ones
--   Check          what would go wrong with the open map, each with the
--                  parts to select
--
-- Plain Lua 5.1, as the plugin is.

local CollectionService = game:GetService("CollectionService")
local Selection = game:GetService("Selection")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MapMaker = {}

local UI, History, Maps   -- Dev Tools' kits, from ctx

local WIN_W, WIN_SILL, WIN_TOP = 6, 2.5, 7.5
local DOOR_W, DOOR_TOP = 8, 9
local SPAWN_OUT = 16

local PERKS = {
	{ id = "ironhide",   label = "IRON HIDE",   color = Color3.fromRGB(190, 30, 30) },
	{ id = "quickhands", label = "QUICKHANDS",  color = Color3.fromRGB(50, 180, 80) },
	{ id = "rapidround", label = "RAPID ROUND", color = Color3.fromRGB(235, 160, 30) },
	{ id = "fleetfoot",  label = "FLEET FOOT",  color = Color3.fromRGB(60, 150, 240) },
	{ id = "thirdhand",  label = "THIRD HAND",  color = Color3.fromRGB(140, 80, 210) },
	{ id = "secondwind", label = "SECOND WIND", color = Color3.fromRGB(220, 220, 220) },
}

local WINDOW_COLOUR = Color3.fromRGB(90, 70, 50)
local SPAWN_COLOUR = Color3.fromRGB(120, 20, 20)
local COVER_COLOUR = Color3.fromRGB(89, 84, 77)
local DOOR_COLOUR = Color3.fromRGB(70, 74, 80)

local state = {
	zone = "Start",
	opens = "Area2",
	doorCost = 750,
	weapon = "ak47",
	gunCost = 1200,
	perk = 1,
	newName = "",
	problems = nil,   -- the last check: { { text, parts, bad } }
	arrows = true,    -- which way each window faces, drawn
}

--=====================================================================
-- WHERE
--=====================================================================

local function parentFor()
	local first = Selection:Get()[1]
	if first and first:IsA("Folder") and first:IsDescendantOf(workspace) then return first end
	return Maps.Current() or workspace
end

-- What the camera looks at (a RaycastResult), or nil.
local function lookHit()
	local cam = workspace.CurrentCamera
	if not cam then return nil end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	return workspace:Raycast(cam.CFrame.Position, cam.CFrame.LookVector * 500, params)
end

-- The floor under a point (its height), or nil.
local function floorAt(at, skip)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = skip or {}
	local hit = workspace:Raycast(at + Vector3.new(0, 6, 0), Vector3.new(0, -80, 0), params)
	return hit and hit.Position.Y or nil
end

local function flat(v)
	local f = Vector3.new(v.X, 0, v.Z)
	if f.Magnitude < 1e-3 then return Vector3.new(0, 0, -1) end
	return f.Unit
end

-- Towards the camera, level.
local function towardCamera(at)
	local cam = workspace.CurrentCamera
	if not cam then return Vector3.new(0, 0, -1) end
	return flat(cam.CFrame.Position - at)
end

-- A wall: something hit side-on, not a floor or a ceiling.
local function isWall(hit)
	return hit and hit.Instance and hit.Instance:IsA("BasePart") and math.abs(hit.Normal.Y) < 0.6
end

-- A name not yet used in `parent`: "Window_1", "Window_2", ...
local function freeName(parent, base)
	local i = 1
	while parent:FindFirstChild(base .. "_" .. i, true) do i = i + 1 end
	return base .. "_" .. i
end

local function block(name, size, cf, colour, material, parent)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = colour
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Words on a face of a part (its Front unless told).
local function sign(part, text, face, colour)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Sign"
	gui.Face = face or Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = colour or Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.4
	label.Parent = gui
	gui.Parent = part
end

--=====================================================================
-- CUTTING A GAP
--=====================================================================
-- The wall looked at, if it is a plain upright block, split round a gap
-- `w` wide from `bottom` to `top` studs over its base (its pieces keep its
-- look, tags and attributes; the wall itself is taken out, undoably).
-- Returns the gap's middle, its height and the wall's thickness, or nil
-- and why.
local function cutGap(wall, at, w, bottom, top)
	if not (wall:IsA("Part") and wall.Shape == Enum.PartType.Block) then
		return nil, "not a plain block part"
	end
	local cf, size = wall.CFrame, wall.Size
	if math.abs(cf.UpVector.Y) < 0.99 then return nil, "not standing upright" end
	local alongX = size.X >= size.Z
	local len = alongX and size.X or size.Z
	local thick = alongX and size.Z or size.X
	if len < w + 0.5 then return nil, "narrower than the gap" end
	local base, ceiling = -size.Y / 2, size.Y / 2
	local b, t = base + bottom, math.min(base + top, ceiling)
	if t - b < 1 then return nil, "not tall enough" end
	local hit = cf:PointToObjectSpace(at)
	local c = math.clamp(alongX and hit.X or hit.Z, -len / 2 + w / 2, len / 2 - w / 2)

	local pieces = {
		{ -len / 2, c - w / 2, base, ceiling },
		{ c + w / 2, len / 2, base, ceiling },
		{ c - w / 2, c + w / 2, base, b },
		{ c - w / 2, c + w / 2, t, ceiling },
	}
	for _, p in ipairs(pieces) do
		local a0, a1, y0, y1 = p[1], p[2], p[3], p[4]
		if a1 - a0 > 0.05 and y1 - y0 > 0.05 then
			local piece = wall:Clone()
			piece.Size = alongX and Vector3.new(a1 - a0, y1 - y0, size.Z) or Vector3.new(size.X, y1 - y0, a1 - a0)
			local mid = alongX and Vector3.new((a0 + a1) / 2, (y0 + y1) / 2, 0)
				or Vector3.new(0, (y0 + y1) / 2, (a0 + a1) / 2)
			piece.CFrame = cf * CFrame.new(mid)
			piece.Parent = wall.Parent
		end
	end
	wall.Parent = nil   -- (not Destroy: Ctrl+Z puts it back)
	local centre = cf * (alongX and Vector3.new(c, (b + t) / 2, 0) or Vector3.new(0, (b + t) / 2, c))
	return { centre = centre, height = t - b, thick = thick }
end

--=====================================================================
-- PIECES
--=====================================================================

local function done(ctx, ok, why, made, what)
	if ok and made and #made > 0 then
		Selection:Set(made)
		ctx.setStatus(what)
	else
		ctx.setStatus("Could not: " .. tostring(why or "nothing was made"), true)
	end
end

-- A zombie spawn `out` from a window's middle, on the floor there, behind a
-- cover wall it comes round.
local function spawnFor(window, out, parent, made)
	local mid = window.Position
	local at = mid + out * SPAWN_OUT
	local y = floorAt(at, { window }) or (mid.Y - window.Size.Y / 2 - WIN_SILL)
	local spot = Vector3.new(at.X, y, at.Z)
	local spawn = block(freeName(parent, "ZSpawn"), Vector3.new(4, 1, 4), CFrame.new(spot + Vector3.new(0, 0.5, 0)),
		SPAWN_COLOUR, Enum.Material.Neon, parent)
	spawn.CanCollide = false
	spawn.Transparency = 0.5
	CollectionService:AddTag(spawn, "ZombieSpawn")
	spawn:SetAttribute("Zone", tostring(window:GetAttribute("Zone") or state.zone))
	spawn:SetAttribute("Window", window.Name)
	table.insert(made, spawn)
	local coverAt = spot - out * 4.5 + Vector3.new(0, 4.5, 0)
	local cover = block(freeName(parent, "Cover"), Vector3.new(10, 9, 1.2), CFrame.lookAt(coverAt, coverAt + out),
		COVER_COLOUR, Enum.Material.Concrete, parent)
	table.insert(made, cover)
	return spawn
end

-- `wall`: a wall window (Style "Wall") -- chunks of this wall instead of
-- boards, broken through in the game.
function MapMaker.Window(ctx, wall)
	local hit = lookHit()
	if not isWall(hit) then
		ctx.setStatus("Look at a wall from inside, where the window goes", true)
		return
	end
	local out = -flat(hit.Normal)
	local made, note = {}, ""
	local ok, why = History.Record("Glacier: add a zombie window", function()
		local parent = parentFor()
		local gap, cutWhy = cutGap(hit.Instance, hit.Position, WIN_W, WIN_SILL, WIN_TOP)
		local centre, size
		if gap then
			centre, size = gap.centre, Vector3.new(WIN_W, gap.height, gap.thick + 0.1)
		else
			note = " (the wall was " .. tostring(cutWhy) .. ": cut its gap yourself)"
			local y = floorAt(hit.Position + hit.Normal * 2) or (hit.Position.Y - 2)
			centre = Vector3.new(hit.Position.X, y + (WIN_SILL + WIN_TOP) / 2, hit.Position.Z)
			size = Vector3.new(WIN_W, WIN_TOP - WIN_SILL, 1.2)
		end
		-- Its FRONT (-Z) faces out, as the game reads it.
		local window = block(freeName(parent, "Window"), size, CFrame.lookAt(centre, centre + out),
			WINDOW_COLOUR, Enum.Material.WoodPlanks, parent)
		window.Transparency = 0.6
		if wall then
			-- Looks like the wall here, half see-through so you can find it.
			window.Material = hit.Instance.Material
			window.MaterialVariant = hit.Instance.MaterialVariant
			window.Color = hit.Instance.Color
			window.Transparency = 0.4
			window:SetAttribute("Style", "Wall")
		end
		CollectionService:AddTag(window, "ZombieWindow")
		-- A player clip, as the game makes it: players and zombies stop,
		-- rounds go through.
		CollectionService:AddTag(window, "PlayerClip")
		window:SetAttribute("PlayerClip", true)
		window:SetAttribute("Boards", 6)
		window:SetAttribute("Zone", state.zone)
		table.insert(made, window)
		spawnFor(window, out, parent, made)
	end)
	done(ctx, ok, why, made, "Put down a " .. (wall and "wall window (broken through)" or "window")
		.. ", its spawn and the cover in front of the spawn (zone " .. state.zone .. ")" .. note)
end

function MapMaker.Door(ctx)
	local hit = lookHit()
	if not isWall(hit) then
		ctx.setStatus("Look at the wall the door goes in", true)
		return
	end
	local facing = flat(hit.Normal)
	local made, note = {}, ""
	local ok, why = History.Record("Glacier: add a zombie door", function()
		local parent = parentFor()
		local gap, cutWhy = cutGap(hit.Instance, hit.Position, DOOR_W, 0, DOOR_TOP)
		local centre, size
		if gap then
			centre, size = gap.centre, Vector3.new(DOOR_W, gap.height, math.max(gap.thick, 1))
		else
			note = " (the wall was " .. tostring(cutWhy) .. ": cut its gap yourself)"
			local y = floorAt(hit.Position + hit.Normal * 2) or (hit.Position.Y - DOOR_TOP / 2)
			centre = Vector3.new(hit.Position.X, y + DOOR_TOP / 2, hit.Position.Z)
			size = Vector3.new(DOOR_W, DOOR_TOP, 1)
		end
		local door = block(freeName(parent, "Door"), size, CFrame.lookAt(centre, centre + facing),
			DOOR_COLOUR, Enum.Material.DiamondPlate, parent)
		CollectionService:AddTag(door, "ZombieDoor")
		door:SetAttribute("Cost", state.doorCost)
		door:SetAttribute("Opens", state.opens)
		sign(door, tostring(state.doorCost), Enum.NormalId.Front)
		sign(door, tostring(state.doorCost), Enum.NormalId.Back)
		table.insert(made, door)
	end)
	done(ctx, ok, why, made, ("Put down a door: %d points, opens %s%s"):format(state.doorCost, state.opens, note))
end

-- On the wall looked at, facing out of it.
local function onWall(ctx, what, build)
	local hit = lookHit()
	if not isWall(hit) then
		ctx.setStatus("Look at the wall it goes on", true)
		return
	end
	local made = {}
	local ok, why = History.Record("Glacier: add " .. what, function()
		local at = hit.Position + hit.Normal * 0.12
		local cf = CFrame.lookAt(at, at + hit.Normal)
		table.insert(made, build(cf, parentFor()))
	end)
	return ok, why, made
end

function MapMaker.WallBuy(ctx)
	local ok, why, made = onWall(ctx, "a wall buy", function(cf, parent)
		local p = block(freeName(parent, "WallBuy"), Vector3.new(5, 2.2, 0.2), cf,
			Color3.fromRGB(40, 40, 44), Enum.Material.SmoothPlastic, parent)
		CollectionService:AddTag(p, "ZombieWallBuy")
		p:SetAttribute("Weapon", state.weapon)
		p:SetAttribute("Cost", state.gunCost)
		sign(p, string.upper(state.weapon) .. "\n" .. tostring(state.gunCost), Enum.NormalId.Front,
			Color3.new(1, 0.85, 0.35))
		return p
	end)
	if ok == nil then return end
	done(ctx, ok, why, made, ("Put down a wall buy: %s for %d (its ammo is half that)"):format(state.weapon, state.gunCost))
end

function MapMaker.Power(ctx)
	local ok, why, made = onWall(ctx, "a power switch", function(cf, parent)
		local p = block(freeName(parent, "PowerSwitch"), Vector3.new(2, 3, 0.6), cf,
			Color3.fromRGB(60, 64, 80), Enum.Material.DiamondPlate, parent)
		CollectionService:AddTag(p, "ZombiePower")
		sign(p, "POWER", Enum.NormalId.Front, Color3.fromRGB(255, 214, 90))
		return p
	end)
	if ok == nil then return end
	done(ctx, ok, why, made, "Put down the power switch: perks, the upgrader, traps and teleporters wait for it")
end

-- On the floor looked at, facing the camera.
local function onFloor(ctx, what, build)
	local hit = lookHit()
	local at = hit and hit.Position
	if not at then
		ctx.setStatus("Look at the floor where it goes", true)
		return
	end
	local made = {}
	local ok, why = History.Record("Glacier: add " .. what, function()
		local face = towardCamera(at)
		table.insert(made, build(at, face, parentFor()))
	end)
	return ok, why, made
end

function MapMaker.Perk(ctx)
	local perk = PERKS[state.perk] or PERKS[1]
	local ok, why, made = onFloor(ctx, "a perk machine", function(at, face, parent)
		local c = at + Vector3.new(0, 3.5, 0)
		local p = block("Perk_" .. perk.id, Vector3.new(4, 7, 3), CFrame.lookAt(c, c + face),
			perk.color, Enum.Material.SmoothPlastic, parent)
		CollectionService:AddTag(p, "ZombiePerk")
		p:SetAttribute("Perk", perk.id)
		sign(p, perk.label, Enum.NormalId.Front)
		return p
	end)
	if ok == nil then return end
	done(ctx, ok, why, made, "Put down " .. perk.label .. " (it waits for the power, if the map has a switch)")
end

function MapMaker.PlayerSpawn(ctx)
	local ok, why, made = onFloor(ctx, "a player spawn", function(at, _, parent)
		local p = block(freeName(parent, "PlayerSpawn"), Vector3.new(4, 1, 4), CFrame.new(at + Vector3.new(0, 0.5, 0)),
			Color3.fromRGB(220, 120, 40), Enum.Material.Concrete, parent)
		CollectionService:AddTag(p, "spawn_any")
		return p
	end)
	if ok == nil then return end
	done(ctx, ok, why, made, "Put down a player spawn: everyone starts on one of these")
end

function MapMaker.DigSpawn(ctx)
	local ok, why, made = onFloor(ctx, "a dig spawn", function(at, _, parent)
		local p = block(freeName(parent, "ZDig"), Vector3.new(4, 1, 4), CFrame.new(at + Vector3.new(0, 0.5, 0)),
			SPAWN_COLOUR, Enum.Material.Neon, parent)
		p.CanCollide = false
		p.Transparency = 0.5
		CollectionService:AddTag(p, "ZombieSpawn")
		p:SetAttribute("Zone", state.zone)
		p:SetAttribute("Dig", true)
		return p
	end)
	if ok == nil then return end
	done(ctx, ok, why, made, "Put down a dig spawn in " .. state.zone .. ": zombies rise out of the ground here and come straight for you")
end

-- Another zombie spawn for the window selected.
function MapMaker.MoreSpawn(ctx)
	local window = nil
	for _, s in ipairs(Selection:Get()) do
		if s:IsA("BasePart") and CollectionService:HasTag(s, "ZombieWindow") then window = s break end
	end
	if not window then
		ctx.setStatus("Select a window (ZombieWindow) first", true)
		return
	end
	local made = {}
	local ok, why = History.Record("Glacier: add a zombie spawn", function()
		-- Out is the window's front, turned a little either way so two
		-- spawns don't stand on each other.
		local turn = (math.random() < 0.5 and -1 or 1) * math.rad(35)
		local out = flat((CFrame.Angles(0, turn, 0) * window.CFrame.LookVector))
		spawnFor(window, out, window.Parent, made)
	end)
	done(ctx, ok, why, made, "Put down another spawn and cover for " .. window.Name)
end

-- The selected parts made into clips the engine reads.
local CLIPS = {
	player = { tag = "PlayerOnlyClip", say = "player-only walls (players stop; zombies and soldiers walk through)" },
	npc = { tag = "NPCClip", say = "NPC-only walls (zombies and soldiers stop; players walk through)" },
	see = { tag = "SeeThrough", say = "see-through for soldiers (they see and shoot past it)" },
}
function MapMaker.Clip(ctx, kind)
	local clip = CLIPS[kind]
	local parts = {}
	for _, s in ipairs(Selection:Get()) do
		if s:IsA("BasePart") then table.insert(parts, s) end
		for _, d in ipairs(s:GetDescendants()) do
			if d:IsA("BasePart") then table.insert(parts, d) end
		end
	end
	if #parts == 0 then
		ctx.setStatus("Select the parts first", true)
		return
	end
	local ok, why = History.Record("Glacier: make " .. clip.tag, function()
		for _, p in ipairs(parts) do
			CollectionService:AddTag(p, clip.tag)
			if kind ~= "see" then
				p.Transparency = 1
				p.CanCollide = true
				p.CastShadow = false
			end
		end
	end)
	if ok then
		ctx.setStatus(("%d part%s made %s"):format(#parts, #parts == 1 and "" or "s", clip.say))
	else
		ctx.setStatus("Could not: " .. tostring(why), true)
	end
end

function MapMaker.NewMap(ctx)
	local name = string.match(state.newName or "", "^%s*(.-)%s*$")
	if name == "" then
		ctx.setStatus("Type the map's name first", true)
		return
	end
	if not string.find(name, "^Zombies_") then name = "Zombies_" .. name end
	local home = ctx.pack and ctx.pack:FindFirstChild("Maps")
	local ok, why = Maps.New(name, home)
	if not ok then
		ctx.setStatus("Could not: " .. tostring(why), true)
		return
	end
	local map = Maps.Current()
	if map then
		History.Record("Glacier: player spawns", function()
			for i, off in ipairs({ Vector3.new(8, 0, 0), Vector3.new(-8, 0, 0), Vector3.new(0, 0, 8) }) do
				local p = block("PlayerSpawn_" .. (i + 1), Vector3.new(4, 1, 4), CFrame.new(off + Vector3.new(0, 0.5, 0)),
					Color3.fromRGB(220, 120, 40), Enum.Material.Concrete, map)
				CollectionService:AddTag(p, "spawn_any")
			end
		end)
	end
	state.zone = "Start"
	state.problems = nil
	ctx.setStatus(name .. " is open to build: start with the start room's walls, then windows in them")
	ctx.rebuild()
end

--=====================================================================
-- THE CHECK
--=====================================================================

local function inMap(map, tag)
	local out = {}
	for _, inst in ipairs(CollectionService:GetTagged(tag)) do
		if inst == map or inst:IsDescendantOf(map) then table.insert(out, inst) end
	end
	return out
end

local function weaponNames()
	local names = {}
	local function from(folder)
		if not folder then return end
		for _, d in ipairs(folder:GetDescendants()) do
			if d:IsA("ModuleScript") then names[string.lower(d.Name)] = true end
		end
	end
	local packs = ServerStorage:FindFirstChild("Packs")
	if packs then
		for _, root in ipairs(packs:GetChildren()) do from(root:FindFirstChild("Weapons")) end
	end
	from(ReplicatedStorage:FindFirstChild("Weapons"))
	names.tripmines = true   -- (no weapon of its own: Gamemodes/Zombies/Gear)
	return names
end

--=====================================================================
-- WHICH WAY A WINDOW FACES: the side its zombies come from
--=====================================================================
-- Worked out as the game works it out (Gamemodes/Zombies, setupWindow), so
-- the arrow is what play does: through the window's thin axis, out to the
-- side its nearest zombie spawn is on (a dig spawn only when it names the
-- window, or nothing else is there), else its front -- unless its Outside
-- says Front or Back.

local UP = Vector3.new(0, 1, 0)

local function throughAxis(part)
	local cf, size = part.CFrame, part.Size
	local axes = {
		{ v = cf.RightVector, len = size.X },
		{ v = cf.UpVector, len = size.Y },
		{ v = -cf.LookVector, len = size.Z },
	}
	local upIndex, best = 2, -1
	for i, a in ipairs(axes) do
		local d = math.abs(a.v:Dot(UP))
		if d > best then upIndex, best = i, d end
	end
	local others = {}
	for i, a in ipairs(axes) do
		if i ~= upIndex then table.insert(others, a) end
	end
	table.sort(others, function(a, b) return a.len > b.len end)
	local up = axes[upIndex].v
	if up:Dot(UP) < 0 then up = -up end
	return CFrame.fromMatrix(part.Position, others[1].v, up).LookVector
end

-- Its front as the game reads it: the thin axis, the way the part's own
-- front (-Z) points.
local function frontOf(part)
	local look = throughAxis(part)
	if part.CFrame.LookVector:Dot(look) < 0 then return -look end
	return look
end

local function spawnParts(map)
	local out = {}
	for _, s in ipairs(inMap(map, "ZombieSpawn")) do
		if s:IsA("BasePart") then table.insert(out, s) end
	end
	return out
end

-- Out, by itself (as the game decides with no Outside set).
local function autoOut(part, spawns)
	local look = throughAxis(part)
	local nearest, best = nil, math.huge
	for pass = 1, 2 do
		for _, s in ipairs(spawns) do
			local named = tostring(s:GetAttribute("Window") or "")
			if pass == 2 or s:GetAttribute("Dig") ~= true
				or string.find("," .. named .. ",", "," .. part.Name .. ",", 1, true) then
				local d = (s.Position - part.Position).Magnitude
				if d < best then nearest, best = s, d end
			end
		end
		if nearest then break end
	end
	if not nearest then return frontOf(part) end
	local f = (part.Position + look * 4 - nearest.Position).Magnitude
	local b = (part.Position - look * 4 - nearest.Position).Magnitude
	if f <= b then return look end
	return -look
end

-- Which way it faces out, and whether that is set by hand.
local function outOf(part, spawns)
	local set = string.lower(tostring(part:GetAttribute("Outside") or ""))
	if set == "front" then return frontOf(part), true end
	if set == "back" then return -frontOf(part), true end
	return autoOut(part, spawns), false
end

-- THE ARROWS, drawn on top of everything: one out of every window in the
-- open map (red where the game decides, amber where it is set by hand), one
-- out of every teleporter camera (blue: where its scene looks) and one out
-- of every teleporter destination (green: the way you face on arriving).
-- Not saved, not played (Archivable off); kept up to date as you move
-- things about.
local ARROW_AUTO = Color3.fromRGB(255, 70, 50)
local ARROW_SET = Color3.fromRGB(255, 185, 40)
local ARROW_CAMERA = Color3.fromRGB(80, 170, 255)
local ARROW_ARRIVE = Color3.fromRGB(90, 230, 120)
local arrows = { folder = nil, conn = nil, since = 0, byWindow = {} }

local function arrowFolder()
	if arrows.folder and arrows.folder.Parent then return arrows.folder end
	local f = Instance.new("Folder")
	f.Name = "GlacierWindowArrows"
	f.Archivable = false
	f.Parent = workspace
	arrows.folder = f
	return f
end

local function makeArrow(window)
	local p = Instance.new("Part")
	p.Name = "Arrow_" .. window.Name
	p.Archivable = false
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.Transparency = 1
	p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery = true, false, false, false
	local shaft = Instance.new("CylinderHandleAdornment")
	shaft.Name = "Shaft"
	shaft.Adornee = p
	shaft.Radius = 0.14
	shaft.AlwaysOnTop, shaft.ZIndex = true, 2
	shaft.Parent = p
	local tip = Instance.new("ConeHandleAdornment")
	tip.Name = "Tip"
	tip.Adornee = p
	tip.Radius, tip.Height = 0.6, 1.3
	tip.AlwaysOnTop, tip.ZIndex = true, 2
	tip.Parent = p
	local board = Instance.new("BillboardGui")
	board.Name = "Label"
	board.Size = UDim2.fromOffset(200, 36)
	board.AlwaysOnTop = true
	board.Parent = p
	local text = Instance.new("TextLabel")
	text.Name = "Text"
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBold
	text.TextSize = 13
	text.TextStrokeTransparency = 0.2
	text.Parent = board
	p.Parent = arrowFolder()
	return p
end

-- An arrow `len` studs long from `origin` along `dir`, its label past the tip.
local function aimArrow(p, origin, dir, len, colour, label)
	-- Its +Z along dir: the shaft from the origin, the tip beyond.
	p.CFrame = CFrame.lookAt(origin, origin - dir)
	local shaft, tip, board = p:FindFirstChild("Shaft"), p:FindFirstChild("Tip"), p:FindFirstChild("Label")
	if shaft then
		shaft.Height = len
		shaft.CFrame = CFrame.new(0, 0, len / 2)
		shaft.Color3 = colour
	end
	if tip then
		tip.CFrame = CFrame.new(0, 0, len)
		tip.Color3 = colour
	end
	if board then
		board.StudsOffsetWorldSpace = dir * (len + 2) + UP * 0.6
		local text = board:FindFirstChild("Text")
		if text then
			text.TextColor3 = colour
			text.Text = label
		end
	end
end

local function placeArrow(p, window, out, byHand)
	local size = window.Size
	local cf = window.CFrame
	local half = (math.abs(out:Dot(cf.RightVector)) * size.X + math.abs(out:Dot(cf.UpVector)) * size.Y
		+ math.abs(out:Dot(cf.LookVector)) * size.Z) / 2
	aimArrow(p, window.Position, out, half + 3.5, byHand and ARROW_SET or ARROW_AUTO,
		window.Name .. "\nzombies come from here" .. (byHand and " (set)" or ""))
end

-- A part's CFrame, or a model's pivot, as the game reads a teleporter piece.
local function frameOf(inst)
	if inst:IsA("BasePart") then return inst.CFrame end
	if inst:IsA("Model") then return inst:GetPivot() end
	return nil
end

local function teleporterName(inst)
	local n = inst:GetAttribute("Teleporter")
	if type(n) == "string" and n ~= "" then return n end
	return "Teleporter"
end

local function refreshArrows()
	local map = Maps and Maps.Current()
	local seen = {}
	local function arrowFor(inst)
		local p = arrows.byWindow[inst]
		if not (p and p.Parent) then
			p = makeArrow(inst)
			arrows.byWindow[inst] = p
		end
		seen[inst] = true
		return p
	end
	if map then
		local spawns = spawnParts(map)
		for _, w in ipairs(inMap(map, "ZombieWindow")) do
			if w:IsA("BasePart") then
				local out, byHand = outOf(w, spawns)
				placeArrow(arrowFor(w), w, out, byHand)
			end
		end
		-- Teleporters: where each scene's camera looks, and which way you
		-- face on arriving -- both the piece's front (-Z), as the game reads it.
		for _, cam in ipairs(inMap(map, "ZombieTeleportCamera")) do
			local cf = frameOf(cam)
			if cf then
				aimArrow(arrowFor(cam), cf.Position, cf.LookVector, 6, ARROW_CAMERA,
					teleporterName(cam) .. " camera\nthe scene looks this way")
			end
		end
		for _, dest in ipairs(inMap(map, "ZombieTeleportDest")) do
			local cf = frameOf(dest)
			if cf then
				aimArrow(arrowFor(dest), cf.Position + UP * 1.5, cf.LookVector, 4, ARROW_ARRIVE,
					teleporterName(dest) .. " arrival\nplayers face this way")
			end
		end
	end
	for w, p in pairs(arrows.byWindow) do
		if not seen[w] then
			p:Destroy()
			arrows.byWindow[w] = nil
		end
	end
end

-- On while the Zombies section is open (and its arrows are on).
function MapMaker.ShowArrows(on)
	if on then
		if not arrows.conn then
			arrows.conn = RunService.Heartbeat:Connect(function(dt)
				arrows.since = arrows.since + dt
				if arrows.since >= 0.4 then
					arrows.since = 0
					local ok, err = pcall(refreshArrows)
					if not ok then warn("[Zombies Dev Tools] window arrows: " .. tostring(err)) end
				end
			end)
		end
		pcall(refreshArrows)
	else
		if arrows.conn then arrows.conn:Disconnect() end
		arrows.conn = nil
		if arrows.folder then pcall(function() arrows.folder:Destroy() end) end
		arrows.folder = nil
		arrows.byWindow = {}
	end
end

-- The selected windows turned round (their Outside set to the other side),
-- or (`auto`) left to the game again.
function MapMaker.FlipWindows(ctx, auto)
	local windows = {}
	for _, s in ipairs(Selection:Get()) do
		if s:IsA("BasePart") and CollectionService:HasTag(s, "ZombieWindow") then table.insert(windows, s) end
	end
	if #windows == 0 then
		ctx.setStatus("Select a window (ZombieWindow) first", true)
		return
	end
	local spawns = spawnParts(Maps.Current() or workspace)
	local ok, why = History.Record(auto and "Glacier: window faces by itself" or "Glacier: flip window", function()
		for _, w in ipairs(windows) do
			if auto then
				w:SetAttribute("Outside", nil)
			else
				local out = outOf(w, spawns)
				if out:Dot(frontOf(w)) >= 0 then
					w:SetAttribute("Outside", "Back")
				else
					w:SetAttribute("Outside", "Front")
				end
			end
		end
	end)
	if not ok then
		ctx.setStatus("Could not: " .. tostring(why), true)
		return
	end
	pcall(refreshArrows)
	local n = #windows == 1 and windows[1].Name or (#windows .. " windows")
	if auto then
		ctx.setStatus(n .. ": the game decides which side is out again (the arrow shows it)")
	else
		ctx.setStatus(n .. " flipped: zombies come from the side the arrow points to")
	end
end

function MapMaker.Check(map)
	local out = {}
	local function say(text, parts, bad)
		table.insert(out, { text = text, parts = parts or {}, bad = bad ~= false })
	end
	local spawnsAny = inMap(map, "spawn_any")
	local spawns = inMap(map, "ZombieSpawn")
	local windows = inMap(map, "ZombieWindow")
	local doors = inMap(map, "ZombieDoor")
	if #spawnsAny == 0 then say("No player spawn (spawn_any): players have nowhere to start") end
	if #spawns == 0 then say("No zombie spawn: the game won't list this map") end

	-- Zones: Start, and what each door opens.
	local zones = { Start = true }
	for _, d in ipairs(doors) do
		local opens = tostring(d:GetAttribute("Opens") or "")
		local any = false
		for name in string.gmatch(opens, "[^,]+") do
			name = string.gsub(name, "^%s*(.-)%s*$", "%1")
			if name ~= "" then
				zones[name] = true
				any = true
			end
		end
		if not any then
			say(d.Name .. ": a door that opens no zone (Opens)", { d })
		end
	end

	local byName = {}
	for _, w in ipairs(windows) do byName[w.Name] = w end
	local used = {}
	for _, s in ipairs(spawns) do
		local zone = tostring(s:GetAttribute("Zone") or "Start")
		if not zones[zone] then
			say(("%s is in zone %s, which no door opens: its zombies never come"):format(s.Name, zone), { s })
		end
		local named = tostring(s:GetAttribute("Window") or "")
		if named ~= "" then
			for name in string.gmatch(named, "[^,]+") do
				name = string.match(name, "^%s*(.-)%s*$")
				if byName[name] then
					used[byName[name]] = true
				else
					say(("%s names window %s, which isn't in the map"):format(s.Name, name), { s })
				end
			end
		elseif s:GetAttribute("Dig") ~= true then
			-- (The nearest window, as the game picks it.)
			local best, bestD = nil, math.huge
			for _, w in ipairs(windows) do
				local d = (w.Position - s.Position).Magnitude
				if d < bestD then best, bestD = w, d end
			end
			if best then used[best] = true end
		end
	end
	for _, w in ipairs(windows) do
		if not used[w] then say(w.Name .. ": no zombie spawn uses this window, so nothing comes through it", { w }) end
		local zone = tostring(w:GetAttribute("Zone") or "Start")
		if not zones[zone] then say(("%s is in zone %s, which no door opens"):format(w.Name, zone), { w }) end
	end

	local guns = weaponNames()
	for _, b in ipairs(inMap(map, "ZombieWallBuy")) do
		local weapon = tostring(b:GetAttribute("Weapon") or "")
		if weapon == "" then
			say(b.Name .. ": a wall buy with no Weapon", { b })
		elseif not guns[string.lower(weapon)] then
			say(("%s sells %s, which no installed pack has"):format(b.Name, weapon), { b })
		end
	end
	local perkIds = {}
	for _, p in ipairs(PERKS) do perkIds[p.id] = true end
	local seen = {}
	for _, p in ipairs(inMap(map, "ZombiePerk")) do
		local id = string.lower(tostring(p:GetAttribute("Perk") or ""))
		if not perkIds[id] then
			say(("%s: no such perk (%s)"):format(p.Name, id), { p })
		elseif seen[id] then
			say(("Two %s machines: %s and %s"):format(id, seen[id].Name, p.Name), { seen[id], p }, false)
		else
			seen[id] = p
		end
	end

	-- What there is, for a glance.
	local zoneList = {}
	for z in pairs(zones) do table.insert(zoneList, z) end
	table.sort(zoneList)
	say(("%d player spawn%s, %d zombie spawn%s, %d window%s, %d door%s; zones %s"):format(
		#spawnsAny, #spawnsAny == 1 and "" or "s", #spawns, #spawns == 1 and "" or "s",
		#windows, #windows == 1 and "" or "s", #doors, #doors == 1 and "" or "s",
		table.concat(zoneList, ", ")), nil, false)
	return out
end

--=====================================================================
-- THE SECTION
--=====================================================================

local function textBox(row, value, width, set)
	local box = UI.TextBox(row, "", UDim.new(0, width))
	box.Text = tostring(value or "")
	box.FocusLost:Connect(function()
		set(string.match(box.Text, "^%s*(.-)%s*$"))
	end)
	return box
end

-- gunNames: the installed guns' module names, for the wall buy's choice.
function MapMaker.Render(body, ctx, gunNames)
	UI, History, Maps = ctx.UI, ctx.History, ctx.Maps
	local sec = UI.Section(body, "Make a map", false)
	local map = Maps.Current()
	UI.Label(sec, map and ("Building " .. map.Name .. ". Pieces go where the camera looks, into this map (or the folder selected). Ctrl+Z undoes each.")
		or "No map open. Make a new one here, or open one in Dev Tools > Maps.", { small = true, dim = true })

	local r0 = UI.Row(sec)
	UI.Label(r0, "New map", { width = UDim.new(0, 90) })
	textBox(r0, state.newName, 150, function(v) state.newName = v end)
	UI.Button(r0, "Create map", function() MapMaker.NewMap(ctx) end, { width = 110, kind = "go" })

	-- ---- zones ----
	local rz = UI.Row(sec)
	UI.Label(rz, "Zone", { width = UDim.new(0, 90) })
	textBox(rz, state.zone, 110, function(v)
		if v ~= "" then state.zone = v end
		ctx.rebuild()
	end)
	UI.Label(rz, "new windows and spawns belong here", { small = true, dim = true, width = UDim.new(1, -220) })
	if map then
		local zones = { Start = true }
		for _, d in ipairs(inMap(map, "ZombieDoor")) do
			for o in string.gmatch(tostring(d:GetAttribute("Opens") or ""), "[^,]+") do
				o = string.gsub(o, "^%s*(.-)%s*$", "%1")
				if o ~= "" then zones[o] = true end
			end
		end
		local list = {}
		for z in pairs(zones) do table.insert(list, z) end
		table.sort(list)
		if #list > 1 then
			local rq = UI.Row(sec)
			for _, z in ipairs(list) do
				UI.Button(rq, z, function() state.zone = z ctx.rebuild() end,
					{ width = 90, kind = (z == state.zone) and "go" or nil })
			end
		end
	end

	-- ---- the way in ----
	UI.Label(sec, "Barricades and doors: stand INSIDE and look at the wall. A plain block wall gets its gap cut for you.", { small = true, dim = true })
	local r1 = UI.Row(sec)
	UI.Button(r1, "Window here", function() MapMaker.Window(ctx) end, { width = 120 })
	UI.Button(r1, "Wall window", function() MapMaker.Window(ctx, true) end, { width = 110 })
	local r1b = UI.Row(sec)
	UI.Button(r1b, "Spawn for window", function() MapMaker.MoreSpawn(ctx) end, { width = 130 })
	UI.Button(r1b, "Dig spawn", function() MapMaker.DigSpawn(ctx) end, { width = 100 })
	-- Which way they face: the arrows, and turning one round.
	MapMaker.ShowArrows(state.arrows)
	local r1c = UI.Row(sec)
	UI.Button(r1c, "Flip selected", function() MapMaker.FlipWindows(ctx, false) end, { width = 110 })
	UI.Button(r1c, "Auto", function() MapMaker.FlipWindows(ctx, true) end, { width = 60 })
	UI.Button(r1c, state.arrows and "Arrows: on" or "Arrows: off", function()
		state.arrows = not state.arrows
		MapMaker.ShowArrows(state.arrows)
		ctx.rebuild()
	end, { width = 100, active = state.arrows })
	UI.Label(sec, "A red arrow points out of each window to the side its zombies come from (amber: set by hand). Wrong way round? Select the window and Flip it; Auto lets the game decide again. Blue: where a teleporter's camera looks. Green: the way you face arriving at its destination. Turn those parts to aim them.", { small = true, dim = true })
	local r2 = UI.Row(sec)
	UI.Button(r2, "Door here", function() MapMaker.Door(ctx) end, { width = 120 })
	UI.Label(r2, "opens", { width = UDim.new(0, 44) })
	textBox(r2, state.opens, 90, function(v) if v ~= "" then state.opens = v end end)
	UI.Label(r2, "for", { width = UDim.new(0, 26) })
	textBox(r2, state.doorCost, 60, function(v) state.doorCost = tonumber(v) or state.doorCost end)
	UI.Label(sec, "A door between two areas names both, by a comma (Yard, Start): whichever side it's bought from, the area you walk into comes alive.",
		{ small = true, dim = true })

	-- ---- buying ----
	local r3 = UI.Row(sec)
	UI.Button(r3, "Wall buy here", function() MapMaker.WallBuy(ctx) end, { width = 120 })
	textBox(r3, state.weapon, 90, function(v) if v ~= "" then state.weapon = v end end)
	UI.Label(r3, "for", { width = UDim.new(0, 26) })
	textBox(r3, state.gunCost, 60, function(v) state.gunCost = tonumber(v) or state.gunCost end)
	if gunNames and #gunNames > 0 then
		UI.Label(sec, "Guns: " .. table.concat(gunNames, ", "), { small = true, dim = true })
	end
	local r4 = UI.Row(sec)
	local perk = PERKS[state.perk] or PERKS[1]
	UI.Button(r4, "Perk machine", function() MapMaker.Perk(ctx) end, { width = 120 })
	UI.Button(r4, perk.label .. "  >", function()
		state.perk = state.perk % #PERKS + 1
		ctx.rebuild()
	end, { width = 130 })
	UI.Button(r4, "Power switch", function() MapMaker.Power(ctx) end, { width = 110 })
	local r5 = UI.Row(sec)
	UI.Button(r5, "Player spawn", function() MapMaker.PlayerSpawn(ctx) end, { width = 120 })
	UI.Label(r5, "(crate, upgrader, traps, teleporters: On the map)", { small = true, dim = true, width = UDim.new(1, -130) })

	-- ---- clips ----
	UI.Label(sec, "Selected parts into invisible walls the game reads:", { small = true, dim = true })
	local r6 = UI.Row(sec)
	UI.Button(r6, "Players only", function() MapMaker.Clip(ctx, "player") end, { width = 110 })
	UI.Button(r6, "NPCs only", function() MapMaker.Clip(ctx, "npc") end, { width = 100 })
	UI.Button(r6, "See-through", function() MapMaker.Clip(ctx, "see") end, { width = 100 })

	-- ---- the check ----
	local r7 = UI.Row(sec)
	UI.Button(r7, "Check this map", function()
		if not map then
			ctx.setStatus("Open a map first", true)
			return
		end
		state.problems = MapMaker.Check(map)
		local bad = 0
		for _, p in ipairs(state.problems) do if p.bad then bad = bad + 1 end end
		ctx.setStatus(bad == 0 and "Nothing wrong found" or (bad .. " thing" .. (bad == 1 and "" or "s") .. " to look at"), bad > 0)
		ctx.rebuild()
	end, { width = 130, kind = "go" })
	for _, p in ipairs(state.problems or {}) do
		UI.Label(sec, (p.bad and "! " or "") .. p.text, { small = true, color = p.bad and "WarningText" or nil, dim = not p.bad })
		if #p.parts > 0 then
			local row = UI.Row(sec)
			UI.Button(row, "Select it", function() Selection:Set(p.parts) end, { width = 90 })
		end
	end
end

return MapMaker
