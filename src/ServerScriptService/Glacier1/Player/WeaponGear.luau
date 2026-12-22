-- ModuleScript: Player/WeaponGear
-- WHAT A GUN'S ATTACHMENTS SHOW, on every screen (ReplicatedStorage.GlacierModules.Gunsmith;
-- docs/ATTACHMENTS.md):
--
--   * LASERS: a beam from the gun's laser (its rail attachment's Emitter) to
--     where it lands, and a dot there -- yours (from the gun in your hands)
--     and everyone else's, NPCs' too. cl_lasers_others 0: only yours.
--   * KEYCHAINS: a picture on a short chain, hanging from the gun's Charm
--     point, swinging as the gun moves and turns (a little chain of points,
--     pulled down and held to their lengths, a few steps a frame).
--   * CAMOS THAT MOVE: every texture a moving camo put on a gun, scrolled,
--     flipped through its frames, turned round the rainbow or faded in and
--     out, as its camo says -- the same on every screen, by the clock. Only
--     when asked (cl_camo_motion 1 or 2): by default every camo stays still.
--
-- A gun's light is the flashlight's (Player/Flashlight): it shines from the
-- gun's light when there is one, on the same key.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Workspace         = game:GetService("Workspace")

local Config       = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local ItemRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))
local Gunsmith     = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Gunsmith"))
local State        = require(script.Parent:WaitForChild("State"))

local WeaponGear = {}

local plr = Players.LocalPlayer

local SCAN_EVERY = 0.4       -- seconds between looks for guns in view
local CHARM_GRAVITY = 70     -- studs a second a second (a light thing on a short chain)
local CHARM_DAMP = 0.9
local CHARM_RANGE = 120      -- studs: keychains on guns further away are not drawn

local fxFolder = nil
local function folder()
	if fxFolder and fxFolder.Parent then return fxFolder end
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "GlacierGunGear"
	fxFolder.Parent = Workspace
	return fxFolder
end

--=====================================================================
-- THE GUNS IN VIEW
--=====================================================================

local held = {}          -- [gun model] = { stats, own, holder }
local scanAt = 0

local function scan()
	local found = {}
	-- Yours, in first person: the viewmodel's.
	local vm = State.viewmodel
	local vmGun = vm and vm:FindFirstChild("LocalWeapon")
	if vmGun and not State.isThirdPerson and type(State.currentWeaponStats) == "table" then
		found[vmGun] = { stats = State.currentWeaponStats, own = true }
	end
	local function fromPuppet(puppet, mine)
		local holding = puppet and puppet:FindFirstChild("Holding")
		if not (holding and holding:GetAttribute("IsEquippedWeapon")) then return end
		if mine and not State.isThirdPerson then return end   -- the viewmodel's instead
		local class = holding:GetAttribute("WeaponClass")
		local stats = type(class) == "string" and ItemRegistry.Stats(class) or nil
		if type(stats) == "table" then found[holding] = { stats = stats, holder = puppet } end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		local body = Workspace:FindFirstChild(p.UserId .. "RawBody")
		fromPuppet(body and body:FindFirstChild("Puppet"), p == plr)
	end
	local npcs = Workspace:FindFirstChild("NPCs")
	if npcs then
		for _, body in ipairs(npcs:GetChildren()) do
			local holding = body:FindFirstChild("Holding", true)
			if holding then fromPuppet(holding.Parent, false) end
		end
	end
	return found
end

--=====================================================================
-- LASERS
--=====================================================================

local lasers = {}        -- [gun] = { emitter, endAtt, beam, dot }

local function dropLaser(gun)
	local l = lasers[gun]
	if not l then return end
	if l.endAtt then l.endAtt:Destroy() end
	if l.dot then l.dot:Destroy() end
	lasers[gun] = nil
end

