-- ModuleScript: BarrelGlow
-- Parent: Player
--
-- A HOT BARREL, DRAWN: brightest at the muzzle, fading back along the gun
-- through orange and red to its own colour, and reaching further back the
-- hotter it is. How hot a gun is, is Player/BarrelHeat's to say.
--
-- All of it shines by itself, so it shows as well in the dark as by day. (A
-- picture on the gun does not: it is lit as the gun is, and black at night.)
--
--   THE METAL  a copy of each piece round the barrel, a hair bigger, Neon and
--              part see-through, as hot as that piece is: the nearer the
--              muzzle the hotter. Welded to the piece, but kept in a folder of
--              its own, so nothing of the gun is changed, nor built again.
--   THE FADE   a soft strip of light along the barrel and a little past its
--              end, drawn over it: white-hot to nothing. It is the whole of the
--              glow on a gun that is all one mesh.
--   THE LIGHT  a small one over the barrel, that falls on what is near.
--
-- WHICH PIECES is found out, not named: those the line of the barrel goes
-- through, near the muzzle, and no stouter than what is at it (not the guard
-- a barrel goes into). So it needs nothing of the model but its muzzle
-- (MuzzleAttachment).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Images = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("FlareImages"))

local Glow = {}

local MARK = "GlacierHeat"
local STEPS = 24            -- from cold to as hot as it gets
local SOLID = 6             -- steps in how solid it is
local LENGTH = { share = 0.45, least = 0.5, most = 2.4 }   -- studs of a gun that glow, of how long it is
local PIECES = 5            -- most of a gun's that glow
local GUNS = 5              -- most guns at once
local NEAR = 90             -- studs, for another's
local AHEAD = 0.3           -- of the strip's length back, that it goes on past the muzzle
local STOUT = 1.6           -- times as thick as what is at the muzzle: a guard, not the barrel
local GUARD = 1.25          -- times as thick as what runs through it: a guard too
local WHOLE = 1.4           -- times the length that glows: too much of a gun to be its barrel
local GROW = { near = 0.01, far = 0.03 }   -- studs bigger than the piece it is on
local STRIP = type(Images.glow) == "number" and ("rbxassetid://%d"):format(Images.glow) or tostring(Images.glow or "")

--=====================================================================
-- HOW HOT IT LOOKS
--=====================================================================

-- { heat, r, g, b, how solid }
local RAMP = {
	{ 0, 70, 8, 4, 0 }, { 0.12, 92, 12, 6, 0.22 }, { 0.3, 150, 22, 8, 0.6 }, { 0.5, 222, 58, 14, 0.85 },
	{ 0.75, 255, 128, 38, 0.95 }, { 1, 255, 218, 140, 1 },
}

function Glow.Colour(k)
	k = math.clamp(k, 0, 1)
	for i = 2, #RAMP do
		local a, b = RAMP[i - 1], RAMP[i]
		if k <= b[1] then
			local f = (k - a[1]) / (b[1] - a[1])
			return a[2] + (b[2] - a[2]) * f, a[3] + (b[3] - a[3]) * f, a[4] + (b[4] - a[4]) * f, a[5] + (b[5] - a[5]) * f
		end
	end
end

-- The heat (0..1) at `q` of the glowing length back from the muzzle, on a gun
-- `t` (0..1) hot.
function Glow.At(q, t)
	local k = 1 - math.max(q, 0) / (0.4 + 0.6 * t)
	return k > 0 and t * k ^ 1.15 or 0
end

--=====================================================================
-- WHICH PIECES, AND WHERE THEY LIE
--=====================================================================

local AXES = { "X", "Y", "Z" }

