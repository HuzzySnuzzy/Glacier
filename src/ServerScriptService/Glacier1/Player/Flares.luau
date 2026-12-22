-- ModuleScript: Flares
-- Camera glare and lens flare from the lights a map marks.
--
-- TAGS, on a Light (PointLight, SpotLight, SurfaceLight), or on the part,
-- attachment or model holding one -- MapTags lists both, so Dev Tools offers
-- them:
--
--   LightGlare   where the light is: a soft glow, a brighter core, starburst
--                rays and a long thin streak, while you can see it -- plus a
--                faint veil over the whole view when you look straight in
--   LensFlare    ghosts strung across the screen through its centre -- iris
--                shapes, rings and soft discs, each tinted as a lens's
--                coatings tint them -- and a rainbow halo round the middle
--                of the screen when you look right at it
--
-- A light can carry both. INTENSITY is the light's Brightness times
-- r_glare_scale (or r_flare_scale), faded by distance (r_glare_distance), by
-- how much of it is hidden, and by whether a spot or surface light is aimed
-- at you. A flare also fades as the light leaves the middle of the screen. A
-- disabled light (Enabled false) gives nothing; a tag with no light under it
-- counts as a white light of Brightness 1.
--
-- PER LIGHT, attributes on the tagged thing (or its light):
--   FlareStyle  "default"; "anamorphic" -- a long blue streak and wide
--               ghosts, as a cinema lens; "soft" -- glow and faint ghosts
--               only, for a lamp that should not dazzle
--   GlareSize   how big its glare is (1)
--   GlareRays   false: no starburst
--
-- VISIBILITY is a ray from the camera to the light, throttled to a few per
-- frame and eased, so a light passing behind a pillar fades rather than
-- blinks. See-through parts let it through, dimmed by how solid they are:
-- glass dims a glare, a wall stops it.
--
-- THE SUN AND THE MOON glare and flare too, with no tag: where Lighting puts
-- them, while they are up, fading at the horizon and through haze and cloud,
-- hidden by whatever is in the way (r_sun_flare; r_sun_scale, r_moon_scale).
-- The moon only glows, softly.
--
-- LENS DIRT (r_lensdirt): dust, smudges, scratches and dried droplets on the
-- lens (the picture FlareImages.dirt; none set, no dirt), invisible until a
-- bright light is in view -- then the ones near it light up in its colour,
-- brighter the nearer and the brighter it is, so the dirt follows the light
-- across the screen.
--
-- DRAWN in 2D on a ScreenGui under the HUD, with the pictures in
-- ReplicatedStorage.GlacierModules.FlareImages (upload assets/flares and paste the ids).
-- Any picture not set is built from plain shapes instead -- stacked soft
-- discs, tapered bars, stroked rings -- so it always works.

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local State = require(script.Parent.State)

local Flares = {}

local TAG_GLARE = "LightGlare"   -- MapTags; keep in step
local TAG_FLARE = "LensFlare"

local MAX_DRAWN = 16          -- the brightest this many are drawn; the rest wait
local RAYS_PER_FRAME = 8      -- occlusion tests per frame, shared by every light
local CHECK_INTERVAL = 0.05   -- seconds between tests of any one light
local FADE_RATE = 14          -- how fast visibility eases, per second

-- The flare's ghosts, along the line from the light through the middle of
-- the screen: t = 1 is the centre, 2 the light's mirror image. `size` is of
-- the screen's height; each is tinted the way lens coatings tint
-- reflections, times the light's own colour.
local GHOSTS = {
	{ t = 0.42, size = 0.035, alpha = 0.30, shape = "disc", tint = Color3.fromRGB(255, 210, 150) },
	{ t = 0.62, size = 0.060, alpha = 0.22, shape = "hex",  tint = Color3.fromRGB(255, 180, 120) },
	{ t = 0.84, size = 0.022, alpha = 0.40, shape = "disc", tint = Color3.fromRGB(170, 255, 190) },
	{ t = 1.18, size = 0.110, alpha = 0.18, shape = "ring", tint = Color3.fromRGB(140, 175, 255) },
	{ t = 1.36, size = 0.045, alpha = 0.26, shape = "hex",  tint = Color3.fromRGB(255, 150, 220) },
	{ t = 1.62, size = 0.080, alpha = 0.16, shape = "hex",  tint = Color3.fromRGB(150, 210, 255) },
	{ t = 1.95, size = 0.170, alpha = 0.10, shape = "disc", tint = Color3.fromRGB(255, 225, 170) },
	{ t = 2.25, size = 0.050, alpha = 0.22, shape = "ring", tint = Color3.fromRGB(255, 200, 140) },
}

local STYLES = {
	default = { rays = true, streak = 1, streakTint = nil, ghostScale = 1, ghostStretch = 1, halo = true },
	anamorphic = { rays = false, streak = 2.2, streakTint = Color3.fromRGB(110, 165, 255), ghostScale = 1.1,
		ghostStretch = 1.9, halo = false, ghostTint = Color3.fromRGB(120, 170, 255) },
	soft = { rays = false, streak = 0, ghostScale = 0.55, ghostStretch = 1, halo = false },
}