local function laserFor(gun, emitter, spec)
	local l = lasers[gun]
	if l and l.emitter == emitter and l.beam and l.beam.Parent then return l end
	dropLaser(gun)
	local colour = Gunsmith.Colour(spec.color, Color3.fromRGB(255, 40, 40))
	local width = math.clamp(tonumber(spec.width) or 0.035, 0.005, 0.5)
	local endAtt = Instance.new("Attachment")
	endAtt.Name = "LaserEnd"
	endAtt.Parent = Workspace.Terrain
	local beam = Instance.new("Beam")
	beam.Attachment0 = emitter
	beam.Attachment1 = endAtt
	beam.Width0, beam.Width1 = width, width
	beam.Color = ColorSequence.new(colour)
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.FaceCamera = true
	beam.Segments = 1
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 0.55),
	})
	beam.Parent = endAtt
	local dot = Instance.new("Part")
	dot.Name = "LaserDot"
	dot.Shape = Enum.PartType.Ball
	local size = math.clamp(tonumber(spec.dot) or 0.12, 0.02, 1)
	dot.Size = Vector3.new(size, size, size)
	dot.Material = Enum.Material.Neon
	dot.Color = colour
	dot.Anchored, dot.CanCollide, dot.CanQuery, dot.CanTouch, dot.CastShadow = true, false, false, false, false
	local glow = Instance.new("PointLight")
	glow.Color = colour
	glow.Range = 3
	glow.Brightness = 1.5
	glow.Parent = dot
	dot.Parent = folder()
	l = { emitter = emitter, endAtt = endAtt, beam = beam, dot = dot }
	lasers[gun] = l
	return l
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

local function stepLaser(gun, info, ignore)
	local spec = info.stats.laser
	local emitter = type(spec) == "table" and gun:FindFirstChild(Gunsmith.EMITTER, true) or nil
	if not (emitter and emitter:IsA("Attachment")) then
		dropLaser(gun)
		return
	end
	if not info.own and Config.cl_lasers_others == false then
		dropLaser(gun)
		return
	end
	local l = laserFor(gun, emitter, spec)
	local from = emitter.WorldCFrame
	local range = math.clamp(tonumber(spec.range) or 250, 5, 2000)
	local hit = Workspace:Raycast(from.Position, from.LookVector * range, ignore)
	local at = hit and hit.Position or (from.Position + from.LookVector * range)
	l.endAtt.WorldPosition = at
	l.dot.Position = at
	l.dot.Transparency = hit and 0 or 1
	l.beam.Enabled = true
end

--=====================================================================
-- KEYCHAINS
--=====================================================================

local charms = {}        -- [gun] = { point, pts, prev, links, card, spec }

local function dropCharm(gun)
	local c = charms[gun]
	if not c then return end
	for _, link in ipairs(c.links) do link:Destroy() end
	if c.card then c.card:Destroy() end
	charms[gun] = nil
end

local function buildCharm(gun, point, spec)
	local n = math.clamp(math.floor(tonumber(spec.links) or 4), 1, 10)
	local length = math.clamp(tonumber(spec.chain) or 0.45, 0.05, 3)
	local size = math.clamp(tonumber(spec.size) or 0.35, 0.05, 3)
	local c = { point = point, spec = spec, n = n, seg = length / n, size = size, pts = {}, prev = {}, links = {} }
	local start = point.WorldPosition
	for i = 1, n + 1 do
		local p = start - Vector3.new(0, (i - 1) * c.seg, 0)
		c.pts[i], c.prev[i] = p, p
	end
	for i = 1, n do
		local link = Instance.new("Part")
		link.Name = "CharmLink"
		link.Size = Vector3.new(0.025, 0.025, c.seg)
		link.Material = Enum.Material.Metal
		link.Color = Color3.fromRGB(175, 178, 186)
		link.Anchored, link.CanCollide, link.CanQuery, link.CanTouch, link.CastShadow = true, false, false, false, false
		link.Parent = gun
		table.insert(c.links, link)
	end
	local card = Instance.new("Part")
	card.Name = "CharmCard"
	card.Size = Vector3.new(size, size, 0.02)
	card.Anchored, card.CanCollide, card.CanQuery, card.CanTouch, card.CastShadow = true, false, false, false, false
	local image = type(spec.image) == "string" and spec.image ~= "" and spec.image or nil
	if image then
		card.Transparency = 1
		for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
			local d = Instance.new("Decal")
			d.Face = face
			d.Texture = (face == Enum.NormalId.Back and type(spec.back) == "string" and spec.back ~= "") and spec.back or image
			d.Parent = card
		end
	else
		card.Color = Gunsmith.Colour(spec.color, Color3.fromRGB(255, 150, 40))
		card.Material = Enum.Material.SmoothPlastic
	end
	card.Parent = gun
	c.card = card
	charms[gun] = c
	return c
