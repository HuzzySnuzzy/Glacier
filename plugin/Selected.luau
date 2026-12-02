-- ModuleScript: Selected
--
-- What the editor counts as selected, and the box around it. Shared by the
-- Select tool and the operations, which cannot require each other.

local Selection = game:GetService("Selection")

local Selected = {}

-- Things in the world that can be moved: parts and models, not the camera's
-- previews, not Terrain, not Workspace itself.
function Selected.Items()
	local out = {}
	local camera = workspace.CurrentCamera
	for _, inst in ipairs(Selection:Get()) do
		if inst:IsA("PVInstance") and inst ~= workspace and not inst:IsA("Terrain")
			and inst:IsDescendantOf(workspace) and not inst:IsDescendantOf(camera) then
			table.insert(out, inst)
		end
	end
	return out
end

local function boxOf(inst)
	if inst:IsA("BasePart") then return inst.CFrame, inst.Size end
	local ok, cf, size = pcall(function() return inst:GetBoundingBox() end)
	if ok then return cf, size end
	return inst:GetPivot(), Vector3.zero
end

-- The world-aligned box around all of them: its centre CFrame and its size.
function Selected.Bounds(items)
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	for _, inst in ipairs(items) do
		local cf, size = boxOf(inst)
		local h = size / 2
		for _, sx in ipairs({ -1, 1 }) do
			for _, sy in ipairs({ -1, 1 }) do
				for _, sz in ipairs({ -1, 1 }) do
					local p = cf:PointToWorldSpace(Vector3.new(h.X * sx, h.Y * sy, h.Z * sz))
					lo = lo:Min(p)
					hi = hi:Max(p)
				end
			end
		end
	end
	return CFrame.new((lo + hi) / 2), hi - lo
end

-- The world axis nearest to v, with its sign.
function Selected.Dominant(v)
	local ax, ay, az = math.abs(v.X), math.abs(v.Y), math.abs(v.Z)
	if ax >= ay and ax >= az then return Vector3.new(v.X < 0 and -1 or 1, 0, 0) end
	if az >= ay then return Vector3.new(0, 0, v.Z < 0 and -1 or 1) end
	return Vector3.new(0, v.Y < 0 and -1 or 1, 0)
end

return Selected