local WHITE = Color3.new(1, 1, 1)

local sources = {}   -- [tagged Instance] = source
local gui, veil
-- LENS DIRT (below): { root, spots }, and the view size it was laid out for.
local dirt, dirtView = nil, nil

-- THE SUN AND THE MOON: sources with no instance (src.sky), always there.
local SKY = {
	sun = { sky = "sun", vis = 0, target = 0, nextCheck = 0, glare = true, flare = true,
		attrs = { GlareSize = 1.35 } },
	moon = { sky = "moon", vis = 0, target = 0, nextCheck = 0, glare = true, flare = false,
		attrs = { FlareStyle = "soft", GlareSize = 0.7, GlareRays = false } },
}
local SUN_COLOUR = Color3.fromRGB(255, 238, 205)
local SUNSET_COLOUR = Color3.fromRGB(255, 165, 95)
local MOON_COLOUR = Color3.fromRGB(190, 210, 255)
local frameId = 0

--=====================================================================
-- SOURCES
--=====================================================================

local function lightOf(inst)
	if inst:IsA("Light") then return inst end
	return inst:FindFirstChildWhichIsA("Light", true)
end

-- What the light is mounted on, and where that is. The holder is also what
-- the occlusion ray is allowed to hit: a bulb does not hide itself.
local function mountOf(src)
	local at = src.light and src.light.Parent or src.inst
	if at:IsA("Attachment") then
		return at.Parent, at.WorldPosition, at.WorldCFrame
	elseif at:IsA("BasePart") then
		return at, at.Position, at.CFrame
	elseif at:IsA("Model") then
		local pivot = at:GetPivot()
		return nil, pivot.Position, pivot
	end
	return nil, nil, nil
end

-- 0..1: how much of a spot or surface light the camera sees. A point light
-- shines every way and is always 1.
--
-- Full strength inside the beam, soft at its edge -- and NOT nothing outside
-- it: the lit face of a floodlight is bright from anywhere in front of it.
-- Beam-only made a lamp pointing at the floor glare for nobody but someone
-- standing under it, looking up.
local SIDE_GLARE = 0.45   -- the most a light gives you from outside its beam

local function aimFactor(light, cf, pos, camPos)
	if not light or not cf then return 1 end
	if not (light:IsA("SpotLight") or light:IsA("SurfaceLight")) then return 1 end
	local facing = cf:VectorToWorldSpace(Vector3.FromNormalId(light.Face))
	local toCam = camPos - pos
	if toCam.Magnitude < 1e-3 then return 1 end
	local cos = facing:Dot(toCam.Unit)
	if cos <= 0 then return 0 end   -- behind it: you see the back of the lamp
	local edge = math.cos(math.rad(math.clamp(light.Angle, 0, 180) / 2))
	local beam = math.clamp((cos - edge) / math.max(1 - edge, 0.05) * 3, 0, 1)
	-- Grows as you come round to its front: a lamp seen side-on is a sliver.
	local side = SIDE_GLARE * math.sqrt(cos)
	return math.max(beam, side)
end

local function hideSource(src)
	if src.glareGui then src.glareGui.root.Visible = false end
	if src.flareGui then src.flareGui.root.Visible = false end
end

local function dropSource(src)
	if src.glareGui then src.glareGui.root:Destroy() end
	if src.flareGui then src.flareGui.root:Destroy() end
end

local function add(inst, flag)
	local src = sources[inst]
	if not src then
		src = { inst = inst, vis = 0, target = 0, nextCheck = 0, lightCheck = 0 }
		sources[inst] = src
	end
	src[flag] = true
end

local function remove(inst, flag)
	local src = sources[inst]
	if not src then return end
	src[flag] = nil
	if not (src.glare or src.flare) then
		dropSource(src)
		sources[inst] = nil
	end
end

--=====================================================================
-- OCCLUSION
--=====================================================================

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
local filterBody, filterPuppet, filterCam = false, false, false

-- Your own hull, puppet and viewmodel (which lives under the camera) are
-- never in the way of what you see.
local function refreshFilter(cam)
	if filterBody == State.playerBody and filterPuppet == State.playerPuppet and filterCam == cam then
		return
	end
	filterBody, filterPuppet, filterCam = State.playerBody, State.playerPuppet, cam
	local list = { cam }
	if State.playerBody then table.insert(list, State.playerBody) end
	if State.playerPuppet then table.insert(list, State.playerPuppet) end
	rayParams.FilterDescendantsInstances = list
end

-- SLOPES. A wedge tagged `slope` is left out of raycasts (CanQuery off) once
-- its clip brush is made (ClipBrush), and the brush is invisible -- so a
-- light's line of sight went straight through the wedge you can see. Their
-- own shape is tested instead: the box, cut by its sloped face (solid on the
-- side its normal points away from, as ClipBrush builds the brush).
local slopes = {}
local function refreshSlopes()
	slopes = CollectionService:GetTagged("slope")
