-- ModuleScript: Player/SurfaceMark
--
-- A PICTURE LAID ON THE WORLD THAT WRAPS: a blast mark, a splash of blood.
-- Roblox's Decal covers one face of one part, whole, and goes no further --
-- so a mark near a corner either stopped short or hung off into the air.
-- This lays it the way a sticker goes on:
--
--   CROPPED to the face it lands on: what would hang past the edge of a
--   wall into the air is cut away, not drawn floating.
--   FOLDED across edges (fold = true): what runs past where a wall meets the
--   floor carries on across the floor, and what runs over the top of a wall
--   carries on down its other side -- one picture, unbroken at the seam.
--
-- Each piece is a thin invisible plate with a SurfaceGui showing just its
-- part of the picture (the picture placed whole, the plate's edges cropping
-- it). A mark that fits its face whole is one plate with a Decal, which is
-- cheaper. On a box part the picture lines up with its edges (a quarter
-- turn at most); on anything else it lies as asked, cropped and folded only
-- where a raycast finds another surface.
--
-- Local to each screen. Nothing here can be hit, stood on or shot.

local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")

local SurfaceMark = {}

local PPS = 40          -- SurfaceGui pixels per stud
local LIFT = 0.03       -- studs a plate sits off its surface

local function isBox(part)
	return part:IsA("Part") and part.Shape == Enum.PartType.Block
end

-- How far the face of a box part goes from `c` along `e` (one of its axes).
local function extentAlong(part, c, e)
	local cf = part.CFrame
	local le = cf:VectorToObjectSpace(e)
	local lc = cf:PointToObjectSpace(c)
	local half = part.Size / 2
	local ax, ay, az = math.abs(le.X), math.abs(le.Y), math.abs(le.Z)
	if ax >= ay and ax >= az then return half.X - lc.X * (le.X >= 0 and 1 or -1) end
	if ay >= az then return half.Y - lc.Y * (le.Y >= 0 and 1 or -1) end
	return half.Z - lc.Z * (le.Z >= 0 and 1 or -1)
end

-- The box's thickness along `n` (its own axis nearest it).
local function thickness(part, n)
	local le = part.CFrame:VectorToObjectSpace(n)
	local ax, ay, az = math.abs(le.X), math.abs(le.Y), math.abs(le.Z)
	if ax >= ay and ax >= az then return part.Size.X end
	if ay >= az then return part.Size.Y end
	return part.Size.Z
end

