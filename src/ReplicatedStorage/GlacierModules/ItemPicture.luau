-- ModuleScript: ReplicatedStorage/GlacierModules/ItemPicture (client)
-- AN ITEM'S PICTURE FOR A SMALL BOX: the thing itself, whatever it is -- its own model, with
-- what is on it and its camo -- lying across the box from corner to corner. Nothing has to be
-- drawn for a new weapon or item to have one. In order:
--
--   icon = 1234567        an uploaded picture's id, in its module
--   icon = "flask"        one of HudKit's, tinted (with the sheet uploaded)
--   its model             in a ViewportFrame, drawn once and left alone
--   HudKit's for its kind of thing
--
-- (A gun with attachments or a camo is a class of its own, its model dressed already.)
--
--   local shown = ItemPicture.Make(frame, class, stats, props)
--   shown.Fade(0.4)   shown.Destroy()

local ItemPicture = {}

local HudKit = require(script.Parent:WaitForChild("HudKit"))

local TILT = math.rad(-38)       -- its long side, up to the right
local FIELD = 24

-- Its model, still, and only what can be seen of it.
local function build(class)
	local ItemRegistry = require(script.Parent:WaitForChild("ItemRegistry"))
	local ok, template = pcall(ItemRegistry.HeldModel, class)
	if not (ok and typeof(template) == "Instance" and template:IsA("Model")) then return nil end
	local model = template:Clone()
	local seen = 0
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("LuaSourceContainer") or d:IsA("Sound") or d:IsA("ParticleEmitter") or d:IsA("Light") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = true
			if d.Transparency < 0.95 then seen += 1 end
		end
	end
	if seen == 0 then
		model:Destroy()
		return nil
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency >= 0.95 and #d:GetChildren() == 0 then d:Destroy() end
	end
	return model
end

-- A camera side on to it: along its thinnest side, its longest across.
function ItemPicture.Frame(size, tilt, field)
	local axes = { { size.X, "X" }, { size.Y, "Y" }, { size.Z, "Z" } }
	table.sort(axes, function(a, b) return a[1] < b[1] end)
	local long, high = axes[3][1], axes[2][1]
	local c, s = math.abs(math.cos(tilt)), math.abs(math.sin(tilt))
	local half = math.max(long * c + high * s, long * s + high * c) / 2
	return axes[1][2], axes[2][2], half / math.tan(math.rad(field / 2)) * 1.06 + axes[1][1] / 2
end

local function look(view, model)
	local cf, size = model:GetBoundingBox()
	local thin, up, away = ItemPicture.Frame(size, TILT, FIELD)
	local axis = { X = cf.RightVector, Y = cf.UpVector, Z = cf.LookVector }
	local camera = Instance.new("Camera")
	camera.FieldOfView = FIELD
	camera.CFrame = CFrame.lookAt(cf.Position + axis[thin] * away, cf.Position, axis[up]) * CFrame.Angles(0, 0, -TILT)
	camera.Parent = view
	view.CurrentCamera = camera
end

function ItemPicture.Make(parent, class, stats, props, colour)
	local inst
	local icon = type(stats) == "table" and stats.icon or nil
	local id = tonumber(icon) or (type(icon) == "string" and tonumber(string.match(icon, "(%d+)$"))) or nil
	local named = type(icon) == "string" and HudKit.PIECES["icon_" .. icon] ~= nil
	if not id and not (named and HudKit.Has()) then
		local model = build(class)
		if model then
			inst = Instance.new("ViewportFrame")
			inst.Ambient, inst.LightColor = Color3.fromRGB(178, 184, 194), Color3.fromRGB(255, 252, 245)
			inst.LightDirection = Vector3.new(-0.5, -1, -0.6)
			model.Parent = inst
			look(inst, model)
		end
	end
	if not inst then
		inst = Instance.new("ImageLabel")
		inst.ScaleType = Enum.ScaleType.Fit
		if id then
			inst.Image = ("rbxassetid://%.0f"):format(id)
		else
			HudKit.Icon(inst, HudKit.Kind(stats), colour)
		end
	end
	inst.Name = "Picture"
	inst.BackgroundTransparency = 1
	inst.BorderSizePixel = 0
	for key, value in pairs(props or {}) do inst[key] = value end
	inst.Parent = parent
	return {
		inst = inst, seen = inst:IsA("ViewportFrame") or inst.Image ~= "",
		Fade = function(solid) inst.ImageTransparency = 1 - solid end,
		Destroy = function() inst:Destroy() end,
	}
end

return ItemPicture