end
refreshSlopes()
CollectionService:GetInstanceAddedSignal("slope"):Connect(refreshSlopes)
CollectionService:GetInstanceRemovedSignal("slope"):Connect(refreshSlopes)

local AXES = { "X", "Y", "Z" }

-- Whether the segment from..to (0..1 along it) passes through `wedge`.
local function throughWedge(wedge, from, seg)
	local half = wedge.Size * 0.5
	local c = wedge.Position
	local len2 = seg:Dot(seg)
	local k = len2 > 1e-8 and math.clamp((c - from):Dot(seg) / len2, 0, 1) or 0
	if (from + seg * k - c).Magnitude > half.Magnitude then return false end
	local cf = wedge.CFrame
	local o = cf:PointToObjectSpace(from)
	local d = cf:VectorToObjectSpace(seg)
	local tmin, tmax = 0, 1
	for _, axis in ipairs(AXES) do
		local oa, da, h = o[axis], d[axis], half[axis]
		if math.abs(da) < 1e-9 then
			if oa < -h or oa > h then return false end
		else
			local t1, t2 = (-h - oa) / da, (h - oa) / da
			if t1 > t2 then t1, t2 = t2, t1 end
			if t1 > tmin then tmin = t1 end
			if t2 < tmax then tmax = t2 end
			if tmin > tmax then return false end
		end
	end
	local n = wedge:GetAttribute("FlipSlope") == true and Vector3.new(0, half.Z, half.Y)
		or Vector3.new(0, half.Z, -half.Y)
	local no, nd = n:Dot(o), n:Dot(d)
	if math.abs(nd) < 1e-9 then return no <= 0 end
	local t = -no / nd
	if nd > 0 then
		if t < tmax then tmax = t end
	elseif t > tmin then
		tmin = t
	end
	return tmin <= tmax
end

-- How much of a light gets past the slopes between from and to: 1 clear, 0 not.
local function pastSlopes(src, from, to)
	local vis = 1
	local seg = to - from
	for _, wedge in ipairs(slopes) do
		if wedge:IsA("BasePart") and not wedge.CanQuery and wedge.Transparency < 0.98 and wedge.CastShadow
			and not wedge:IsDescendantOf(src.inst) and wedge:IsDescendantOf(Workspace)
			and throughWedge(wedge, from, seg) then
			if wedge.Transparency < 0.25 then return 0 end
			vis *= wedge.Transparency
		end
	end
	return vis
end

local function visibility(src, mount, from, to)
	local dir = to - from
	local dist = dir.Magnitude
	if dist < 0.5 then return 1 end
	local unit = dir / dist

	local vis = pastSlopes(src, from, from + unit * math.max(dist - 0.3, 0))
	if vis <= 0 then return 0 end
	local origin = from
	local remaining = dist - 0.3   -- stop short of the light itself
	for _ = 1, 4 do
		if remaining <= 0 then return vis end
		local hit = Workspace:Raycast(origin, unit * remaining, rayParams)
		if not hit then return vis end

		local part = hit.Instance
		if part == mount or part:IsDescendantOf(src.inst) then return vis end

		-- Through what can be seen through, dimmed by how solid it is. A part
		-- with CastShadow off casts no shadow, so it hides no light either:
		-- the glare goes straight through it (a lamp shade, a light's own
		-- fitting, a fake window, a trigger box).
		local clear = hit.Material == Enum.Material.Water and 0.5 or part.Transparency
		if part:IsA("BasePart") and not part.CastShadow then clear = 1 end
		if clear < 0.25 then return 0 end
		vis *= clear
		if vis < 0.05 then return 0 end

		local travelled = (hit.Position - origin).Magnitude + 0.05
		origin = hit.Position + unit * 0.05
		remaining -= travelled
	end
	return vis
end

--=====================================================================
-- DRAWING
--=====================================================================

local Images = {}
do
	local ok, module = pcall(function()
		return require((ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):WaitForChild("FlareImages", 10))
	end)
	if ok and type(module) == "table" then Images = module end
end

-- The picture for `key`, as a Content id, or nil to build it from shapes.
local function imageOf(key)
	local v = Images[key]
	if type(v) == "number" and v > 0 then return "rbxassetid://" .. string.format("%d", v) end
	if type(v) ~= "string" then return nil end
	v = v:match("^%s*(.-)%s*$")
	if v:match("^%d+$") then return "rbxassetid://" .. v end
	if v:match("^rbxassetid://%d+$") or v:match("^rbxasset://") or v:match("^https?://") then return v end
	return nil
end

local function frame(parent, z)
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.BorderSizePixel = 0
	f.BackgroundTransparency = 1
	f.ZIndex = z
	f.Parent = parent
	return f
end

local function round(f)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = f
	return f
end

local function taper(f, middle)
	local g = Instance.new("UIGradient")
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, middle or 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	g.Parent = f
	return g
end

-- SPRITES: one picture each, from FlareImages or, without one, from shapes.
-- Each is { inst, paint(colour, opacity), size(w, h) } and is placed by its
-- centre. Opacity is 0..1.