-- The picture's right and up on the surface (right x up = n): `along` is
-- the way its right should point, if it matters; on a box, snapped to the
-- nearest of its edges' directions, else turned a random quarter.
local function frameFor(part, n, along)
	local right
	if isBox(part) then
		local cf = part.CFrame
		local cands = {}
		for _, a in ipairs({ cf.RightVector, cf.UpVector, cf.LookVector }) do
			if math.abs(a:Dot(n)) < 0.5 then
				table.insert(cands, a)
				table.insert(cands, -a)
			end
		end
		if #cands > 0 then
			if typeof(along) == "Vector3" and along.Magnitude > 1e-3 then
				local best, bestDot = cands[1], -math.huge
				for _, a in ipairs(cands) do
					local d = a:Dot(along)
					if d > bestDot then best, bestDot = a, d end
				end
				right = best
			else
				right = cands[math.random(#cands)]
			end
		end
	end
	if not right then
		local a = typeof(along) == "Vector3" and along or Vector3.new(math.random() - 0.5, 0, math.random() - 0.5)
		right = a - n * a:Dot(n)
		if right.Magnitude < 1e-3 then
			right = n:Cross(Vector3.yAxis)
			if right.Magnitude < 1e-3 then right = n:Cross(Vector3.xAxis) end
		end
		right = right.Unit
	end
	local up = n:Cross(right).Unit
	return right, up
end

-- One plate showing the image's rectangle u0..u1, v0..v1 (in studs from the
-- picture's centre; the picture is -H..H each way), centred at `centre`,
-- lying along `right` and `up` and facing `normal`.
local function plate(rec, o, centre, normal, right, up, u0, u1, v0, v1, H, whole)
	local w, h = u1 - u0, v1 - v0
	local p = Instance.new("Part")
	p.Name = o.name or "Mark"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Transparency = 1
	p.Size = Vector3.new(w, h, 0.05)
	-- Its Front face looks along `normal`; seen from there, the picture's
	-- right is the plate's -X and its up the plate's +Y, as a SurfaceGui is
	-- drawn on a Front face.
	p.CFrame = CFrame.fromMatrix(centre + normal * LIFT, -right, up)
	pcall(function() p.AudioCanCollide = false end)

	if whole and o.image then
		-- The whole picture fits: one Decal, as cheap as a mark can be.
		local d = Instance.new("Decal")
		d.Face = Enum.NormalId.Front
		d.Texture = o.image
		d.Color3 = o.color or Color3.new(1, 1, 1)
		d.Transparency = 1 - (o.alpha or 0.95)
		d.Parent = p
		table.insert(rec.fades, { inst = d, prop = "Transparency", base = d.Transparency })
		if o.grow then
			local full = p.Size
			p.Size = Vector3.new(full.X * 0.15, full.Y * 0.15, full.Z)
			TweenService:Create(p, TweenInfo.new(o.grow, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Size = full }):Play()
		end
	else
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = PPS
		gui.LightInfluence = 1
		gui.ClipsDescendants = true
		gui.Parent = p
		-- The whole picture, placed so this plate's edges crop it to its piece.
		local size = 2 * H * PPS
		local box = Instance.new("Frame")
		box.Name = "Picture"
		box.BackgroundTransparency = 1
		box.AnchorPoint = Vector2.new(0.5, 0.5)
		box.Size = UDim2.fromOffset(size, size)
		box.Position = UDim2.fromOffset((0 - u0) * PPS, (v1 - 0) * PPS)   -- the picture's centre
		box.Parent = gui
		if o.image then
			local img = Instance.new("ImageLabel")
			img.BackgroundTransparency = 1
			img.Size = UDim2.fromScale(1, 1)
			img.Image = o.image
			img.ImageColor3 = o.color or Color3.new(1, 1, 1)
			img.ImageTransparency = 1 - (o.alpha or 0.95)
			img.Parent = box
			table.insert(rec.fades, { inst = img, prop = "ImageTransparency", base = img.ImageTransparency })
		elseif o.blobs then
			-- Shapes instead of a picture: each in picture space (-1..1, up
			-- is +y), drawn only if it can show on this plate.
			local cw, ch = w * PPS, h * PPS
			local ox, oy = (0 - u0) * PPS - size / 2, (v1 - 0) * PPS - size / 2   -- the picture's top-left on the canvas
			for _, b in ipairs(o.blobs) do
				local bx = (b.x + 1) / 2 * size
				local by = (1 - b.y) / 2 * size
				local bw, bh = b.w / 2 * size, b.h / 2 * size
				local reach = math.max(bw, bh)
				local cx, cy = ox + bx, oy + by
				if cx + reach > 0 and cx - reach < cw and cy + reach > 0 and cy - reach < ch then
					local f = Instance.new("Frame")
					f.AnchorPoint = Vector2.new(0.5, 0.5)
					f.Position = UDim2.fromOffset(bx, by)
					f.Size = UDim2.fromOffset(bw, bh)
					f.Rotation = -(b.rot or 0)
					f.BorderSizePixel = 0
					f.BackgroundColor3 = b.color or o.color or Color3.new(1, 1, 1)
					f.BackgroundTransparency = b.alpha or 0.1
					local c = Instance.new("UICorner")
					c.CornerRadius = UDim.new(0.5, 0)
					c.Parent = f
					f.Parent = box
					table.insert(rec.fades, { inst = f, prop = "BackgroundTransparency", base = f.BackgroundTransparency })
				end
			end
		end
		if o.grow then
			local scale = Instance.new("UIScale")
			scale.Scale = 0.15
			scale.Parent = box
			TweenService:Create(scale, TweenInfo.new(o.grow, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Scale = 1 }):Play()
		end
	end
	p.Parent = o.parent
	table.insert(rec.parts, p)
	return p
end

-- Lays a mark. o = {
--   part, point, normal   where: the part hit, the point on it, its normal
--   size                  studs across
--   along                 the way the picture's right should point (optional)
--   image                 an image id, or nil for `blobs`
--   blobs                 { { x, y, w, h, rot, alpha, color } } in picture space
--   color, alpha          its tint, and how solid (0..1)
--   fold                  carry it across edges (else only cropped)
--   params                RaycastParams for finding the surfaces round it
--   markable(inst)        may it go on this (optional)
--   grow                  seconds to spread from small (a pool)
--   parent, name
-- }
-- Returns { parts, fades, covered = { [part] = true } }, or nil when there
-- was no room for it.
function SurfaceMark.Place(o)
	local part, c = o.part, o.point
	if not (part and typeof(c) == "Vector3" and typeof(o.normal) == "Vector3") then return nil end
	local n = o.normal.Unit
	local H = math.max(tonumber(o.size) or 1, 0.1) / 2
	local box = isBox(part)
	local right, up = frameFor(part, n, o.along)

	local dirs = {
		{ e = right, axis = "u", sign = 1 }, { e = -right, axis = "u", sign = -1 },
		{ e = up, axis = "v", sign = 1 }, { e = -up, axis = "v", sign = -1 },
	}
	local reach, folds = {}, {}
	for i, d in ipairs(dirs) do
		local tBox = box and math.max(extentAlong(part, c, d.e), 0) or math.huge
		local t = math.min(tBox, H)
		local fold = nil
		-- ANOTHER SURFACE IN THE WAY (a floor under the wall, the next wall in
		-- a corner): the mark stops at it, and with fold goes on across it.
		if o.params then
			local hit = Workspace:Raycast(c + n * 0.08, d.e * H, o.params)
			if hit and hit.Distance < tBox and hit.Normal:Dot(d.e) < -0.6
				and (not o.markable or o.markable(hit.Instance)) then
				t = hit.Distance
				local m = hit.Normal
				local other = d.axis == "u" and up or right
				local f = n - m * n:Dot(m)
				if o.fold and f.Magnitude > 0.5 and math.abs(m:Dot(other)) < 0.25 then
					fold = { m = m, f = f.Unit, len = H - t, edge = c + d.e * t, part = hit.Instance }
				end
			end
		end
		-- OVER AN EDGE of a box (the top of a wall, a step): down its other side.
		if not fold and o.fold and box and tBox < H then
			local len = math.min(H - tBox, thickness(part, n))
			if len > 0.05 then fold = { m = d.e, f = -n, len = len, edge = c + d.e * tBox, part = part } end
		end
		reach[i], folds[i] = t, fold
	end

	local u0, u1, v0, v1 = -reach[2], reach[1], -reach[4], reach[3]
	if u1 - u0 < 0.1 or v1 - v0 < 0.1 then return nil end
	local rec = { parts = {}, fades = {}, covered = { [part] = true } }
	local whole = u0 <= -H + 1e-3 and u1 >= H - 1e-3 and v0 <= -H + 1e-3 and v1 >= H - 1e-3
	plate(rec, o, c + right * ((u0 + u1) / 2) + up * ((v0 + v1) / 2), n, right, up, u0, u1, v0, v1, H, whole)

	for i, fold in pairs(folds) do
		if fold.len > 0.05 then
			local d = dirs[i]
			local t = reach[i]
			local r2, u2, fu0, fu1, fv0, fv1, centre
			if d.axis == "u" then
				r2 = fold.f * d.sign
				u2 = fold.m:Cross(r2).Unit
				fv0, fv1 = v0, v1
				if d.sign > 0 then fu0, fu1 = t, t + fold.len else fu0, fu1 = -t - fold.len, -t end
				centre = fold.edge + fold.f * (fold.len / 2) + up * ((v0 + v1) / 2)
			else
				u2 = fold.f * d.sign
				r2 = u2:Cross(fold.m).Unit
				fu0, fu1 = u0, u1
				if d.sign > 0 then fv0, fv1 = t, t + fold.len else fv0, fv1 = -t - fold.len, -t end
				centre = fold.edge + fold.f * (fold.len / 2) + right * ((u0 + u1) / 2)
			end
			plate(rec, o, centre, fold.m, r2, u2, fu0, fu1, fv0, fv1, H, false)
			rec.covered[fold.part] = true
		end
	end
	return rec
end

-- 0 as laid, 1 gone.
function SurfaceMark.Fade(rec, t)
	for _, f in ipairs(rec.fades) do
		if f.inst.Parent then f.inst[f.prop] = f.base + (1 - f.base) * math.clamp(t, 0, 1) end
	end
end

function SurfaceMark.Destroy(rec)
	for _, p in ipairs(rec.parts) do p:Destroy() end
	table.clear(rec.parts)
end

function SurfaceMark.Alive(rec)
	return rec.parts[1] ~= nil and rec.parts[1].Parent ~= nil
end

return SurfaceMark
