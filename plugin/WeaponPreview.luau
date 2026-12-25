-- ModuleScript: WeaponPreview
--
-- THE WEAPONS TAB'S PICTURE: a weapon where the game would put it, without
-- pressing Play.
--
--   Eyes   what you see: the viewmodel's arms and the weapon, from the
--          camera, at the player's default viewmodel settings (read off
--          the engine's Config) plus the weapon's own viewmodelOffset. Your head and torso, faint, for
--          where they are.
--   Side   the same, seen from beside you -- drag to turn round it, the
--          wheel to come closer: how the arms and the gun sit against your
--          head and torso.
--   Body   the third-person body holding it, as others see you: the arms
--          moved by bodyOffset / bodyOffsetRight / bodyOffsetLeft the way
--          the game moves them (each shoulder's C0, in the torso's space).
--   Holster  the body from behind with the weapon where it sits carried but
--          not held -- slung on the back, on a hip (its `holster` spot,
--          moved by holsterOffset), as BodyGear puts it in the game.
--
-- POSED FROM THE WEAPON'S OWN ANIMATIONS, read keyframe by keyframe
-- (KeyframeSequenceProvider) and laid on the joints here: the arms are where
-- the Idle -- or Reload, or Fire -- puts them, at any moment of it. Nothing
-- plays: Studio does not run animations while editing, so every part is
-- anchored and placed by hand, joint by joint, the way the engine's
-- joints would place it. Easing between keyframes is read as straight
-- lines.
--
-- The rigs are the place's own (ReplicatedStorage.GlacierAssets.R6Rig and .viewmodel),
-- copied; a box R6 body when there is none.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GearPoints = require(script.Parent.GearPoints)

local Preview = {}
Preview.__index = Preview
Preview.GearPoints = GearPoints

-- WHERE THE GAME PUTS THE VIEWMODEL, and how wide it looks: the cvars'
-- defaults (viewmodel_offset_*, vm_pitch / yaw / roll, fov), read from the
-- engine's Config as it is written -- Player/Visuals places it so.
local function configDefaults()
	local out = { viewmodel_offset_x = -0.8, viewmodel_offset_y = -1.5, viewmodel_offset_z = 0.25,
		vm_pitch = 0, vm_yaw = 0, vm_roll = 0, fov = 80 }
	local modules = ReplicatedStorage:FindFirstChild("GlacierModules")
	local config = modules and modules:FindFirstChild("Config")
	local ok, text = pcall(function() return config and config.Source end)
	if ok and type(text) == "string" then
		for name in pairs(out) do
			out[name] = tonumber(string.match(text, 'Define%("' .. name .. '",%s*(%-?[%d%.]+)')) or out[name]
		end
	end
	return out
end
Preview.Defaults = configDefaults

local EYE = CFrame.new(0, 0.15, -0.35)  -- the camera, from the head's centre: about where the eyes are

--=====================================================================
-- RIGS
--=====================================================================

-- The standard R6 joints, for a body built from boxes.
local R6_PARTS = {
	{ "HumanoidRootPart", Vector3.new(2, 2, 1), true },
	{ "Torso", Vector3.new(2, 2, 1) },
	{ "Head", Vector3.new(2, 1, 1) },
	{ "Right Arm", Vector3.new(1, 2, 1) },
	{ "Left Arm", Vector3.new(1, 2, 1) },
	{ "Right Leg", Vector3.new(1, 2, 1) },
	{ "Left Leg", Vector3.new(1, 2, 1) },
}
local function cf(...) return CFrame.new(...) end
local R6_JOINTS = {
	{ "RootJoint", "HumanoidRootPart", "Torso", cf(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0), cf(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0) },
	{ "Neck", "Torso", "Head", cf(0, 1, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0), cf(0, -0.5, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0) },
	{ "Right Shoulder", "Torso", "Right Arm", cf(1, 0.5, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0), cf(-0.5, 0.5, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0) },
	{ "Left Shoulder", "Torso", "Left Arm", cf(-1, 0.5, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0), cf(0.5, 0.5, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0) },
	{ "Right Hip", "Torso", "Right Leg", cf(1, -1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0), cf(0.5, 1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0) },
	{ "Left Hip", "Torso", "Left Leg", cf(-1, -1, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0), cf(-0.5, 1, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0) },
}