local SHAPES = {}

-- A soft round glow: discs from wide and faint to small and bright, which
-- read as one smooth falloff.
local GLOW_RINGS = { { 1.00, 0.05 }, { 0.78, 0.06 }, { 0.58, 0.08 }, { 0.42, 0.11 },
	{ 0.30, 0.15 }, { 0.20, 0.22 }, { 0.12, 0.34 }, { 0.06, 0.6 } }
function SHAPES.glow(parent, z)
	local root = frame(parent, z)
	local discs = {}
	for i, ring in ipairs(GLOW_RINGS) do
		local d = round(frame(root, z))
		d.Position = UDim2.fromScale(0.5, 0.5)
		d.Size = UDim2.fromScale(ring[1], ring[1])
		discs[i] = d
	end
	return { inst = root, paint = function(colour, opacity)
		for i, d in ipairs(discs) do
			local ring = GLOW_RINGS[i]
			d.BackgroundColor3 = i == #discs and colour:Lerp(WHITE, 0.6) or colour
			d.BackgroundTransparency = 1 - math.clamp(ring[2] * opacity * 1.6, 0, 1)
		end
	end }
end
SHAPES.disc = function(parent, z)
	local root = frame(parent, z)
	local outer, inner = round(frame(root, z)), round(frame(root, z))
	outer.Position, outer.Size = UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 1)
	inner.Position, inner.Size = UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.7, 0.7)
	return { inst = root, paint = function(colour, opacity)
		outer.BackgroundColor3, inner.BackgroundColor3 = colour, colour
		outer.BackgroundTransparency = 1 - math.clamp(0.35 * opacity, 0, 1)
		inner.BackgroundTransparency = 1 - math.clamp(0.25 * opacity, 0, 1)
	end }
end
SHAPES.hex = SHAPES.disc   -- no six sides from frames; a soft disc reads well enough

-- Starburst: four bars through the middle, tapering to their tips, the
-- upright pair longest.
local STAR_BARS = { { 0, 1 }, { 90, 1 }, { 45, 0.62 }, { 135, 0.62 } }
function SHAPES.star(parent, z)
	local root = frame(parent, z)
	local bars = {}
	for i, bar in ipairs(STAR_BARS) do
		local b = frame(root, z)
		b.Position = UDim2.fromScale(0.5, 0.5)
		b.Rotation = bar[1]
		taper(b)
		bars[i] = b
	end
	return { inst = root, paint = function(colour, opacity)
		for _, b in ipairs(bars) do
			b.BackgroundColor3 = colour
			b.BackgroundTransparency = 1 - math.clamp(0.9 * opacity, 0, 1)
		end
	end, size = function(w)
		local thick = math.max(1.5, w * 0.008)
		for i, b in ipairs(bars) do b.Size = UDim2.fromOffset(w * STAR_BARS[i][2], thick) end
	end }
end

-- The streak: a soft wide band with a bright thin line along its middle.
function SHAPES.streak(parent, z)
	local root = frame(parent, z)
	local soft, core = frame(root, z), frame(root, z)
	soft.Position, soft.Size = UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.8, 1)
	core.Position, core.Size = UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 0.3)
	taper(soft)
	taper(core)
	return { inst = root, paint = function(colour, opacity)
		soft.BackgroundColor3, core.BackgroundColor3 = colour, colour:Lerp(WHITE, 0.5)
		soft.BackgroundTransparency = 1 - math.clamp(0.3 * opacity, 0, 1)
		core.BackgroundTransparency = 1 - math.clamp(0.9 * opacity, 0, 1)
	end }
end

-- AN ARC, not a whole ring: brightest on the side facing the light and
-- fading away round to nothing on the far side, as a lens's halo is.
-- `depth` is how far the far side fades (1: gone).
local function ARC(depth)
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, 0.15 * depth),
		NumberSequenceKeypoint.new(0.6, 0.7 * depth),
		NumberSequenceKeypoint.new(1, depth),
	})
end

-- The rotation that puts a gradient's bright start toward `toward` from `from`
-- (screen pixels; a UIGradient's Rotation turns clockwise, y down).
local function facing(from, toward)
	local d = toward - from
	if d.Magnitude < 1e-3 then return 0 end
	return math.deg(math.atan2(-d.Y, -d.X))
end

-- A ring: a stroked circle, its line as thick as the ring is wide.
local function strokedRing(parent, z, widthShare, rainbow)
	local root = round(frame(parent, z))
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = root
	if rainbow then
		local g = Instance.new("UIGradient")
		g.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 90, 90)),
			ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 220, 90)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(110, 240, 130)),
			ColorSequenceKeypoint.new(0.75, Color3.fromRGB(90, 170, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(190, 110, 255)),
		})
		g.Rotation = 35
		g.Parent = stroke
	end
	local fadeGradient = nil
	return { inst = root, paint = function(colour, opacity)
		stroke.Color = rainbow and WHITE or colour
		stroke.Transparency = 1 - math.clamp(opacity, 0, 1)
		root.BackgroundColor3 = colour
		root.BackgroundTransparency = 1 - math.clamp(0.06 * opacity, 0, 1)
	end, size = function(w)
		stroke.Thickness = math.max(1, w * widthShare)
	end, aim = function(deg, depth)
		fadeGradient = fadeGradient or stroke:FindFirstChildOfClass("UIGradient")
		if not fadeGradient then
			fadeGradient = Instance.new("UIGradient")
			fadeGradient.Parent = stroke
		end
		fadeGradient.Rotation = deg
		fadeGradient.Transparency = ARC(depth)
	end }