end

-- Found once per gun model, not searched for through every part (and every
-- camo texture) each time: [gun] = the attachment, or false.
local charmFound = setmetatable({}, { __mode = "k" })
local function findOnGun(gun, name)
	local got = charmFound[gun]
	if got == nil or (got and not got.Parent) then
		got = gun:FindFirstChild(name, true) or false
		charmFound[gun] = got
	end
	return got or nil
end

local function stepCharm(gun, info, dt, camPos)
	local spec = info.stats.charm
	local point = type(spec) == "table" and findOnGun(gun, "Charm") or nil
	if not (point and point:IsA("Attachment")) then
		dropCharm(gun)
		return
	end
	if not info.own and (point.WorldPosition - camPos).Magnitude > CHARM_RANGE then
		dropCharm(gun)
		return
	end
	local c = charms[gun]
	if not (c and c.point == point and c.card and c.card.Parent) then
		dropCharm(gun)
		c = buildCharm(gun, point, spec)
	end
	local anchor = point.WorldPosition
	-- Moved a long way at once (a respawn, a teleport): hung straight again.
	if (anchor - c.pts[1]).Magnitude > 4 then
		for i = 1, c.n + 1 do
			local p = anchor - Vector3.new(0, (i - 1) * c.seg, 0)
			c.pts[i], c.prev[i] = p, p
		end
	end
	local steps = 2
	local h = math.min(dt, 1 / 20) / steps
	local g = Vector3.new(0, -CHARM_GRAVITY, 0) * h * h
	for _ = 1, steps do
		c.pts[1], c.prev[1] = anchor, anchor
		for i = 2, c.n + 1 do
			local p = c.pts[i]
			local v = (p - c.prev[i]) * CHARM_DAMP
			c.prev[i] = p
			c.pts[i] = p + v + g
		end
		for _ = 1, 3 do
			c.pts[1] = anchor
			for i = 1, c.n do
				local a, b = c.pts[i], c.pts[i + 1]
				local d = b - a
				local len = d.Magnitude
				if len > 1e-5 then
					local fix = d * ((len - c.seg) / len)
					if i == 1 then
						c.pts[i + 1] = b - fix
					else
						c.pts[i] = a + fix * 0.5
						c.pts[i + 1] = b - fix * 0.5
					end
				end
			end
		end
	end
	for i = 1, c.n do
		local a, b = c.pts[i], c.pts[i + 1]
		if (b - a).Magnitude > 1e-4 then c.links[i].CFrame = CFrame.lookAt((a + b) / 2, b) end
	end
	-- The card from the last link, its face turned as the gun is.
	local last, before = c.pts[c.n + 1], c.pts[c.n]
	local down = (last - before)
	down = down.Magnitude > 1e-4 and down.Unit or Vector3.new(0, -1, 0)
	local right = gun:GetPivot().RightVector
	right = right - down * right:Dot(down)
	right = right.Magnitude > 1e-4 and right.Unit or Vector3.new(1, 0, 0)
	local centre = last + down * (c.size / 2)
	c.card.CFrame = CFrame.fromMatrix(centre, right, -down)
	-- Hidden with the gun (a scope's picture, the viewmodel put away).
	local handle = gun.PrimaryPart or gun:FindFirstChildWhichIsA("BasePart")
	local ltm = handle and handle.LocalTransparencyModifier or 0
	for _, link in ipairs(c.links) do link.LocalTransparencyModifier = ltm end
	c.card.LocalTransparencyModifier = ltm
	for _, d in ipairs(c.card:GetChildren()) do
		if d:IsA("Decal") then d.LocalTransparencyModifier = ltm end
	end
end

--=====================================================================
-- CAMOS THAT MOVE
--=====================================================================

-- HOW OFTEN: your own gun's (the viewmodel's) cl_camo_rate times a second,
-- 15 by default; everyone else's a third as often, and only near. A moving
-- camo is a texture on every side of every part, and each change to one
-- has Roblox rebuild it -- so the fewer, the smoother. Left still too: a
-- side facing away from the camera (until it turns), and tiny parts.
-- cl_camo_motion: 0 all still, 1 only your own gun's, 2 everyone's.
local CAMO_RANGE = 60             -- studs: camos further from the camera stand still
local CAMO_TINY = 0.2             -- studs: a part no bigger than this a side keeps its camo still
local function camoRate()
	return math.clamp(tonumber(Config.cl_camo_rate) or 15, 1, 60)
