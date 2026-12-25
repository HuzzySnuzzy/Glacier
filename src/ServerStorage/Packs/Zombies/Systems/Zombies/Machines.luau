-- ModuleScript: Systems/Zombies/Machines (client)
--
-- WHAT THE MYSTERY CRATE AND THE UPGRADER LOOK LIKE AT WORK, drawn on every
-- screen from what the game mode puts on them (Gamemodes/Zombies: Crate,
-- Upgrader). Nothing here crosses the network: the guns shown are this
-- screen's own copies, and the map's machines are never moved for anyone.
--
-- THE CRATE (ZombieCrate, CrateState and the rest):
--   * its lid opens while it rolls and offers, and shuts again: the
--     place's own Open Animation (and Close, if it has one) on an
--     AnimationController (or Humanoid) in it; else a part or model named
--     Lid, turned up about its LidHinge attachment (its yellow arrow), else
--     about its back edge; else a lid made for it, on its top, which a
--     soft light comes up from under.
--   * guns rise out of it one after another, slower and slower, at its
--     WeaponSpot attachment (lying along its yellow arrow), else over its
--     middle along its long side; then the one it settled on floats there,
--     sinking back in as the time to take it runs out (an upgrade in the
--     camo it will have: CrateCamo). Idle, it shows nothing.
--
-- THE UPGRADER (ZombieUpgrader, UpgradeState and the rest): the gun slides
-- from GunIn into GunInside, is gone while it works, slides out from
-- GunInside to GunOut (else GunIn) upgraded, in its camo and a light of that
-- colour (UpgradeCamo), and waits there, bobbing,
-- sliding back in over its last seconds. Without those attachments: out of
-- the machine's Front face, at its middle, lying across it.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local Workspace         = game:GetService("Workspace")

local ItemRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))
local GameClock    = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local Gunsmith     = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Gunsmith"))
local ModelAxis    = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ModelAxis"))

local Machines = {}

local LID_ANGLE = math.rad(105)   -- how far a lid opens
local LID_TIME = 0.45             -- seconds it takes
local RISE = 1.6                  -- studs over the top the guns float
local GLOW = Color3.fromRGB(120, 200, 255)
local UPGRADE_GLOW = Color3.fromRGB(150, 70, 255)

local function sharedNow() return GameClock.Shared() end   -- (the crate and the upgrader say when in it)
local function smooth(a) a = math.clamp(a, 0, 1) return a * a * (3 - 2 * a) end

local fxFolder = nil
local function folder()
	if fxFolder and fxFolder.Parent then return fxFolder end
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "ZombiesMachineFX"
	fxFolder.Parent = Workspace
	return fxFolder
end

local function partsOf(inst)
	local out = {}
	if inst:IsA("BasePart") then table.insert(out, inst) end
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then table.insert(out, d) end
	end
	return out
end

local function boxOf(inst)
	if inst:IsA("BasePart") then return inst.CFrame, inst.Size end
	return inst:GetBoundingBox()
end

local function attachmentIn(inst, name)
	local a = inst:FindFirstChild(name, true)
	return (a and a:IsA("Attachment")) and a or nil
end

--=====================================================================
-- THE GUNS SHOWN: this screen's own copies, kept and used again
--=====================================================================

local guns = {}      -- [class .. camo] = { model, fix, centre }
local missing = {}   -- [class .. camo] = os.clock() it was last looked for and not there

local function gunOf(class, camo)
	if type(class) ~= "string" or class == "" then return nil end
	local key = class .. "#" .. tostring(camo or "")
	local g = guns[key]
	if g then return g end
	-- Not there (yet: an upgrade made this moment can reach this screen just
	-- after its name does): looked for again a second later.
	if missing[key] and os.clock() - missing[key] < 1 then return nil end
	local template = nil
	pcall(function() template = ItemRegistry.HeldModel(class) end)
	if not template then
		missing[key] = os.clock()
		return nil
	end
	missing[key] = nil
	local model = template:Clone()
	local drop = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") then table.insert(drop, d) end
	end
	for _, d in ipairs(drop) do d:Destroy() end
	for _, p in ipairs(partsOf(model)) do
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	end
	if camo then pcall(Gunsmith.ApplyCamo, model, camo) end
	-- Laid along a CFrame's X (its RightVector), centred on it.
	local fix = ModelAxis.Fix(model, Vector3.xAxis)
	local boxCF = ModelAxis.Box(model)
	local centre = model:GetPivot():ToObjectSpace(boxCF).Position
	g = { model = model, fix = fix, centre = centre }
	guns[key] = g
	return g
end