end
SHAPES.ring = function(parent, z) return strokedRing(parent, z, 0.03) end
SHAPES.halo = function(parent, z) return strokedRing(parent, z, 0.05, true) end

local function sprite(parent, key, z)
	local id = imageOf(key)
	if id then
		local img = Instance.new("ImageLabel")
		img.AnchorPoint = Vector2.new(0.5, 0.5)
		img.BackgroundTransparency = 1
		img.BorderSizePixel = 0
		img.Image = id
		img.ImageTransparency = 1
		img.ZIndex = z
		img.Parent = parent
		local fadeGradient = nil
		return { inst = img, paint = function(colour, opacity)
			img.ImageColor3 = colour
			img.ImageTransparency = 1 - math.clamp(opacity, 0, 1)
		end, aim = function(deg, depth)
			if not fadeGradient then
				fadeGradient = Instance.new("UIGradient")
				fadeGradient.Parent = img
			end
			fadeGradient.Rotation = deg
			fadeGradient.Transparency = ARC(depth)
		end }
	end
	return SHAPES[key](parent, z)
end

local function place(s, x, y, w, h, rotation)
	s.inst.Position = UDim2.fromOffset(x, y)
	s.inst.Size = UDim2.fromOffset(w, h)
	s.inst.Rotation = rotation or 0
	if s.size then s.size(w, h) end
end

local function group(name)
	local root = Instance.new("Frame")
	root.Name = name
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromOffset(0, 0)
	root.ZIndex = 2   -- over the veil
	root.Visible = false
	root.Parent = gui
	return root
end

-- Rebuilt if the ScreenGui ever goes, and every source's drawing with it.
local function ensureGui()
	if gui and gui.Parent then return true end
	local plr = Players.LocalPlayer
	local playerGui = plr and plr:FindFirstChildOfClass("PlayerGui")
	if not playerGui then return false end

	for _, src in pairs(sources) do
		src.glareGui, src.flareGui = nil, nil
	end
	for _, src in pairs(SKY) do
		src.glareGui, src.flareGui = nil, nil
	end
	dirt = nil

	gui = Instance.new("ScreenGui")
	gui.Name = "GlacierFlares"
	gui.IgnoreGuiInset = true   -- viewport pixels map straight onto it
	gui.ResetOnSpawn = false
	gui.DisplayOrder = -10      -- under the HUD and every menu
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	veil = Instance.new("Frame")
	veil.Name = "Veil"
	veil.BorderSizePixel = 0
	veil.Size = UDim2.fromScale(1, 1)
	veil.BackgroundTransparency = 1
	veil.ZIndex = 1
	veil.Parent = gui
	return true
end

-- The glare's parts, positioned in screen pixels (the group sits at 0, 0).
local function glareGuiOf(src)
	if src.glareGui then return src.glareGui end
	local root = group("Glare")
	src.glareGui = {
		root = root,
		streak = sprite(root, "streak", 2),
		glow = sprite(root, "glow", 3),
		star = sprite(root, "star", 4),
		core = sprite(root, "glow", 5),
	}
	return src.glareGui
end

local function flareGuiOf(src)
	if src.flareGui then return src.flareGui end
	local root = group("Flare")
	local ghosts = {}
	for i, def in ipairs(GHOSTS) do ghosts[i] = sprite(root, def.shape, 1) end
	src.flareGui = { root = root, ghosts = ghosts, halo = sprite(root, "halo", 1) }
	return src.flareGui
end

local function multiply(a, b)
	return Color3.new(a.R * b.R, a.G * b.G, a.B * b.B)
end

-- Saturating: twice as bright is not twice as opaque, and nothing is ever
-- fully solid.
local function opacityOf(intensity)
	return 1 - math.exp(-intensity)
end

-- What a light asks for of itself: on the tagged thing, else on its light.
local function attr(src, name)
	if src.sky then return src.attrs[name] end
	local v = src.inst:GetAttribute(name)
	if v == nil and src.light then v = src.light:GetAttribute(name) end
	return v
end

local function styleOf(src)
	return STYLES[tostring(attr(src, "FlareStyle") or "default"):lower()] or STYLES.default
end