-- Which way the barrel points: the muzzle's own way if that is away from the
-- gun, or whichever way of its part's is most.
local function forward(att, parts)
	local mid, weight = Vector3.zero, 0
	for _, p in ipairs(parts) do
		local w = p.Size.Magnitude
		mid, weight = mid + p.Position * w, weight + w
	end
	local out = weight > 0 and att.WorldPosition - mid * (1 / weight) or Vector3.zero
	if out.Magnitude < 0.05 then return att.WorldCFrame.LookVector end
	out = out.Unit
	local best, most = nil, -1
	for _, cf in ipairs({ att.WorldCFrame, att.Parent.CFrame }) do
		for i, way in ipairs({ cf.LookVector, cf.RightVector, cf.UpVector }) do
			for sign = 1, -1, -2 do
				local dot = out:Dot(way * sign)
				if best == nil and i == 1 and sign == 1 and dot > 0.6 then return way end
				if dot > most then best, most = way * sign, dot end
			end
		end
	end
	return best
end

-- The pieces to glow, nearest the muzzle first, and the studs they do:
--   { part, axis, sign = the muzzle's way along it, from, long = studs from
--     the muzzle to its near end, and its length; thick }
-- `names`: only the parts called one of these, wherever they are.
function Glow.Pieces(gun, att, names)
	local parts = {}
	for _, d in ipairs(gun:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 0.9 then parts[#parts + 1] = d end
	end
	local list, length = {}, 0
	if #parts == 0 then return list, 1, nil end
	local way, muzzle = forward(att, parts), att.WorldPosition
	local back = 0
	for _, p in ipairs(parts) do
		local cf = p.CFrame
		local dir, at, half = cf:VectorToObjectSpace(way), cf:PointToObjectSpace(muzzle), p.Size * 0.5
		local axis, reach = nil, 0
		for _, a in ipairs(AXES) do
			reach = reach + math.abs(dir[a]) * half[a]
			if math.abs(dir[a]) > 0.97 then axis = a end
		end
		back = math.max(back, at:Dot(dir) + reach)
		local own = p:GetAttribute("BarrelGlow") == true or (names and names[p.Name:lower()]) or false
		local wood = p.Material == Enum.Material.Wood or p.Material == Enum.Material.WoodPlanks
		if axis and (own or not names and not wood) then
			local thick, on = math.huge, true
			for _, a in ipairs(AXES) do
				if a ~= axis then
					thick = math.min(thick, p.Size[a])
					if math.abs(at[a]) > half[a] + 0.04 then on = false end
				end
			end
			local sign = dir[axis] > 0 and 1 or -1
			local piece = { part = p, axis = axis, sign = sign, from = at[axis] * sign - half[axis], long = p.Size[axis], thick = thick, own = own }
			if own then length = math.max(length, piece.from + piece.long) end
			-- (Ahead of the muzzle: not the barrel's.)
			if own or (on and piece.from + piece.long > 0) then list[#list + 1] = piece end
		end
	end
	length = math.max(length, math.clamp(back * LENGTH.share, LENGTH.least, LENGTH.most))
	local tip = 0
	for _, piece in ipairs(list) do
		if piece.from < math.max(back * 0.08, 0.02) then tip = math.max(tip, piece.thick) end
	end
	-- (Back from the muzzle, with a slimmer one running through it: a guard.)
	local function holds(piece)
		if piece.from < length * 0.25 then return false end
		for _, other in ipairs(list) do
			local shared = math.min(piece.from + piece.long, other.from + other.long) - math.max(piece.from, other.from)
			if other.thick * GUARD < piece.thick and shared > piece.long * 0.3 then return true end
		end
		return false
	end
	local guards = {}
	for _, piece in ipairs(list) do guards[piece] = holds(piece) end
	for i = #list, 1, -1 do
		local piece = list[i]
		if not piece.own and (guards[piece] or piece.from >= length * 0.95 or tip > 0 and piece.thick > tip * STOUT) then table.remove(list, i) end
	end
	table.sort(list, function(a, b) return a.from < b.from end)
	while #list > PIECES do table.remove(list) end
	return list, length, way
end

--=====================================================================
-- ON A GUN
--=====================================================================

local worn = {}             -- [glow] = true: guns with copies on
local owned = setmetatable({}, { __mode = "k" })   -- everything of ours on a gun

local function ours(inst)
	inst.Name = MARK
	CollectionService:AddTag(inst, MARK)
	owned[inst] = true
	return inst
end

-- Where the copies are: by the viewmodel, out of every gun and body.
local folder = nil
local function home()
	if not (folder and folder.Parent) then
		folder = Instance.new("Folder")
		folder.Name = MARK
		folder.Parent = Workspace.CurrentCamera or Workspace
	end
	return folder
end

-- The shape of `part` and nothing else of it, welded round it; not seen yet.
local function copyOf(part, grow)
	local ok, c = pcall(part.Clone, part)
	if not (ok and c) then return nil end
	for _, child in ipairs(c:GetChildren()) do
		if child:IsA("DataModelMesh") then
			child.Scale = child.Scale * 1.03
			pcall(function() child.TextureId = "" end)
			child.VertexColor = Vector3.new(1, 1, 1)
		else
			child:Destroy()
		end
	end
	for _, tag in ipairs(CollectionService:GetTags(c)) do CollectionService:RemoveTag(c, tag) end
	for name in pairs(c:GetAttributes()) do c:SetAttribute(name, nil) end
	ours(c)
	pcall(function() c.TextureID = "" end)          -- a MeshPart's
	pcall(function() c.UsePartColor = true end)     -- a union's
	pcall(function() c.MaterialVariant = "" end)
	c.Material = Enum.Material.Neon
	c.Reflectance, c.Transparency, c.LocalTransparencyModifier = 0, 1, 0
	c.CanCollide, c.CanTouch, c.CanQuery, c.CastShadow = false, false, false, false
	c.Anchored, c.Massless, c.RootPriority = false, true, -127
	c.Size = part.Size + Vector3.new(grow, grow, grow)
	c.CFrame = part.CFrame
	local w = Instance.new("Weld")
	w.Part0, w.Part1 = part, c
	w.Parent = c
	c.Parent = home()
	return c
end

-- `far`: studs from the camera.
local function dress(g, piece, far)
	if not piece.own and piece.long > g.length * WHOLE then return end
	local c = copyOf(piece.part, far > 6 and GROW.far or GROW.near)
	if not c then return end
	piece.copy, piece.solid = c, 0
	-- As hot all over as the middle of what glows of it.
	local from = math.max(piece.from, 0)
	piece.at = (from + math.max(math.min(piece.from + piece.long, g.length) - from, 0) * 0.5) / g.length
	table.insert(g.things, c)
end

local function build(gun, att, names)
	local list, length, way = Glow.Pieces(gun, att, names)
	local g = { pieces = list, length = length, att = att, step = 0, things = {} }
	if not way then return g end
	local thick, far = 0, 0.3
	for _, piece in ipairs(list) do
		far = math.max(far, piece.from + piece.long)
		if piece.long <= length * WHOLE then thick = math.max(thick, piece.thick) end
	end
	g.thick = thick > 0 and math.clamp(thick, 0.06, 0.3) or 0.1
	-- The strip: a soft round picture drawn out along the barrel and on past
	-- its end, so the middle of it is near the muzzle.
	local part = att.Parent
	local function point(studs, over)
		local a = ours(Instance.new("Attachment"))
		a.Parent = part
		a.WorldPosition = att.WorldPosition + way * studs + (over or Vector3.zero)
		table.insert(g.things, a)
		return a
	end
	g.a0, g.a1 = point(-math.min(far, length)), point(math.min(far, length) * AHEAD)
	local b = ours(Instance.new("Beam"))
	b.Attachment0, b.Attachment1 = g.a0, g.a1
	b.Texture = STRIP
	b.TextureMode = Enum.TextureMode.Stretch
	b.TextureLength = 1
	b.FaceCamera = true
	b.Segments = 1
	b.LightEmission, b.LightInfluence, b.Brightness = 1, 0, 2
	-- Over the metal, not in it: the middle of the strip is the middle of the
	-- barrel, and down your own gun you look nearly along it.
	b.ZOffset = math.clamp(g.thick * 3, 0.15, 0.6)
	b.Enabled = false
	b.Parent = part
	local l = ours(Instance.new("PointLight"))
	l.Shadows = false
	l.Range = 5
	l.Enabled = false
	-- Over it, or it would only light what faces away from who holds it.
	local up = Vector3.new(0, 1, 0)
	if math.abs(way.Y) > 0.95 then up = Workspace.CurrentCamera and Workspace.CurrentCamera.CFrame.UpVector or Vector3.new(1, 0, 0) end
	up = up - way * up:Dot(way)
	l.Parent = point(-math.min(far, length) * 0.3, up.Magnitude > 0.05 and up.Unit * (g.thick * 0.5 + 0.3) or nil)
	table.insert(g.things, b)
	table.insert(g.things, l)
	g.beam, g.light = b, l
	return g
end

local function colour(k)
	local r, g, b = Glow.Colour(k)
	return Color3.fromRGB(r, g, b)
end

local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end

-- `gun` drawn `t` (0..1) hot. `rec`: where its glow is kept (rec.glow).
function Glow.Set(rec, gun, att, names, t)
	local step = math.floor(math.clamp(t, 0, 1) * STEPS + 0.5)
	local g = rec.glow
	if g and (g.att ~= att or not att.Parent) then   -- a muzzle put on, or off
		Glow.Drop(rec)
		g = nil
	end
	if not g then
		if step == 0 or not (att and att.Parent and att.Parent:IsA("BasePart")) then return end
		local cam = Workspace.CurrentCamera
		local far = cam and (cam.CFrame.Position - att.WorldPosition).Magnitude or 0
		g = build(gun, att, names)
		rec.glow = g
		if count(worn) < GUNS and far < NEAR then
			worn[g] = true
			for _, piece in ipairs(g.pieces) do dress(g, piece, far) end
		end
	end
	if g.beam then
		local show = step > 0 and att.Parent.LocalTransparencyModifier < 0.5   -- not of a gun put out of sight
		if g.beam.Enabled ~= show then
			g.beam.Enabled, g.light.Enabled = show, show
			for _, piece in ipairs(g.pieces) do
				if piece.copy then piece.copy.LocalTransparencyModifier = show and 0 or 1 end
			end
		end
	end
	if step == g.step then return end
	g.step = step
	t = step / STEPS
	for _, piece in ipairs(g.pieces) do
		local c = piece.copy
		if c then
			local k = Glow.At(piece.at, t)
			if k > 0 then c.Color = colour(k) end
			local _, _, _, a = Glow.Colour(k)
			local solid = math.floor(a * SOLID + 0.5) / SOLID
			if solid ~= piece.solid then piece.solid, c.Transparency = solid, 1 - solid end
		end
	end
	if g.beam and step > 0 then
		local tip, mid, at = Glow.At(0, t), Glow.At(0.35, t), 1 / (1 + AHEAD)
		g.beam.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, colour(0.2)), ColorSequenceKeypoint.new(0.5, colour(math.max(mid, 0.2))),
			ColorSequenceKeypoint.new(at, colour(math.max(tip * 0.9, 0.2))), ColorSequenceKeypoint.new(1, colour(math.max(tip * 0.6, 0.2))),
		})
		g.beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 1 - 0.75 * mid),
			NumberSequenceKeypoint.new(at, 1 - 0.9 * tip), NumberSequenceKeypoint.new(1, 1),
		})
		local wide = g.thick * (3 + 2 * t)
		g.beam.Width0, g.beam.Width1 = wide * 0.8, wide
		g.light.Color = colour(0.35 + 0.4 * tip)
		g.light.Brightness = 2 * tip * tip
	end
end

-- All of it off again, the gun as it was.
function Glow.Drop(rec)
	local g = rec.glow
	if not g then return end
	rec.glow, worn[g] = nil, nil
	for _, inst in ipairs(g.things) do
		owned[inst] = nil
		pcall(inst.Destroy, inst)
	end
end

-- What a copy of a hot gun (a corpse's, a dropped one) was made with, and
-- nothing here cools: gone.
function Glow.Sweep()
	for _, inst in ipairs(CollectionService:GetTagged(MARK)) do
		if not owned[inst] then inst:Destroy() end
	end
end

return Glow