end

-- The textures and parts camos put on, in lists kept as they are tagged and
-- untagged. Every frame turns its share of them, a few at a time and round
-- and round, rather than all of them every other frame: the same work,
-- spread evenly, so no one frame takes the lot -- that was a stutter.
local camoTex, camoParts = nil, nil
local function newRing() return { list = {}, at = {}, cursor = 1, owe = 0 } end
local function ringAdd(r, inst)
	if r.at[inst] then return end
	table.insert(r.list, inst)
	r.at[inst] = #r.list
end
local function ringRemove(r, inst)
	local i = r.at[inst]
	if not i then return end
	local last = r.list[#r.list]
	r.list[i] = last
	r.at[last] = i
	r.list[#r.list] = nil
	r.at[inst] = nil
end
local function trackCamos()
	camoTex, camoParts = newRing(), newRing()
	for tag, ring in pairs({ [Gunsmith.CAMO_TAG] = camoTex, [Gunsmith.CAMO_PART_TAG] = camoParts }) do
		for _, inst in ipairs(CollectionService:GetTagged(tag)) do ringAdd(ring, inst) end
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(inst) ringAdd(ring, inst) end)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(inst) ringRemove(ring, inst) end)
	end
end
-- How many of a ring this frame: each of them camoRate() times a second.
local function ringShare(r, dt)
	local n = #r.list
	if n == 0 then return 0 end
	r.owe = math.min(r.owe + n * camoRate() * dt, n)
	local count = math.floor(r.owe)
	r.owe -= count
	return count
end
local function ringNext(r)
	if r.cursor > #r.list then r.cursor = 1 end
	local inst = r.list[r.cursor]
	r.cursor += 1
	return inst
end