local function drawGlare(src, view, intensity)
	local g = glareGuiOf(src)
	local style = styleOf(src)
	local opacity = opacityOf(intensity)
	local scale = math.clamp(tonumber(attr(src, "GlareSize")) or 1, 0.1, 8)
	local size = view.Y * (0.12 + 0.10 * math.min(intensity, 2)) * scale
	local x, y = src.screen.X, src.screen.Y
	local hot = src.color:Lerp(WHITE, 0.55)

	place(g.glow, x, y, size, size)
	g.glow.paint(src.color, opacity * 0.85)
	place(g.core, x, y, size * 0.22, size * 0.22)
	g.core.paint(hot, opacity)

	-- Rays turn a little as the light crosses the screen, so they live.
	local rays = style.rays and attr(src, "GlareRays") ~= false
	g.star.inst.Visible = rays
	if rays then
		local turn = 8 + 22 * (x / math.max(view.X, 1) - 0.5)
		place(g.star, x, y, size * 1.9, size * 1.9, turn)
		g.star.paint(hot, opacity * 0.75)
	end

	g.streak.inst.Visible = style.streak > 0
	if style.streak > 0 then
		local length = view.X * 0.32 * style.streak * math.sqrt(math.min(intensity, 2)) * scale
		place(g.streak, x, y, length, math.max(6, size * 0.12))
		g.streak.paint(style.streakTint and multiply(style.streakTint, hot):Lerp(style.streakTint, 0.5) or hot,
			opacity * (style.streakTint and 0.85 or 0.6))
	end
	g.root.Visible = true
end

local function drawFlare(src, view, center, intensity, centered)
	local f = flareGuiOf(src)
	local style = styleOf(src)
	local opacity = opacityOf(intensity)
	local toCenter = center - src.screen
	local light = src.color:Lerp(WHITE, 0.5)
	for i, def in ipairs(GHOSTS) do
		local ghost = f.ghosts[i]
		local at = src.screen + toCenter * def.t
		local px = view.Y * def.size * style.ghostScale
		place(ghost, at.X, at.Y, px * style.ghostStretch, px)
		local tint = style.ghostTint and def.tint:Lerp(style.ghostTint, 0.6) or def.tint
		ghost.paint(multiply(tint, light), math.clamp(def.alpha * opacity, 0, 0.9))
		-- A ring ghost is an arc, lit on the side the light is on.
		if def.shape == "ring" and ghost.aim then ghost.aim(facing(at, src.screen), 0.9) end
	end
	-- The rainbow halo, round the middle of the screen, only when you look
	-- nearly straight at the light.
	local haloOn = style.halo and centered > 0.75
	f.halo.inst.Visible = haloOn
	if haloOn then
		local px = view.Y * 0.62
		place(f.halo, center.X, center.Y, px, px)
		f.halo.paint(WHITE, opacity * 0.22 * ((centered - 0.75) / 0.25) ^ 2)
		-- Brightest where it passes nearest the light, gone on the far side.
		if f.halo.aim then f.halo.aim(facing(center, src.screen), 0.95) end
	end
	f.root.Visible = true
end

--=====================================================================
-- LENS DIRT
--=====================================================================
-- Pictures of real grime -- dust, smudges, scratches, dried droplets, the
-- four quarters of FlareImages.dirt -- overlapped across the screen, laid out
-- once (the same every time: seeded). Lit per frame by the lights drawn this
-- frame, each picture by how near they are to it. No picture set: no dirt.

local DIRT_SEED = 7413
local DIRT_CELL = 512   -- a quarter of the sheet, pixels
-- (dirt: { root, spots = { { inst, x, y, size, turn, weight } } }, up top.)

local function buildDirt(id)
	if dirt then dirt.root:Destroy() end
	local root = Instance.new("Frame")
	root.Name = "LensDirt"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.ZIndex = 6   -- in front of the glare: it is on the lens
	root.Parent = gui
	local rng = Random.new(DIRT_SEED)
	local spots = {}
	-- `count` of a kind, spread evenly: a column each, up and down by turns.
	local function lay(cellX, cellY, count, small, big, weight)
		for i = 1, count do
			local img = Instance.new("ImageLabel")
			img.AnchorPoint = Vector2.new(0.5, 0.5)
			img.BackgroundTransparency = 1
			img.Image = id
			img.ImageRectOffset = Vector2.new(cellX * DIRT_CELL, cellY * DIRT_CELL)
			img.ImageRectSize = Vector2.new(DIRT_CELL, DIRT_CELL)
			img.ImageTransparency = 1
			img.ZIndex = 6
			img.Parent = root
			table.insert(spots, { inst = img, x = (i - 0.5 + rng:NextNumber(-0.4, 0.4)) / count,
				y = ((i * 0.618) % 1) * 0.9 + 0.05 + rng:NextNumber(-0.06, 0.06),
				size = rng:NextNumber(small, big), turn = rng:NextNumber(0, 360), weight = weight })
		end
	end
	lay(1, 0, 8, 0.65, 1.0, 0.8)     -- smudges, under the rest
	lay(0, 0, 18, 0.45, 0.75, 1.0)   -- dust
	lay(1, 1, 7, 0.35, 0.55, 0.7)    -- dried droplets
	lay(0, 1, 7, 0.55, 0.9, 0.8)     -- scratches
	dirt = { root = root, spots = spots }
	dirtView = nil
