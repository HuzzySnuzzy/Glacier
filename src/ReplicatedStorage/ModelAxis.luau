-- ModuleScript: ReplicatedStorage.ModelAxis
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

-- The model's (or part's) long axis, a unit vector in its own pivot space.
function ModelAxis.Long(inst)
	local said = inst:GetAttribute("ForwardAxis")
	if type(said) == "string" and AXES[said:upper():gsub("%s", "")] then
		return AXES[said:upper():gsub("%s", "")]
	end
	local size
	if inst:IsA("BasePart") then
		size = inst.Size
		-- A cylinder's length is X, whatever the numbers say about the others.
		if inst:IsA("Part") and inst.Shape == Enum.PartType.Cylinder then return Vector3.xAxis end
	elseif inst:IsA("Model") then
		local ok, _, s = pcall(inst.GetBoundingBox, inst)
		size = ok and s or nil
	end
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

return ModelAxis