local function boxRig()
	local model = Instance.new("Model")
	model.Name = "Body"
	local parts = {}
	for _, p in ipairs(R6_PARTS) do
		local part = Instance.new("Part")
		part.Name = p[1]
		part.Size = p[2]
		part.Color = Color3.fromRGB(196, 158, 120)
		part.Transparency = p[3] and 1 or 0
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = model
		parts[p[1]] = part
	end
	parts.Torso.Color = Color3.fromRGB(70, 90, 120)
	model.PrimaryPart = parts.HumanoidRootPart
	for _, j in ipairs(R6_JOINTS) do
		local m = Instance.new("Motor6D")
		m.Name = j[1]
		m.Part0 = parts[j[2]]
		m.Part1 = parts[j[3]]
		m.C0 = j[4]
		m.C1 = j[5]
		m.Parent = parts[j[2]]
	end
	return model
end

-- A copy of a rig with its joints taken out and recorded, every part
-- anchored: { model, root, parts = {name = part}, joints = { {part0,
-- part1, C0, C1, name, kind} }, rootToPivot }. kind "motor" takes a pose;
-- "rigid" (a weld) is a fixed offset.
local function prepare(template)
	local model = template:Clone()
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Script") or d:IsA("LocalScript") then d:Destroy() end
	end
	local root = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("Torso")
		or model:FindFirstChildWhichIsA("BasePart", true)
	local joints = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Motor6D") or d:IsA("Weld") or d:IsA("ManualWeld") or d:IsA("Snap") then
			if d.Part0 and d.Part1 and d.Part0:IsDescendantOf(model) and d.Part1:IsDescendantOf(model) then
				table.insert(joints, { part0 = d.Part0, part1 = d.Part1, C0 = d.C0, C1 = d.C1, name = d.Name,
					kind = d:IsA("Motor6D") and "motor" or "rigid" })
			end
		elseif d:IsA("WeldConstraint") and d.Part0 and d.Part1 then
			table.insert(joints, { part0 = d.Part0, part1 = d.Part1, C0 = d.Part0.CFrame:ToObjectSpace(d.Part1.CFrame),
				C1 = CFrame.identity, name = d.Name, kind = "rigid" })
		end
	end
	local rootToPivot = root and root.CFrame:ToObjectSpace(model:GetPivot()) or CFrame.identity
	local rest = {}   -- every part where it sits from the root, for parts no joint reaches
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and root then rest[d] = root.CFrame:ToObjectSpace(d.CFrame) end
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("JointInstance") or d:IsA("WeldConstraint") or d:IsA("Constraint") then d:Destroy() end
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CastShadow = false
		end
		if d:IsA("Humanoid") then
			d.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			d.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		end
	end
	local parts = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and parts[d.Name] == nil then parts[d.Name] = d end
	end
	return { model = model, root = root, parts = parts, joints = joints, rootToPivot = rootToPivot, rest = rest }
end

-- Every part placed from the root: Part1 = Part0 * C0 * pose * C1^-1,
-- through each joint in turn (welds backwards too). c0 overrides a
-- joint's C0 by the name of the part it moves (a body offset).
local function solve(rig, rootCF, poses, c0)
	if not rig.root then return end
	rig.root.CFrame = rootCF
	local placed = { [rig.root] = true }
	local progress = true
	while progress do
		progress = false
		for _, j in ipairs(rig.joints) do
			if placed[j.part0] and not placed[j.part1] then
				local t = CFrame.identity
				if j.kind == "motor" and poses and poses[j.part1.Name] then t = poses[j.part1.Name] end
				local base = (c0 and c0[j.part1.Name]) or j.C0
				j.part1.CFrame = j.part0.CFrame * base * t * j.C1:Inverse()
				placed[j.part1] = true
				progress = true
			elseif placed[j.part1] and not placed[j.part0] and j.kind == "rigid" then
				j.part0.CFrame = j.part1.CFrame * j.C1 * j.C0:Inverse()
				placed[j.part0] = true
				progress = true
			end
		end
	end
	for part, rel in pairs(rig.rest) do
		if not placed[part] then part.CFrame = rootCF * rel end
	end
end

-- The rig's root for its model pivot to be at `pivot`.
local function rootFor(rig, pivot)
	return pivot * rig.rootToPivot:Inverse()