-- What a moving camo looks like at time t, worked out once a step for all
-- its textures: nil when it does not move.
local function camoAt(name, t, memo)
	local v = memo[name]
	if v ~= nil then return v or nil end
	local c = Gunsmith.Camo(name)
	local def = c and c.def
	if not (def and Gunsmith.Moves(def)) then
		memo[name] = false
		return nil
	end
	v = { def = def }
	local tile = math.max(tonumber(def.tile) or 2, 0.05)
	if type(def.scroll) == "table" then
		v.u = (t * (tonumber(def.scroll[1]) or 0)) % tile
		v.v = (t * (tonumber(def.scroll[2]) or 0)) % tile
	end
	if type(def.frames) == "table" and #def.frames > 1 then
		local frame = def.frames[math.floor(t * (tonumber(def.fps) or 10)) % #def.frames + 1]
		if type(frame) == "string" then v.frame = frame end
	end
	local hue = tonumber(def.hue) or 0
	if hue ~= 0 then
		v.shift = t * hue
		local h, sat, val = Gunsmith.Colour(def.color, Color3.new(1, 0.4, 0.4)):ToHSV()
		if sat < 0.05 then sat = 0.6 end
		v.tint = Color3.fromHSV((h + v.shift) % 1, sat, val)
	end
	-- PULSE: the picture fading toward the gun's own colour under it, done
	-- with its tint, not its Transparency. A texture at 0 is drawn solid and
	-- one above it see-through, and Roblox re-sorts the lot each time
	-- hundreds of them cross over -- once a breath, a hitch every time.
	if type(def.pulse) == "table" then
		local lo = tonumber(def.pulse.min) or 0
		local hi = tonumber(def.pulse.max) or 0.6
		local k = 0.5 + 0.5 * math.sin(t * (tonumber(def.pulse.speed) or 1) * math.pi * 2)
		v.fade = math.clamp(lo + (hi - lo) * k, 0, 1)
		v.base = Gunsmith.Colour(def.color, Color3.new(1, 1, 1))
	end
	memo[name] = v
	return v
end

-- What a camo'd part is, for good: on your own gun (the viewmodel's, in
-- the camera) or not, and too small to bother. [part] = { own, tiny }
local camoPartInfo = setmetatable({}, { __mode = "k" })
local lastTurned = setmetatable({}, { __mode = "k" })   -- [texture or part] = os.clock() it was last moved on

-- Whether a part's camo is worth moving now, and whether it is on your own
-- gun: in the world, drawn on this screen (not your body's hidden copy of
-- the gun in first person, nor the viewmodel behind a scope), near enough,
-- big enough, and wanted (cl_camo_motion). Once a frame per part.
local function camoShown(part, cam, camPos, seen)
	local v = seen[part]
	if v ~= nil then return v end
	v = false
	if part:IsA("BasePart") then
		local info = camoPartInfo[part]
		if not info then
			local size = part.Size
			info = { own = cam ~= nil and part:IsDescendantOf(cam),
				tiny = math.max(size.X, size.Y, size.Z) <= CAMO_TINY }
			camoPartInfo[part] = info
		end
		local motion = tonumber(Config.cl_camo_motion) or 0
		if not info.tiny and (motion >= 2 or (motion == 1 and info.own))
			and part.LocalTransparencyModifier < 0.99 and part.Transparency < 0.99
			and (info.own or (part.Position - camPos).Magnitude <= CAMO_RANGE)
			and part:IsDescendantOf(Workspace) then
			v = info.own and "own" or "other"
		end
	end
	seen[part] = v
	return v
end

-- Time to move this one on: your gun's every visit (cl_camo_rate a
-- second), another's a third as often.
local function camoDue(inst, shown, now)
	if shown == "own" then return true end
	local last = lastTurned[inst]
	return not last or now - last >= 3 / camoRate()
end

-- A texture's side facing the camera (or near enough): one facing away is
-- not seen, and is moved on when it turns.
local NORMAL = {}
for _, id in ipairs(Enum.NormalId:GetEnumItems()) do NORMAL[id] = Vector3.FromNormalId(id) end
local function facesCamera(tex, part, camPos)
	local n = NORMAL[tex.Face]
	if not n then return true end
	local toCam = camPos - part.Position
	local m = toCam.Magnitude
	if m < 1e-3 then return true end
	return part.CFrame:VectorToWorldSpace(n):Dot(toCam / m) > -0.15
end

