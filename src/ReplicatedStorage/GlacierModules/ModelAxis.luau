-- ModuleScript: ReplicatedStorage.GlacierModules.ModelAxis
-- WHICH WAY A MODEL IS LONG, so a round or a spent case can be turned to fly
-- the right way round whatever way it was built. A bullet is longer than it
-- is wide, so its longest side is the way it flies; the attribute
-- ForwardAxis ("X", "-X", "Y", "-Y", "Z" or "-Z", in the model's own pivot
-- space) says so outright, and settles which END is the front, which the
-- longest side alone can't.

local ModelAxis = {}

local AXES = {
	X = Vector3.xAxis, ["-X"] = -Vector3.xAxis,
	Y = Vector3.yAxis, ["-Y"] = -Vector3.yAxis,
	Z = Vector3.zAxis, ["-Z"] = -Vector3.zAxis,
	["+X"] = Vector3.xAxis, ["+Y"] = Vector3.yAxis, ["+Z"] = Vector3.zAxis,
}

-- Its outline in its own PIVOT space, the space it is turned in (PivotTo):
-- every part's corners, so a pivot turned off its parts' axes, or a
-- PrimaryPart with a PivotOffset, is measured the way it will be placed.
function ModelAxis.Extent(inst)
	if inst:IsA("BasePart") then return inst.Size end
	-- (A Folder, a map, has no pivot: measured in world space.)
	local pivot = inst:IsA("PVInstance") and inst:GetPivot() or CFrame.identity
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	local any = false
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then
			any = true
			local cf = pivot:ToObjectSpace(d.CFrame)
			local h = d.Size / 2
			for _, sx in ipairs({ -1, 1 }) do
				for _, sy in ipairs({ -1, 1 }) do
					for _, sz in ipairs({ -1, 1 }) do
						local c = cf:PointToWorldSpace(Vector3.new(h.X * sx, h.Y * sy, h.Z * sz))
						lo, hi = lo:Min(c), hi:Max(c)
					end
				end
			end
		end
	end
	if not any then return nil end
	return hi - lo
end

-- Its outline as a box turned as its pivot is: (CFrame, size).
function ModelAxis.Box(inst)
	if inst:IsA("BasePart") then return inst.CFrame, inst.Size end
	local pivot = inst:IsA("PVInstance") and inst:GetPivot() or CFrame.identity
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	local any = false
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then
			any = true
			local cf = pivot:ToObjectSpace(d.CFrame)
			local h = d.Size / 2
			for _, sx in ipairs({ -1, 1 }) do
				for _, sy in ipairs({ -1, 1 }) do
					for _, sz in ipairs({ -1, 1 }) do
						local c = cf:PointToWorldSpace(Vector3.new(h.X * sx, h.Y * sy, h.Z * sz))
						lo, hi = lo:Min(c), hi:Max(c)
					end
				end
			end
		end
	end
	if not any then return pivot, Vector3.zero end
	return pivot * CFrame.new((lo + hi) / 2), hi - lo
end

-- A PrimaryPart for a model that has none, WITHOUT moving its pivot.
-- Setting PrimaryPart on its own moves the pivot onto that part, turned
-- as the part is: a model built with its pivot set in Studio then turned
-- by the difference everywhere it was placed (a round flew downwards).
function ModelAxis.SetPrimary(model, part)
	if not (model:IsA("Model") and part) then return end
	local pivot = model:GetPivot()
	model.PrimaryPart = part
	part.PivotOffset = part.CFrame:ToObjectSpace(pivot)
end

-- The model's (or part's) long axis, a unit vector in its own pivot space.
function ModelAxis.Long(inst)
	local said = inst:GetAttribute("ForwardAxis")
	if type(said) == "string" then
		local key = said:upper():gsub("%s", "")
		if AXES[key] then return AXES[key] end
	end
	-- A cylinder's length is X, whatever the numbers say about the others.
	if inst:IsA("Part") and inst.Shape == Enum.PartType.Cylinder then return Vector3.xAxis end
	local size = ModelAxis.Extent(inst)
	if not size then return -Vector3.zAxis end
	if size.X >= size.Y and size.X >= size.Z then return Vector3.xAxis end
	if size.Y >= size.Z then return Vector3.yAxis end
	return -Vector3.zAxis
end

-- The turn that lays unit vector `from` onto unit vector `to`.
function ModelAxis.Turn(from, to)
	local dot = math.clamp(from:Dot(to), -1, 1)
	if dot > 1 - 1e-6 then return CFrame.identity end
	if dot < -1 + 1e-6 then
		-- Opposite: half a turn about any axis square to them.
		local side = math.abs(from.X) < 0.9 and Vector3.xAxis or Vector3.yAxis
		return CFrame.fromAxisAngle(from:Cross(side).Unit, math.pi)
	end
	return CFrame.fromAxisAngle(from:Cross(to).Unit, math.acos(dot))
end

-- What to put after a CFrame so the model's long axis lies along that
-- CFrame's `target` axis (its -Z, LookVector, for a round in flight).
function ModelAxis.Fix(inst, target)
	return ModelAxis.Turn(ModelAxis.Long(inst), target or -Vector3.zAxis)
end

-- WHICH WAY A GUN'S BARREL POINTS, in the world: its muzzle's
-- (MuzzleAttachment) own way if that is away from the gun, or whichever way of
-- its part's is most. `parts`: the gun's.
function ModelAxis.Barrel(att, parts)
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

-- A SPENT CASE leaving a gun, as a real one does: lying along the barrel, its
-- neck forward and just begun to swing out, flung out end over end.
--   out      the way out of the port (ShellEject's arrow)
--   barrel   the barrel's; nil: out is to its right
--   speed    studs/s, and `spin` turns a second, a little more or less each time
--   i        which of a handful: the first goes furthest
--   random   a function: 0 to 1
-- Returns how it is turned (a CFrame, the case's length along its X), its
-- velocity, and how it turns (radians/s about the world's axes).
function ModelAxis.Throw(out, barrel, speed, spin, i, random)
	out = out.Unit
	if not barrel or barrel.Magnitude < 1e-3 then barrel = Vector3.yAxis:Cross(out) end
	if barrel.Magnitude < 0.2 then barrel = -Vector3.zAxis end
	barrel = barrel.Unit
	local side = out - barrel * out:Dot(barrel)
	if side.Magnitude < 0.2 then side = barrel:Cross(math.abs(barrel.Y) < 0.9 and Vector3.yAxis or Vector3.xAxis) end
	side = side.Unit
	-- Turning about this takes the neck out, away from the gun.
	local about = barrel:Cross(side)
	local turn = CFrame.fromAxisAngle(about, math.rad(10 + random() * 20))
		* CFrame.fromMatrix(Vector3.zero, barrel, side:Cross(barrel), side)
	local handful = (i or 1) > 1
	local velocity = out * (speed * (0.85 + random() * 0.3) * (handful and 0.6 or 1)) + Vector3.new(0, 3 + random() * 2, 0)
		+ Vector3.new(random() - 0.5, random() - 0.5, random() - 0.5) * 2
	local w = spin * 2 * math.pi * (0.75 + random() * 0.5) * (handful and 0.5 or 1)
	return turn, velocity, (about + (barrel * (random() - 0.5) + side * (random() - 0.5)) * 0.8) * w
end

return ModelAxis