end

--=====================================================================
-- ANIMATIONS, AS POSES
--=====================================================================

local sequences = {}   -- [id] = { keyframes = { {time, poses = {name = CFrame}} }, length } | false (would not load) | "loading"

local function flatten(pose, into)
	for _, child in ipairs(pose:GetChildren()) do
		if child:IsA("Pose") then
			if child.Weight > 0 then into[child.Name] = child.CFrame end
			flatten(child, into)
		end
	end
end

local loadSequence   -- (below)

-- An animation's events ({ name, time }), if it has been read; nil while
-- it is being read -- `onRead` is called once it has.
function Preview.EventsOf(id, onRead)
	if not id then return {} end
	local cached = sequences[id]
	if cached ~= nil and cached ~= "loading" then return cached and cached.events or {} end
	loadSequence(id, function() if onRead then onRead() end end)
	return nil
end

-- Read again next time: an animation published over (the same id), whose
-- events or poses have changed since this session read it.
function Preview.Forget(id)
	if id and sequences[id] ~= "loading" then sequences[id] = nil end
end

function loadSequence(id, done)
	local cached = sequences[id]
	if cached ~= nil and cached ~= "loading" then done(cached) return end
	if cached == "loading" then return end
	sequences[id] = "loading"
	task.spawn(function()
		local ok, kfs = pcall(function()
			return game:GetService("KeyframeSequenceProvider"):GetKeyframeSequenceAsync(id)
		end)
		local result = false
		if ok and kfs then
			local frames = {}
			-- Its EVENTS too (Animation Editor: Add Animation Event -- a
			-- KeyframeMarker), and named keyframes: what a weapon's shells
			-- (and anything else) can wait for.
			local events, seen = {}, {}
			for _, kf in ipairs(kfs:GetKeyframes()) do
				local poses = {}
				flatten(kf, poses)
				table.insert(frames, { time = kf.Time, poses = poses })
				local okMarkers, markers = pcall(function() return kf:GetMarkers() end)
				for _, m in ipairs(okMarkers and markers or {}) do
					if not seen[m.Name] then
						seen[m.Name] = true
						table.insert(events, { name = m.Name, time = kf.Time })
					end
				end
				if kf.Name ~= "Keyframe" and kf.Name ~= "" and not seen[kf.Name] then
					seen[kf.Name] = true
					table.insert(events, { name = kf.Name, time = kf.Time, keyframe = true })
				end
			end
			table.sort(frames, function(a, b) return a.time < b.time end)
			table.sort(events, function(a, b) return a.time < b.time end)
			local length = (#frames > 0) and frames[#frames].time or 0
			result = { keyframes = frames, length = length, looped = kfs.Loop, events = events }
			kfs:Destroy()
		end
		sequences[id] = result
		done(result)
	end)
end

-- The pose of each joint at time t: each part's last keyed value at or
-- before t, eased straight toward its next one.
local function posesAt(seq, t)
	local out = {}
	if not seq or #seq.keyframes == 0 then return out end
	local frames = seq.keyframes
	local names = {}
	for _, f in ipairs(frames) do
		for name in pairs(f.poses) do names[name] = true end
	end
	for name in pairs(names) do
		local before, after = nil, nil
		for _, f in ipairs(frames) do
			local p = f.poses[name]
			if p then
				if f.time <= t then
					before = f
				elseif not after then
					after = f
				end
			end
		end
		if before and after and after.time > before.time then
			local a = (t - before.time) / (after.time - before.time)
			out[name] = before.poses[name]:Lerp(after.poses[name], math.clamp(a, 0, 1))
		elseif before then
			out[name] = before.poses[name]
		elseif after then
			out[name] = after.poses[name]
		end
	end
	return out
end

--=====================================================================
-- THE VIEW
--=====================================================================

function Preview.new(parent, height)
	local self = setmetatable({}, Preview)
	local frame = Instance.new("ViewportFrame")
	frame.Name = "WeaponPreview"
	frame.Size = UDim2.new(1, 0, 0, height or 260)
	frame.BackgroundColor3 = Color3.fromRGB(38, 42, 50)
	frame.BorderSizePixel = 0
	frame.Ambient = Color3.fromRGB(150, 150, 160)
	frame.LightColor = Color3.fromRGB(255, 250, 240)
	frame.LightDirection = Vector3.new(-0.5, -1, -0.6)
	frame.LayoutOrder = 1
	frame.Parent = parent
	local world = Instance.new("WorldModel")
	world.Parent = frame
	local cam = Instance.new("Camera")
	cam.Parent = frame
	frame.CurrentCamera = cam

	local floor = Instance.new("Part")
	floor.Anchored = true
	floor.Size = Vector3.new(16, 0.2, 16)
	floor.CFrame = CFrame.new(0, -3.1, 0)
	floor.Color = Color3.fromRGB(60, 64, 72)
	floor.Material = Enum.Material.SmoothPlastic
	floor.Parent = world

	local note = Instance.new("TextLabel")
	note.BackgroundTransparency = 1
	note.Size = UDim2.new(1, -8, 0, 16)
	note.Position = UDim2.new(0, 4, 1, -18)
	note.Font = Enum.Font.SourceSans
	note.TextSize = 13
	note.TextColor3 = Color3.fromRGB(200, 205, 215)
	note.TextXAlignment = Enum.TextXAlignment.Left
	note.TextTruncate = Enum.TextTruncate.AtEnd
	note.Text = ""
	note.ZIndex = 2
	note.Parent = frame

	self.frame, self.world, self.cam, self.note = frame, world, cam, note
	local d = configDefaults()
	self.fov = d.fov
	self.vmAt = CFrame.new(d.viewmodel_offset_x, d.viewmodel_offset_y, d.viewmodel_offset_z)
		* CFrame.Angles(math.rad(d.vm_pitch), math.rad(d.vm_yaw), math.rad(d.vm_roll))
	self.view = "eyes"
	self.yaw, self.pitch, self.dist = math.rad(70), math.rad(12), 5.5
	self.time = 0
	self.anim = "Idle"
	self.offsets = { vm = CFrame.identity, both = CFrame.identity, right = CFrame.identity, left = CFrame.identity,
		holster = CFrame.identity }
	self.conns = {}

	-- Drag to turn round, the wheel to come closer (Side and Body).
	local dragging, last = false, nil
	table.insert(self.conns, frame.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.MouseButton2 then
			dragging, last = true, input.Position
		end
	end))
	table.insert(self.conns, frame.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.MouseButton2 then
			dragging = false
		end
	end))
	table.insert(self.conns, frame.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement and dragging and last then
			local d = input.Position - last
			last = input.Position
			if self.view ~= "eyes" then
				self.yaw = self.yaw - d.X * 0.01
				self.pitch = math.clamp(self.pitch + d.Y * 0.01, -1.4, 1.4)
				self:placeCamera()
			end
		elseif input.UserInputType == Enum.UserInputType.MouseWheel then
			self.dist = math.clamp(self.dist * (input.Position.Z > 0 and 0.88 or 1.14), 1.5, 30)
			self:placeCamera()
		end
	end))
	table.insert(self.conns, frame.Destroying:Connect(function() self:Destroy() end))
	return self