end

local function hideDirt()
	if dirt then dirt.root.Visible = false end
end

-- lights: { screen = Vector2, amount = number, color = Color3 }
local function drawDirt(view, lights)
	local id = imageOf("dirt")
	if not id then return hideDirt() end
	if not (dirt and dirt.root.Parent) then buildDirt(id) end
	if dirtView ~= view then
		dirtView = view
		for _, d in ipairs(dirt.spots) do
			d.inst.Position = UDim2.fromOffset(d.x * view.X, d.y * view.Y)
			d.inst.Size = UDim2.fromOffset(view.Y * d.size, view.Y * d.size)
			d.inst.Rotation = d.turn
		end
	end
	local scale = math.max(Config.r_lensdirt_scale or 0.6, 0)
	local reach = view.Y * 0.42
	local any = false
	for _, d in ipairs(dirt.spots) do
		local at = Vector2.new(d.x * view.X, d.y * view.Y)
		local lit, r, g, b = 0, 0, 0, 0
		for _, l in ipairs(lights) do
			local k = l.amount * math.exp(-((at - l.screen).Magnitude / reach) ^ 2)
			lit += k
			r += l.color.R * k
			g += l.color.G * k
			b += l.color.B * k
		end
		local opacity = math.clamp(lit * 0.55 * d.weight * scale, 0, 0.6)
		if opacity > 0.004 then
			any = true
			d.inst.ImageColor3 = Color3.new(r / lit, g / lit, b / lit):Lerp(WHITE, 0.35)
			d.inst.ImageTransparency = 1 - opacity
			d.inst.Visible = true
		else
			d.inst.Visible = false
		end
	end
	dirt.root.Visible = any
end

local function hideAll()
	for _, src in pairs(sources) do hideSource(src) end
	for _, src in pairs(SKY) do hideSource(src) end
	hideDirt()
	if veil then veil.BackgroundTransparency = 1 end
end

-- WHERE THE SUN OR MOON IS on screen and how bright, or nil (down, behind
-- you, or off). Its occlusion is one ray along its direction.
local function skyLight(src, cam, camPos, view, now, rayBudget)
	local which = src.sky
	local scale = which == "sun" and (Config.r_sun_scale or 0.7) or (Config.r_moon_scale or 0.25)
	if (tonumber(scale) or 0) <= 0 then return nil, rayBudget end
	local ok, dir = pcall(function()
		return which == "sun" and Lighting:GetSunDirection() or Lighting:GetMoonDirection()
	end)
	if not ok or typeof(dir) ~= "Vector3" or dir.Magnitude < 0.5 then return nil, rayBudget end
	dir = dir.Unit
	-- Up, and fading in from the horizon.
	local up = math.clamp((dir.Y + 0.02) / 0.14, 0, 1)
	if up <= 0 then return nil, rayBudget end
	local sp, onScreen = cam:WorldToViewportPoint(camPos + dir * 5000)
	if not onScreen or sp.Z <= 0 then return nil, rayBudget end
	if now >= src.nextCheck and rayBudget > 0 then
		rayBudget -= 1
		src.nextCheck = now + CHECK_INTERVAL
		local hit = Workspace:Raycast(camPos, dir * 3000, rayParams)
		if hit then
			local through = math.clamp(hit.Instance.Transparency, 0, 1)
			src.target = through >= 0.95 and 1 or through * 0.5
		else
			src.target = 1
		end
	end
	-- Haze and cloud take the edge off it.
	local clear = 1
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere then clear *= 1 - math.clamp(atmosphere.Density, 0, 1) * 0.6 - math.clamp(atmosphere.Haze / 10, 0, 1) * 0.3 end
	local clouds = Workspace.Terrain:FindFirstChildOfClass("Clouds")
	if clouds and clouds.Enabled then clear *= 1 - math.clamp(clouds.Cover, 0, 1) * 0.7 end
	local base
	if which == "sun" then
		base = math.clamp(Lighting.Brightness / 2, 0.35, 1.6)
		src.color = SUNSET_COLOUR:Lerp(SUN_COLOUR, math.clamp(dir.Y / 0.35, 0, 1))
	else
		base = 0.6
		src.color = MOON_COLOUR
	end
	src.screen = Vector2.new(sp.X, sp.Y)
	src.base = base * up * math.max(clear, 0.05) * scale
	return true, rayBudget
end

--=====================================================================
-- UPDATE
--=====================================================================

local candidates = {}

local function byStrength(a, b) return a.strength > b.strength end