-- The gun with its middle at `at`, lying along at's RightVector.
local function place(g, at)
	local turn = at.Rotation * g.fix
	g.model:PivotTo(CFrame.new(at.Position - turn:VectorToWorldSpace(g.centre)) * turn)
	if g.model.Parent ~= folder() then g.model.Parent = folder() end
end

local function park(g)
	if g and g.model.Parent then g.model.Parent = nil end
end

--=====================================================================
-- THE CRATE
--=====================================================================

local crates = {}   -- [inst] = record

-- The lid: its animations, its own lid part, or one made for it.
local function lidFor(rec)
	local inst = rec.inst
	-- Its own animations.
	local controller = inst:FindFirstChildWhichIsA("AnimationController", true) or inst:FindFirstChildWhichIsA("Humanoid", true)
	local openAnim = inst:FindFirstChild("Open", true)
	if controller and openAnim and openAnim:IsA("Animation") then
		local animator = controller:FindFirstChildOfClass("Animator")
		if not animator then
			animator = Instance.new("Animator")
			animator.Parent = controller
		end
		local okO, open = pcall(function() return animator:LoadAnimation(openAnim) end)
		if okO and open then
			open.Looped = false
			local closeAnim = inst:FindFirstChild("Close", true)
			local close = nil
			if closeAnim and closeAnim:IsA("Animation") then
				local okC, t = pcall(function() return animator:LoadAnimation(closeAnim) end)
				if okC then close = t end
			end
			rec.tracks = { open = open, close = close }
			return
		end
	end
	-- Its own lid, turned up about its hinge.
	local lid = inst:FindFirstChild("Lid", true)
	if lid and (lid:IsA("BasePart") or lid:IsA("Model")) then
		local closed = lid:GetPivot()
		local hingeAtt = attachmentIn(lid, "LidHinge") or attachmentIn(inst, "LidHinge")
		local hinge, axis
		if hingeAtt then
			hinge, axis = hingeAtt.WorldCFrame, Vector3.xAxis
		else
			local cf, size = boxOf(lid)
			if size.X >= size.Z then
				hinge, axis = cf * CFrame.new(0, 0, size.Z / 2), Vector3.xAxis
			else
				hinge, axis = cf * CFrame.new(size.X / 2, 0, 0), -Vector3.zAxis
			end
		end
		rec.lid = { inst = lid, hinge = hinge, axis = axis, rel = hinge:ToObjectSpace(closed) }
		return
	end
	-- None: a lid made for it, the box's own colour, on its top -- and a
	-- dark inside under it that a light comes up from.
	local cf, size = boxOf(inst)
	local look = inst:IsA("BasePart") and inst or nil
	if not look then
		local biggest = 0
		for _, p in ipairs(partsOf(inst)) do
			local v = p.Size.X * p.Size.Y * p.Size.Z
			if v > biggest then look, biggest = p, v end
		end
	end
	local made = Instance.new("Part")
	made.Name = "CrateLid"
	made.Size = Vector3.new(size.X + 0.12, 0.22, size.Z + 0.12)
	made.Anchored, made.CanCollide, made.CanQuery, made.CanTouch = true, false, false, false
	made.Color = look and look.Color or Color3.fromRGB(120, 86, 52)
	made.Material = look and look.Material or Enum.Material.WoodPlanks
	local top = cf * CFrame.new(0, size.Y / 2 + 0.11, 0)
	made.CFrame = top
	local inside = Instance.new("Part")
	inside.Name = "CrateInside"
	inside.Size = Vector3.new(math.max(size.X - 0.3, 0.2), 0.04, math.max(size.Z - 0.3, 0.2))
	inside.Anchored, inside.CanCollide, inside.CanQuery, inside.CanTouch = true, false, false, false
	inside.Color = Color3.fromRGB(12, 12, 16)
	inside.Material = Enum.Material.SmoothPlastic
	inside.CFrame = cf * CFrame.new(0, size.Y / 2 + 0.02, 0)
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness, light.Shadows = GLOW, 10, 0, false
	light.Parent = inside
	local hinge, axis
	if size.X >= size.Z then
		hinge, axis = top * CFrame.new(0, 0, size.Z / 2), Vector3.xAxis
	else
		hinge, axis = top * CFrame.new(size.X / 2, 0, 0), -Vector3.zAxis
	end
	rec.made = { lid = made, inside = inside, light = light }
	rec.lid = { inst = made, hinge = hinge, axis = axis, rel = hinge:ToObjectSpace(top) }
end

local function crateRecord(inst)
	local rec = crates[inst]
	if rec then return rec end
	rec = { inst = inst, open = 0, state = nil, gun = nil, nextSwap = 0 }
	crates[inst] = rec
	pcall(lidFor, rec)
	return rec
end