end

function Preview:Destroy()
	if self.dead then return end
	self.dead = true
	for _, c in ipairs(self.conns) do c:Disconnect() end
	if self.loop then self.loop:Disconnect() end
	self.conns = {}
end

function Preview:SetNote(text)
	self.note.Text = text or ""
end

-- The weapon: its module's stats (a table), and its model (or nil).
function Preview:SetWeapon(stats, model)
	self.stats = stats or {}
	for _, r in ipairs({ self.body, self.vm }) do
		if r and r.model then r.model:Destroy() end
	end
	if self.weaponVm then self.weaponVm:Destroy() end
	if self.weaponBody then self.weaponBody:Destroy() end
	self.weaponVm, self.weaponBody = nil, nil

	local assets = ReplicatedStorage:FindFirstChild("GlacierAssets")
	local r6 = (assets and assets:FindFirstChild("R6Rig")) or ReplicatedStorage:FindFirstChild("R6Rig")
	local ok, body = pcall(prepare, (r6 and r6:IsA("Model")) and r6 or boxRig())
	if not ok then body = prepare(boxRig()) end
	self.body = body
	body.model.Parent = self.world

	local vmTemplate = (assets and assets:FindFirstChild("viewmodel")) or ReplicatedStorage:FindFirstChild("viewmodel")
	local okVm, vm = false, nil
	if vmTemplate and vmTemplate:IsA("Model") then okVm, vm = pcall(prepare, vmTemplate) end
	if not okVm or not vm then
		-- The game cuts arms from the R6 rig when the place has no viewmodel;
		-- near enough: the box body's arms with no torso to see.
		vm = prepare(boxRig())
		for name, part in pairs(vm.parts) do
			if name ~= "Right Arm" and name ~= "Left Arm" then part.Transparency = 1 end
		end
		self.vmFallback = true
	else
		self.vmFallback = false
	end
	self.vm = vm
	vm.model.Parent = self.world

	if model then
		local function copy()
			local w = model:Clone()
			for _, d in ipairs(w:GetDescendants()) do
				if d:IsA("Script") or d:IsA("LocalScript") then d:Destroy() end
				if d:IsA("BasePart") then
					d.Anchored = true
					d.CanCollide = false
				end
			end
			local handle = w.PrimaryPart or w:FindFirstChildWhichIsA("BasePart", true)
			return w, handle
		end
		local w1, h1 = copy()
		local w2, h2 = copy()
		if h1 then
			w1.Parent = self.world
			w2.Parent = self.world
			self.weaponVm, self.handleVm = w1, h1
			self.weaponBody, self.handleBody = w2, h2
			self.handleToPivot = h1.CFrame:ToObjectSpace(w1:GetPivot())
		else
			w1:Destroy()
			w2:Destroy()
		end
	end
	self:LoadAnim(self.anim)