function Flares.Update(dt)
	local glareOn = Config.r_glare ~= false
	local flareOn = Config.r_flare ~= false
	local cam = Workspace.CurrentCamera
	local skyOn = Config.r_sun_flare ~= false
	if not (glareOn or flareOn) or not cam or not (next(sources) or skyOn) then
		hideAll()
		return
	end
	if not ensureGui() then return end
	refreshFilter(cam)

	frameId += 1
	local now = os.clock()
	local view = cam.ViewportSize
	local center = view / 2
	local halfDiag = math.max(center.Magnitude, 1)
	local camPos = cam.CFrame.Position
	local falloff = math.max(Config.r_glare_distance or 150, 1)
	local rays = RAYS_PER_FRAME

	table.clear(candidates)
	for inst, src in pairs(sources) do
		local active = false
		if inst.Parent and inst:IsDescendantOf(Workspace) then
			-- The light is found once and re-looked-for now and then, so one
			-- added to a tagged part later is picked up.
			if not (src.light and src.light.Parent) and now >= src.lightCheck then
				src.light = lightOf(inst)
				src.lightCheck = now + 1
			end
			local light = src.light
			local brightness = 1
			if light then brightness = light.Enabled and light.Brightness or 0 end

			local mount, pos, cf = mountOf(src)
			if pos and brightness > 0 then
				local sp, onScreen = cam:WorldToViewportPoint(pos)
				if onScreen and sp.Z > 0 then
					local distance = (pos - camPos).Magnitude
					local fall = 1 / (1 + (distance / falloff) ^ 2)
					local aim = aimFactor(light, cf, pos, camPos)
					if fall > 0.01 and aim > 0 then
						active = true
						if now >= src.nextCheck and rays > 0 then
							rays -= 1
							src.nextCheck = now + CHECK_INTERVAL
							src.target = visibility(src, mount, camPos, pos)
						end
						src.screen = Vector2.new(sp.X, sp.Y)
						src.base = brightness * fall * aim
						src.color = light and light.Color or WHITE
					end
				end
			end
		end

		if active then
			src.vis += (src.target - src.vis) * math.min(1, FADE_RATE * dt)
			src.strength = src.base * src.vis
			if src.strength > 0.005 then table.insert(candidates, src) end
		else
			-- Gone from view: no fade to draw at a stale spot, and tested
			-- afresh the moment it comes back.
			src.vis, src.target, src.nextCheck = 0, 0, 0
		end
	end

	-- The sun and the moon, while they are up and in view.
	for _, src in pairs(SKY) do
		local up = false
		if skyOn then up, rays = skyLight(src, cam, camPos, view, now, rays) end
		if up then
			src.vis += (src.target - src.vis) * math.min(1, FADE_RATE * dt)
			src.strength = src.base * src.vis
			if src.strength > 0.005 then table.insert(candidates, src) end
		else
			src.vis, src.target, src.nextCheck = 0, 0, 0
		end
	end

	table.sort(candidates, byStrength)

	local glareScale = math.max(Config.r_glare_scale or 0.7, 0)
	local flareScale = math.max(Config.r_flare_scale or 0.7, 0)
	local veilAmount, veilR, veilG, veilB = 0, 0, 0, 0
	local dirtOn = Config.r_lensdirt ~= false
	local dirtLights = {}

	for i, src in ipairs(candidates) do
		if i > MAX_DRAWN then break end
		src.drawn = frameId
		local centered = 1 - math.clamp((src.screen - center).Magnitude / halfDiag, 0, 1)

		local glare = (glareOn and src.glare) and src.strength * glareScale or 0
		if dirtOn and i <= 6 and src.strength > 0.02 then
			table.insert(dirtLights, { screen = src.screen, amount = src.strength * math.max(glareScale, 0.5), color = src.color })
		end
		if glare > 0.01 then
			drawGlare(src, view, glare)
			-- The veil: looking straight into a light washes out the view.
			local w = glare * centered * centered
			veilAmount += w
			veilR += src.color.R * w
			veilG += src.color.G * w
			veilB += src.color.B * w
		elseif src.glareGui then
			src.glareGui.root.Visible = false
		end

		local flare = (flareOn and src.flare) and src.strength * flareScale * centered or 0
		if flare > 0.01 then
			drawFlare(src, view, center, flare, centered)
		elseif src.flareGui then
			src.flareGui.root.Visible = false
		end
	end

	for _, src in pairs(sources) do
		if src.drawn ~= frameId then hideSource(src) end
	end
	for _, src in pairs(SKY) do
		if src.drawn ~= frameId then hideSource(src) end
	end
	if dirtOn and #dirtLights > 0 then drawDirt(view, dirtLights) else hideDirt() end

	if veilAmount > 0.001 then
		veil.BackgroundColor3 = Color3.new(veilR / veilAmount, veilG / veilAmount, veilB / veilAmount)
			:Lerp(WHITE, 0.5)
		veil.BackgroundTransparency = 1 - math.clamp(veilAmount * 0.09, 0, 0.2)
	else
		veil.BackgroundTransparency = 1
	end
end

--=====================================================================
-- INIT
--=====================================================================

function Flares.Init()
	for tag, flag in pairs({ [TAG_GLARE] = "glare", [TAG_FLARE] = "flare" }) do
		for _, inst in ipairs(CollectionService:GetTagged(tag)) do add(inst, flag) end
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(inst) add(inst, flag) end)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(inst) remove(inst, flag) end)
	end
end

return Flares
