-- ModuleScript: BarrelGlow
-- Parent: Player
--
-- A HOT BARREL, DRAWN: brightest at the muzzle, fading back along the gun
-- through orange and red to its own colour, and reaching further back the
-- hotter it is. How hot a gun is, is Player/BarrelHeat's to say.
--
--   THE FADE   a live picture (LivePictures) on each piece round the barrel,
--              put on once when it first gets hot, over the gun's own look
--              and any camo; as it heats and cools only the pictures are
--              painted again, so the gun is never rebuilt for it.
--   THE LIGHT  pictures are lit like the gun is, so in the dark they are
--              dark: a soft strip along the barrel that shines by itself, and
--              a small light at the muzzle that falls on what is near.
--
-- WHICH PIECES is found out, not named: those the line of the barrel goes
-- through, near the muzzle, and no stouter than what is at it (not the guard
-- a barrel goes into). So it needs nothing of the model but its muzzle
-- (MuzzleAttachment), and a gun that is all one mesh fades just the same.
--
-- Where there are no live pictures (LivePictures says why) the slim pieces
-- turn colour whole instead, as they are.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Images = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("FlareImages"))
local Live = require(script.Parent:WaitForChild("LivePictures"))

local Glow = {}

local MARK = "GlacierHeat"
local SIZE = 64             -- pixels a side of a picture: it is only a fade
local STEPS = 24            -- from cold to as hot as it gets (one picture is shown a frame: LivePictures)
local LENGTH = { share = 0.45, least = 0.5, most = 2.4 }   -- studs of a gun that glow, of how long it is
local PIECES = 5            -- most of a gun's with a picture
local GUNS = 5              -- most guns at once
local NEAR = 90             -- studs, for another's
local AHEAD = 0.3           -- of the strip's length back, that it goes on past the muzzle
local WIDE = 1000           -- studs a tile across the barrel: one line of the picture, all round
local STOUT = 1.6           -- times as thick as what is at the muzzle: a guard, not the barrel
local SLIM = 0.45           -- studs: no thicker is a barrel (without pictures)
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

-- Which way a picture runs on each side of a part: across it (u) and down it
-- (v), each an axis of the part's and its sign.
local SIDES = {
	Front  = { n = { "Z", -1 }, u = { "X", -1 }, v = { "Y", -1 } },
	Back   = { n = { "Z",  1 }, u = { "X",  1 }, v = { "Y", -1 } },
	Right  = { n = { "X",  1 }, u = { "Z", -1 }, v = { "Y", -1 } },
	Left   = { n = { "X", -1 }, u = { "Z",  1 }, v = { "Y", -1 } },
	Top    = { n = { "Y",  1 }, u = { "Z", -1 }, v = { "X",  1 } },
	Bottom = { n = { "Y", -1 }, u = { "Z", -1 }, v = { "X", -1 } },
}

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
--     the muzzle to its near end, and its length; thick; bare = no picture }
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
		if axis and (own or not names) then
			local thick, on = math.huge, true
			for _, a in ipairs(AXES) do
				if a ~= axis then
					thick = math.min(thick, p.Size[a])
					if math.abs(at[a]) > half[a] + 0.04 then on = false end
				end
			end
			local sign = dir[axis] > 0 and 1 or -1
			local piece = { part = p, axis = axis, sign = sign, from = at[axis] * sign - half[axis], long = p.Size[axis], thick = thick,
				own = own, bare = p:FindFirstChildWhichIsA("DataModelMesh") ~= nil }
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
	for i = #list, 1, -1 do
		local piece = list[i]
		if not piece.own and (piece.from >= length * 0.95 or tip > 0 and piece.thick > tip * STOUT) then table.remove(list, i) end
	end
	table.sort(list, function(a, b) return a.from < b.from end)
	while #list > PIECES do table.remove(list) end
	return list, length, way
end

-- What to put on each side of `piece`: { [side] = { u, v = studs a tile,
-- ou, ov = studs along } }. The picture is the fade and the same mirrored, so
-- it is twice the piece; a side it runs the other way on starts half of it on.
-- (Half a tile is the same to either side, and a line of it is any line.)
function Glow.Sides(piece)
	local out = {}
	for side, s in pairs(SIDES) do
		if s.n[1] ~= piece.axis then
			local put = { u = WIDE, v = WIDE, ou = 0, ov = 0 }
			local along = s.u[1] == piece.axis and "u" or "v"
			put[along] = piece.long * 2
			if s[along][2] == piece.sign then put["o" .. along] = piece.long end
			out[side] = put
		elseif s.n[2] == piece.sign then
			out[side] = { u = WIDE, v = WIDE, ou = 0, ov = 0 }   -- its end: as the muzzle
		end
	end
	return out
end

--=====================================================================
-- THE PICTURE
--=====================================================================

-- How far each pixel is from the picture's edge, the same along and down.
local edge = nil
local function edges()
	if edge then return edge end
	edge = {}
	for y = 0, SIZE - 1 do
		for x = 0, SIZE - 1 do
			edge[y * SIZE + x] = math.max(math.min(x, SIZE - 1 - x), math.min(y, SIZE - 1 - y))
		end
	end
	return edge
end