end

-- Which animation poses the arms, by its name in the weapon's sets ("Idle",
-- "Reload", ...), and loads it. nil or an unknown name: the rest pose.
function Preview:LoadAnim(name)
	self.anim = name
	self.time = 0
	self.vmSeq, self.bodySeq = nil, nil
	local stats = self.stats or {}
	local vmDef = type(stats.viewmodelAnims) == "table" and stats.viewmodelAnims[name] or nil
	local bodyDef = type(stats.puppetAnims) == "table" and stats.puppetAnims[name] or vmDef
	local function idOf(def)
		if type(def) == "table" then return def.id end
		if type(def) == "string" then return def end
		return nil
	end
	local vmId, bodyId = idOf(vmDef), idOf(bodyDef)
	local token = {}
	self.animToken = token
	local function loaded()
		if self.dead or self.animToken ~= token then return end
		self:Render()
	end
	if vmId then
		loadSequence(vmId, function(seq)
			if self.animToken ~= token then return end
			self.vmSeq = seq or nil
			self.animProblem = (seq == false) and ("the " .. tostring(name) .. " animation would not load") or nil
			loaded()
		end)
	end
	if bodyId then
		loadSequence(bodyId, function(seq)
			if self.animToken ~= token then return end
			self.bodySeq = seq or nil
			loaded()
		end)
	end
	self:Render()
end

function Preview:Length()
	local a = self.vmSeq and self.vmSeq.length or 0
	local b = self.bodySeq and self.bodySeq.length or 0
	return math.max(a, b)
end

function Preview:SetTime(t)
	local len = self:Length()
	if len > 0 then t = t % (len + 1e-6) else t = 0 end
	self.time = t
	self:Render()
end

-- Plays the animation round and round, or stops it.
function Preview:SetPlaying(on)
	if self.loop then self.loop:Disconnect() self.loop = nil end
	if not on then return end
	self.loop = RunService.Heartbeat:Connect(function(dt)
		if self.dead then return end
		self:SetTime(self.time + dt)
	end)
end

-- Offsets (CFrames): vm (viewmodelOffset), both (bodyOffset), right, left.
function Preview:SetOffsets(o)
	for k, v in pairs(o) do self.offsets[k] = v end
	self:Render()
end

function Preview:SetView(view)
	self.view = view
	if view == "body" then
		self.yaw, self.pitch, self.dist = math.rad(35), math.rad(10), 9
	elseif view == "side" then
		self.yaw, self.pitch, self.dist = math.rad(70), math.rad(12), 5.5
	elseif view == "holster" then
		-- From behind, a little to the left and above.
		self.yaw, self.pitch, self.dist = math.rad(-30), math.rad(14), 7
	end
	self:Render()