local function stepCamos(dt)
	-- Still (cl_camo_motion 0, the default): nothing moved, nothing kept.
	if (tonumber(Config.cl_camo_motion) or 0) <= 0 then return end
	if not camoTex then trackCamos() end
	local t = os.clock()
	local cam = Workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position or Vector3.zero
	local memo, seen = {}, {}
	for _ = 1, ringShare(camoTex, dt) do
		local tex = ringNext(camoTex)
		local part = tex and tex.Parent
		local shown = part and tex:IsA("Texture") and camoShown(part, cam, camPos, seen)
		if shown and camoDue(tex, shown, t) and facesCamera(tex, part, camPos) then
			lastTurned[tex] = t
			local v = camoAt(tex:GetAttribute("Camo"), t, memo)
			if v then
				if v.u then tex.OffsetStudsU, tex.OffsetStudsV = v.u, v.v end
				if v.frame and tex.Texture ~= v.frame then tex.Texture = v.frame end
				if v.fade then
					tex.Color3 = (v.tint or v.base):Lerp(part.Color, v.fade)
				elseif v.tint then
					tex.Color3 = v.tint
				end
			end
		end
	end
	for _ = 1, ringShare(camoParts, dt) do
		local part = ringNext(camoParts)
		local shown = part and camoShown(part, cam, camPos, seen)
		if shown and camoDue(part, shown, t) then
			lastTurned[part] = t
			local v = camoAt(part:GetAttribute("Camo"), t, memo)
			if v then
				-- Its own colour round the rainbow.
				if v.shift then
					local base = part:GetAttribute("CamoColor")
					if typeof(base) == "Color3" then
						local h, sat, val = base:ToHSV()
						if sat < 0.05 then sat = 0.6 end
						part.Color = Color3.fromHSV((h + v.shift) % 1, sat, math.max(val, 0.4))
					end
				end
				-- A mesh wearing it by its UVs: a flipbook's frame as its
				-- texture; a SpecialMesh's tint round the rainbow.
				if part:GetAttribute("CamoMesh") then
					local mesh, prop = Gunsmith.MeshOf(part)
					if mesh and v.frame and mesh[prop] ~= v.frame then
						pcall(function() mesh[prop] = v.frame end)
					end
					if mesh and v.tint and mesh:IsA("SpecialMesh") then
						mesh.VertexColor = Vector3.new(v.tint.R, v.tint.G, v.tint.B)
					end
				end
			end
		end
	end
end

--=====================================================================
-- EACH FRAME (after the viewmodel is placed)
--=====================================================================

function WeaponGear.Update(dt)
	local now = os.clock()
	if now >= scanAt then
		scanAt = now + SCAN_EVERY
		local found = scan()
		for gun in pairs(held) do
			if not found[gun] then
				dropLaser(gun)
				dropCharm(gun)
			end
		end
		held = found
	end
	-- Yours changes at once (a new gun out, first person and back).
	local vm = State.viewmodel
	local vmGun = vm and vm:FindFirstChild("LocalWeapon")
	for gun, info in pairs(held) do
		if info.own and (gun ~= vmGun or State.isThirdPerson) then
			dropLaser(gun)
			dropCharm(gun)
			held[gun] = nil
			scanAt = 0
		end
	end

	local cam = Workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position or Vector3.zero
	local ignore = { folder(), cam }
	local bodyMine = Workspace:FindFirstChild(plr.UserId .. "RawBody")
	if bodyMine then table.insert(ignore, bodyMine) end
	for _, name in ipairs({ "BulletFX", "WeaponDrops", "NPCs" }) do
		local f = Workspace:FindFirstChild(name)
		if f then table.insert(ignore, f) end
	end
	for gun, info in pairs(held) do
		if gun.Parent then
			local filter = table.clone(ignore)
			if info.holder then table.insert(filter, info.holder) end
			rayParams.FilterDescendantsInstances = filter
			stepLaser(gun, info, rayParams)
			stepCharm(gun, info, dt, camPos)
		else
			dropLaser(gun)
			dropCharm(gun)
			held[gun] = nil
		end
	end

	stepCamos(math.min(dt, 0.1))
end

-- The gun's light, for the flashlight: its Emitter and the light's settings,
-- when the gun has one (yours: the viewmodel's gun; another's: their
-- puppet's Holding).
function WeaponGear.LightOf(gun, stats)
	if not (gun and type(stats) == "table" and type(stats.flashlight) == "table") then return nil end
	local emitter = gun:FindFirstChild(Gunsmith.EMITTER, true)
	if not (emitter and emitter:IsA("Attachment")) then return nil end
	return emitter, stats.flashlight
end

return WeaponGear