local function dropCrate(inst)
	local rec = crates[inst]
	if not rec then return end
	park(rec.gun)
	if rec.made then
		rec.made.lid:Destroy()
		rec.made.inside:Destroy()
	elseif rec.lid and rec.lid.inst.Parent then
		pcall(function() rec.lid.inst:PivotTo(rec.lid.hinge * rec.lid.rel) end)
	end
	crates[inst] = nil
end

-- Where the guns float: its WeaponSpot, else over its middle along its long side.
local function spotOf(rec)
	if rec.spotAtt == nil then rec.spotAtt = attachmentIn(rec.inst, "WeaponSpot") or false end
	local att = rec.spotAtt
	if att and att.Parent then return att.WorldCFrame end
	local cf, size = boxOf(rec.inst)
	local along = size.X >= size.Z and cf.RightVector or cf.LookVector
	local pos = cf.Position + Vector3.new(0, size.Y / 2 + RISE, 0)
	return CFrame.fromMatrix(pos, along, Vector3.yAxis)
end

local function stepCrate(rec, dt, now)
	local inst = rec.inst
	local state = inst:GetAttribute("CrateState")
	local at = tonumber(inst:GetAttribute("CrateAt")) or now
	local open = state == "rolling" or state == "offer"
	-- The lid.
	if state ~= rec.state then
		local was = rec.state
		rec.state = state
		if rec.tracks then
			if open and not (was == "rolling" or was == "offer") then
				if rec.tracks.close then rec.tracks.close:Stop(0.1) end
				rec.tracks.open:Play(0.1)
			elseif not open and (was == "rolling" or was == "offer") then
				if rec.tracks.close then
					rec.tracks.open:Stop(0.2)
					rec.tracks.close:Play(0.1)
				else
					rec.tracks.open:Stop(0.4)
				end
			end
		end
		rec.nextSwap = 0
	end
	local want = open and 1 or 0
	local step = dt / LID_TIME
	rec.open = rec.open < want and math.min(rec.open + step, want) or math.max(rec.open - step, want)
	-- Turned only while it moves (shut and still, it is left alone).
	if rec.lid and rec.lid.inst.Parent and rec.open ~= rec.posed then
		rec.posed = rec.open
		local l = rec.lid
		local pose = l.hinge * CFrame.fromAxisAngle(l.axis, LID_ANGLE * smooth(rec.open)) * l.rel
		pcall(function() l.inst:PivotTo(pose) end)
	end
	if rec.made then
		local here = state ~= "away" and state ~= nil
		local hidden = here and 0 or 1
		rec.made.lid.Transparency = hidden
		rec.made.inside.Transparency = hidden
		if rec.made.lid.Parent ~= folder() then
			rec.made.lid.Parent = folder()
			rec.made.inside.Parent = folder()
		end
		rec.made.light.Brightness = 1.6 * smooth(rec.open)
	end

	-- The guns.
	local spot = spotOf(rec)
	local show, rise = nil, 0
	if state == "rolling" then
		local roll = math.max(tonumber(inst:GetAttribute("CrateRoll")) or 3.6, 0.1)
		local p = math.clamp((now - at) / roll, 0, 1)
		if now >= rec.nextSwap then
			local list = string.split(tostring(inst:GetAttribute("CrateGuns") or ""), ",")
			local pickFrom = {}
			for _, c in ipairs(list) do
				if c ~= "" and c ~= rec.lastShown then table.insert(pickFrom, c) end
			end
			rec.lastShown = pickFrom[1] and pickFrom[math.random(1, #pickFrom)] or list[1]
			-- Slower and slower as it settles.
			rec.nextSwap = now + 0.07 + 0.3 * p * p
		end
		show = rec.lastShown and gunOf(rec.lastShown)
		rise = -1.1 + 1.1 * smooth(p * 1.4)
	elseif state == "offer" then
		local offer = math.max(tonumber(inst:GetAttribute("CrateOffer")) or 10, 0.1)
		local p = math.clamp((now - at) / offer, 0, 1)
		show = gunOf(inst:GetAttribute("CrateGun"), inst:GetAttribute("CrateCamo"))
		-- Floats, then sinks back in over the second half.
		rise = -1.3 * smooth((p - 0.45) / 0.55) + 0.06 * math.sin(now * 2.4)
	end
	if show ~= rec.gun then
		park(rec.gun)
		rec.gun = show
	end
	if show then
		local sway = CFrame.Angles(0, math.sin(now * 1.3) * 0.12, 0)
		place(show, spot * CFrame.new(0, rise, 0) * sway)
	end
end

--=====================================================================
-- THE UPGRADER
--=====================================================================

local machines = {}   -- [inst] = { inst, gun, glow }

local function pointsOf(rec)
	local inst = rec.inst
	if not rec.points then
		local gunIn = attachmentIn(inst, "GunIn")
		rec.points = { inside = attachmentIn(inst, "GunInside") or false, gunIn = gunIn or false,
			gunOut = attachmentIn(inst, "GunOut") or gunIn or false }
	end
	local cf, size = boxOf(inst)
	local inside, gunIn, gunOut = rec.points.inside or nil, rec.points.gunIn or nil, rec.points.gunOut or nil
	-- Without them: out of its Front face, at its middle, lying across it.
	local across = CFrame.fromMatrix(cf.Position, cf.RightVector, cf.UpVector)
	local defIn = across + cf.LookVector * (size.Z / 2 + 0.8)
	return gunIn and gunIn.WorldCFrame or defIn,
		inside and inside.WorldCFrame or across,
		gunOut and gunOut.WorldCFrame or defIn
end

local function stepMachine(rec, now)
	local inst = rec.inst
	local state = inst:GetAttribute("UpgradeState")
	local at = tonumber(inst:GetAttribute("UpgradeAt")) or now
	local slide = math.max(tonumber(inst:GetAttribute("UpgradeSlide")) or 1.2, 0.1)
	local show, where = nil, nil
	if state == "in" or state == "out" or state == "ready" then
		local gunIn, inside, gunOut = pointsOf(rec)
		show = gunOf(inst:GetAttribute("UpgradeGun"), inst:GetAttribute("UpgradeCamo"))
		if state == "in" then
			where = gunIn:Lerp(inside, smooth((now - at) / slide))
		elseif state == "out" then
			where = inside:Lerp(gunOut, smooth((now - at) / slide))
		else
			-- Waiting: a gentle bob, and back in over its last few seconds.
			local left = (tonumber(inst:GetAttribute("UpgradeUntil")) or (now + 30)) - now
			local back = smooth(1 - left / 5)
			where = gunOut:Lerp(inside, back * 0.85) * CFrame.new(0, 0.05 * math.sin(now * 2.2), 0)
		end
	end
	if show ~= rec.gun then
		park(rec.gun)
		rec.gun = show
	end
	if show and where then place(show, where) end
	-- A glow on it once it is upgraded.
	local lit = show ~= nil and inst:GetAttribute("UpgradeUpgraded") == true
	if lit and not rec.glow then
		local p = Instance.new("Part")
		p.Name = "UpgradeGlow"
		p.Size = Vector3.new(0.2, 0.2, 0.2)
		p.Transparency = 1
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		local l = Instance.new("PointLight")
		local camo = Gunsmith.Camo(inst:GetAttribute("UpgradeCamo"))
		l.Color = camo and Gunsmith.Colour(camo.def.fxColor or camo.def.color, UPGRADE_GLOW) or UPGRADE_GLOW
		l.Range, l.Brightness, l.Shadows = 8, 1.4, false
		l.Parent = p
		p.Parent = folder()
		rec.glow = p
	elseif not lit and rec.glow then
		rec.glow:Destroy()
		rec.glow = nil
	end
	if rec.glow and where then rec.glow.CFrame = CFrame.new(where.Position) end
end

--=====================================================================
-- START
--=====================================================================

function Machines.Start()
	local function watch(tag, add, remove)
		for _, inst in ipairs(CollectionService:GetTagged(tag)) do add(inst) end
		CollectionService:GetInstanceAddedSignal(tag):Connect(add)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(remove)
	end
	watch("ZombieCrate", function(inst)
		if inst:IsDescendantOf(Workspace) then crateRecord(inst) end
	end, dropCrate)
	watch("ZombieUpgrader", function(inst)
		if inst:IsDescendantOf(Workspace) then machines[inst] = machines[inst] or { inst = inst } end
	end, function(inst)
		local rec = machines[inst]
		if rec then
			park(rec.gun)
			if rec.glow then rec.glow:Destroy() end
			machines[inst] = nil
		end
	end)
	RunService.RenderStepped:Connect(function(dt)
		local now = sharedNow()
		for inst, rec in pairs(crates) do
			if not inst.Parent then
				dropCrate(inst)
			elseif inst:GetAttribute("CrateState") ~= nil or rec.open > 0 or rec.gun then
				local ok, err = pcall(stepCrate, rec, dt, now)
				if not ok then
					warn("[Zombies] a crate's look stopped: " .. tostring(err))
					dropCrate(inst)
				end
			end
		end
		for inst, rec in pairs(machines) do
			if not inst.Parent then
				park(rec.gun)
				machines[inst] = nil
			elseif inst:GetAttribute("UpgradeState") ~= nil or rec.gun then
				local ok, err = pcall(stepMachine, rec, now)
				if not ok then warn("[Zombies] the upgrader's look stopped: " .. tostring(err)) end
			end
		end
	end)
end

return Machines