end

local BODY_AT = CFrame.new(0, 0, 0)   -- the body's root, facing -Z

function Preview:eyeCF()
	local head = self.body and self.body.parts.Head
	if head then return CFrame.new(head.Position) * EYE end
	return CFrame.new(0, 1.65, -0.35)
end

function Preview:placeCamera()
	local cam = self.cam
	if self.view == "eyes" then
		cam.FieldOfView = self.fov
		cam.CFrame = self:eyeCF()
		return
	end
	cam.FieldOfView = 50
	local focus
	if self.view == "body" then
		focus = BODY_AT.Position + Vector3.new(0, 0.4, 0)
	elseif self.view == "holster" then
		focus = BODY_AT.Position + Vector3.new(0, 0.1, 0)
	else
		focus = self:eyeCF().Position + Vector3.new(0, -0.7, -0.9)
	end
	cam.CFrame = CFrame.new(focus) * CFrame.Angles(0, self.yaw, 0) * CFrame.Angles(-self.pitch, 0, 0) * CFrame.new(0, 0, self.dist)
end

-- Where the hand holds the weapon: its GripAttachment, the module's grip,
-- else (in the viewmodel) out of the fist by most of its length, as the
-- game does for a placeholder box.
local function gripC1(stats, handle, armGrip, viewmodel)
	local att = handle and handle:FindFirstChild("GripAttachment")
	if att and att:IsA("Attachment") then return att.CFrame end
	if type(stats) == "table" and typeof(stats.grip) == "CFrame" then return stats.grip end
	if not viewmodel or not handle then return CFrame.identity end
	local out = armGrip.Rotation:VectorToObjectSpace(Vector3.new(0, -1, 0))
	local size = handle.Size
	local extent = math.abs(out.X) * size.X + math.abs(out.Y) * size.Y + math.abs(out.Z) * size.Z
	local inset = math.min(0.4, extent * 0.25)
	return CFrame.new(-out * math.max(extent / 2 - inset, 0))
end

local function armGripOf(arm)
	local att = arm and arm:FindFirstChild("RightGripAttachment")
	if att and att:IsA("Attachment") then return att.CFrame end
	return CFrame.new(0, -1, 0)
end

local function place(weapon, handle, handleToPivot, arm, stats, poses, viewmodel)
	if not (weapon and handle and arm) then return end
	local armGrip = armGripOf(arm)
	local c1 = gripC1(stats, handle, armGrip, viewmodel)
	local t = (poses and poses[handle.Name]) or (poses and poses.Handle) or CFrame.identity
	local handleCF = arm.CFrame * armGrip * t * c1:Inverse()
	weapon:PivotTo(handleCF * handleToPivot)
end

-- See-through by `alpha` (0 as built, 1 gone) on top of the part's own
-- transparency. Set directly: a viewport is drawn from Transparency.
local original = setmetatable({}, { __mode = "k" })
local function fade(part, alpha)
	local base = original[part]
	if base == nil then
		base = part.Transparency
		original[part] = base
	end
	part.Transparency = base + (1 - base) * alpha
end

local ARMS_ONLY = { ["Right Arm"] = true, ["Left Arm"] = true, RightUpperArm = true, LeftUpperArm = true,
	RightLowerArm = true, LeftLowerArm = true, RightHand = true, LeftHand = true, Handle = true }