-- `piece` of a gun `t` hot, into its pixels.
function Glow.Paint(piece, length, t, out)
	local line = {}
	for i = 0, SIZE / 2 - 1 do
		local r, g, b, a = Glow.Colour(Glow.At((piece.from + (i + 0.5) / SIZE * 2 * piece.long) / length, t))
		line[i] = math.floor(a * 255 + 0.5) * 16777216 + math.floor(b + 0.5) * 65536 + math.floor(g + 0.5) * 256 + math.floor(r + 0.5)
	end
	local from = edges()
	for i = 0, SIZE * SIZE - 1 do buffer.writeu32(out, i * 4, line[from[i]]) end
end

--=====================================================================
-- ON A GUN
--=====================================================================

local noLive = false        -- there can be no pictures here
local spare = {}            -- { image, out } nobody wears
local worn = {}             -- [glow] = true: guns with pictures on
local owned = setmetatable({}, { __mode = "k" })   -- everything of ours on a gun

local function ours(inst)
	inst.Name = MARK
	CollectionService:AddTag(inst, MARK)
	owned[inst] = true
	return inst
end

local function newPicture()
	local p = table.remove(spare)
	if p then return p end
	local image = not noLive and Live.New(SIZE)
	if not image then return nil end
	if not Live.Put(Instance.new("Texture"), image) then
		noLive = true
		image:Destroy()
		return nil
	end
	return { image = image, out = buffer.create(SIZE * SIZE * 4) }
end

local function dress(g, piece)
	local p = newPicture()
	if not p then return end
	piece.picture = p
	Glow.Paint(piece, g.length, 0, p.out)
	Live.Write(p.image, SIZE, p.out)
	for side, put in pairs(Glow.Sides(piece)) do
		local t = ours(Instance.new("Texture"))
		Live.Put(t, p.image)
		t.Face = Enum.NormalId[side]
		t.StudsPerTileU, t.StudsPerTileV, t.OffsetStudsU, t.OffsetStudsV = put.u, put.v, put.ou, put.ov
		t.ZIndex = 6   -- over a camo, and the beads and frost on it
		t.LocalTransparencyModifier = piece.part.LocalTransparencyModifier
		t.Parent = piece.part
		table.insert(g.things, t)
	end
end

local function build(gun, att, names)
	local list, length, way = Glow.Pieces(gun, att, names)
	local g = { pieces = list, length = length, att = att, step = 0, things = {} }
	if not way then return g end
	local thick, far = math.huge, 0.3
	for _, piece in ipairs(list) do
		thick, far = math.min(thick, piece.thick), math.max(far, piece.from + piece.long)
	end
	g.thick = math.clamp(thick, 0.06, 0.3)
	-- The strip: a soft round picture drawn out along the barrel and on past
	-- its end, so the middle of it is near the muzzle.
	local part = att.Parent
	local function point(studs)
		local a = ours(Instance.new("Attachment"))
		a.Parent = part
		a.WorldPosition = att.WorldPosition + way * studs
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
	b.ZOffset = g.thick * 0.7
	b.Enabled = false
	b.Parent = part
	local l = ours(Instance.new("PointLight"))
	l.Shadows = false
	l.Range = 5
	l.Enabled = false
	l.Parent = g.a1
	table.insert(g.things, b)
	table.insert(g.things, l)
	g.beam, g.light = b, l
	return g
end

local function colour(k)
	local r, g, b = Glow.Colour(k)
	return Color3.fromRGB(r, g, b)
end

-- Without a picture: the whole of a slim one the colour of its near end.
local function turn(g, piece, t)
	if not (piece.own or piece.thick <= SLIM and piece.long <= g.length * 1.4) then return end
	local p = piece.part
	local k = Glow.At((piece.from + piece.long * 0.3) / g.length, t)
	if k <= 0 then
		if piece.was then p.Color, p.Material, piece.was = piece.was[1], piece.was[2], nil end
		return
	end
	-- As it is now: a camo that glows lights it up after it is drawn.
	piece.was = piece.was or { p.Color, p.Material }
	p.Color = piece.was[1]:Lerp(colour(k), math.min(k * 2.5, 1))
	p.Material = k > 0.4 and Enum.Material.Neon or piece.was[2]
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
			for _, piece in ipairs(g.pieces) do
				if not piece.bare then dress(g, piece) end
			end
		end
	end
	if g.beam then
		local show = step > 0 and att.Parent.LocalTransparencyModifier < 0.5   -- not of a gun put out of sight
		if g.beam.Enabled ~= show then g.beam.Enabled, g.light.Enabled = show, show end
	end
	if step == g.step then return end
	g.step = step
	t = step / STEPS
	for _, piece in ipairs(g.pieces) do
		if piece.picture then
			-- (Not one the heat has not got back to.)
			local hot = Glow.At(piece.from / g.length, t) > 0
			if hot or piece.hot then
				Glow.Paint(piece, g.length, t, piece.picture.out)
				Live.Draw(piece.picture.image, SIZE, piece.picture.out)
			end
			piece.hot = hot
		elseif piece.part.Parent and (noLive or piece.bare) then
			turn(g, piece, t)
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
		local wide = g.thick * (2.5 + 2.5 * t)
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
	for _, piece in ipairs(g.pieces) do
		if piece.was then pcall(turn, g, piece, 0) end
		if piece.picture then table.insert(spare, piece.picture) end
	end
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