function Preview:Render()
	if self.dead or not self.body then return end
	local o = self.offsets
	local vmPoses = posesAt(self.vmSeq, self.time)
	local bodyAll = posesAt(self.bodySeq, self.time)
	-- The body plays a weapon's animations on its arms only (and what they hold).
	local bodyPoses = {}
	for name, p in pairs(bodyAll) do
		if ARMS_ONLY[name] or (self.handleBody and name == self.handleBody.Name) then bodyPoses[name] = p end
	end

	-- THE BODY. Shoulders: offset * C0, in the torso's space, as LookPose.
	local c0 = {}
	local right = o.right * o.both
	local left = o.left * o.both
	for _, j in ipairs(self.body.joints) do
		if j.part1.Name == "Right Arm" or j.part1.Name == "RightUpperArm" then c0[j.part1.Name] = right * j.C0 end
		if j.part1.Name == "Left Arm" or j.part1.Name == "LeftUpperArm" then c0[j.part1.Name] = left * j.C0 end
	end
	local holster = self.view == "holster"
	local showWhole = self.view == "body" or holster
	-- Holstered, the body stands at rest: nothing in its hands.
	solve(self.body, BODY_AT, (showWhole and not holster) and bodyPoses or nil, (showWhole and not holster) and c0 or nil)
	for name, part in pairs(self.body.parts) do
		if name ~= "HumanoidRootPart" and part:IsA("BasePart") then
			if showWhole then
				fade(part, 0)
			elseif name == "Head" or name == "Torso" then
				fade(part, 0.55)
			else
				fade(part, 1)
			end
		end
	end
	for _, d in ipairs(self.body.model:GetDescendants()) do
		if d:IsA("BasePart") and d:FindFirstAncestorOfClass("Accessory") then
			fade(d, showWhole and 0 or 1)
		end
	end
	local spot = nil
	if self.weaponBody then
		local arm = self.body.parts["Right Arm"] or self.body.parts.RightHand
		local shown = showWhole
		if holster then
			-- Where BodyGear puts it: its spot's body part, the spot, the
			-- offset, and the gun's own frame.
			spot = GearPoints.SpotFor(self.stats)
			local point = spot and GearPoints.POINTS[spot]
			local part = point and self.body.parts[point.part]
			if part and self.handleBody then
				local isWeapon = type(self.stats) == "table" and (self.stats.kind == "weapon" or type(self.stats.fireRate) == "number")
				local grip = gripC1(self.stats, self.handleBody, armGripOf(arm), false)
				local frame = GearPoints.Frame(self.weaponBody, self.handleBody, grip, isWeapon)
				local handleCF = part.CFrame * point.cf * (o.holster or CFrame.identity) * frame:Inverse()
				self.weaponBody:PivotTo(handleCF * self.handleToPivot)
			else
				shown = false
			end
		else
			place(self.weaponBody, self.handleBody, self.handleToPivot, arm, self.stats, bodyPoses, false)
		end
		for _, d in ipairs(self.weaponBody:GetDescendants()) do
			if d:IsA("BasePart") then fade(d, shown and 0 or 1) end
		end
	end

	-- THE VIEWMODEL, from the eyes: offset defaults, then the weapon's own.
	local vmVisible = not showWhole
	local pivot = self:eyeCF() * self.vmAt * o.vm
	solve(self.vm, rootFor(self.vm, pivot), vmPoses, nil)
	for _, d in ipairs(self.vm.model:GetDescendants()) do
		if d:IsA("BasePart") then fade(d, vmVisible and 0 or 1) end
	end
	if self.weaponVm then
		place(self.weaponVm, self.handleVm, self.handleToPivot, self.vm.parts["Right Arm"], self.stats, vmPoses, true)
		for _, d in ipairs(self.weaponVm:GetDescendants()) do
			if d:IsA("BasePart") then fade(d, vmVisible and 0 or 1) end
		end
	end

	self:placeCamera()

	local bits = {}
	if self.view == "eyes" then table.insert(bits, "From the eyes") end
	if self.view == "side" then table.insert(bits, "Beside you -- drag to turn, wheel to zoom") end
	if self.view == "body" then table.insert(bits, "Body -- drag to turn, wheel to zoom") end
	if holster then
		table.insert(bits, spot and ("Holster: " .. spot .. " -- drag to turn") or "Not shown on the body (holster none, or not a weapon)")
	end
	if self.anim and not holster then
		local len = self:Length()
		if len > 0 then
			table.insert(bits, string.format("%s %.2f / %.2f s", self.anim, self.time, len))
		elseif self.animProblem then
			table.insert(bits, self.animProblem)
		else
			table.insert(bits, self.anim .. ": rest pose")
		end
	end
	if self.vmFallback and not showWhole then table.insert(bits, "no ReplicatedStorage.GlacierAssets.viewmodel: box arms") end
	if not self.weaponVm then table.insert(bits, "no model for this weapon") end
	self:SetNote(table.concat(bits, "  |  "))
end

-- For the Animate section (AnimRig): the box body, and where a hand holds
-- a weapon, as here.
Preview.BoxRig = boxRig
Preview.GripC1 = gripC1

return Preview
