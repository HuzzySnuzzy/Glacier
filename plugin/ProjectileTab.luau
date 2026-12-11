-- ModuleScript: ProjectileTab
-- The BULLETS tab: what flies and what is thrown out of a gun, the right
-- way round.
--
--   ROUNDS   a flying round's model (sv_bullet_model -- BulletProjectile --
--            or a weapon's bullet.model): it flies nose first.
--   CASES    a spent case (sv_shell_model -- Case -- or shells.model): it
--            leaves the gun lying the way the brass cylinder does.
--   THROWN   a thrown thing's model (a weapon's projectile.model).
--
-- The engine turns each by its long side (ReplicatedStorage.ModelAxis):
-- its longest side, or the side its ForwardAxis attribute names. Here you
-- see it placed exactly as the game places it, with an arrow the way it
-- goes, and pick the side that is its nose -- the attribute is written on
-- the model in the pack's Assets, which is what Play installs.
--
-- The axis code below is ModelAxis's, kept the same: what the preview shows
-- is what the game does.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Selection = game:GetService("Selection")

local UI = require(script.Parent.UI)
local Registry = require(script.Parent.Registry)
local History = require(script.Parent.History)

local ProjectileTab = {}

--=====================================================================
-- THE AXIS (as ReplicatedStorage.ModelAxis)
--=====================================================================

local AXES = {
	X = Vector3.xAxis, ["-X"] = -Vector3.xAxis,
	Y = Vector3.yAxis, ["-Y"] = -Vector3.yAxis,
	Z = Vector3.zAxis, ["-Z"] = -Vector3.zAxis,
	["+X"] = Vector3.xAxis, ["+Y"] = Vector3.yAxis, ["+Z"] = Vector3.zAxis,
}
local AXIS_NAMES = { "X", "-X", "Y", "-Y", "Z", "-Z" }

local function extent(inst)
	if inst:IsA("BasePart") then return inst.Size end
	local pivot = inst:GetPivot()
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

local function said(inst)
	local v = inst:GetAttribute("ForwardAxis")
	if type(v) ~= "string" then return nil end
	local key = string.gsub(string.upper(v), "%s", "")
	if AXES[key] then return key end
	return nil
end

-- The side the engine will take as its long side, and whether it guessed.
local function longOf(inst)
	local key = said(inst)
	if key then return AXES[key], key, false end
	if inst:IsA("Part") and inst.Shape == Enum.PartType.Cylinder then return Vector3.xAxis, "X", true end
	local size = extent(inst)
	if not size then return -Vector3.zAxis, "-Z", true end
	if size.X >= size.Y and size.X >= size.Z then return Vector3.xAxis, "X", true end
	if size.Y >= size.Z then return Vector3.yAxis, "Y", true end
	return -Vector3.zAxis, "-Z", true
end

local function turn(from, to)
	local dot = math.clamp(from:Dot(to), -1, 1)
	if dot > 1 - 1e-6 then return CFrame.identity end
	if dot < -1 + 1e-6 then
		local side = math.abs(from.X) < 0.9 and Vector3.xAxis or Vector3.yAxis
		return CFrame.fromAxisAngle(from:Cross(side).Unit, math.pi)
	end
	return CFrame.fromAxisAngle(from:Cross(to).Unit, math.acos(dot))
end

--=====================================================================
-- WHAT THERE IS
--=====================================================================

local ROLE_TEXT = { round = "round", case = "case", thrown = "thrown" }

-- A name, found where Play would find it: a pack's Assets, or the
-- ReplicatedStorage root.
local function findAsset(name)
	local packs = Registry.PacksFolder()
	if packs then
		for _, pack in ipairs(packs:GetChildren()) do
			local assets = pack:FindFirstChild("Assets")
			local found = assets and assets:FindFirstChild(name)
			if found and (found:IsA("Model") or found:IsA("BasePart")) then return found, pack.Name end
		end
	end
	local root = ReplicatedStorage:FindFirstChild(name)
	if root and (root:IsA("Model") or root:IsA("BasePart")) then return root, "ReplicatedStorage" end
	return nil
end

-- Every model the game flies or throws out: the two defaults, and every
-- name a weapon module gives its bullet, shells or projectile.
local function candidates()
	local names = { { "BulletProjectile", "round" }, { "Case", "case" } }
	local packs = Registry.PacksFolder()
	if packs then
		for _, pack in ipairs(packs:GetChildren()) do
			local weapons = pack:FindFirstChild("Weapons")
			for _, m in ipairs(weapons and weapons:GetDescendants() or {}) do
				if m:IsA("ModuleScript") then
					local ok, src = pcall(function() return m.Source end)
					if ok and type(src) == "string" then
						for key, role in pairs({ bullet = "round", shells = "case", projectile = "thrown" }) do
							local block = string.match(src, key .. "%s*=%s*(%b{})")
							local name = block and string.match(block, "model%s*=%s*\"([%w_]+)\"")
							if name and name ~= "self" then table.insert(names, { name, role }) end
						end
					end
				end
			end
		end
	end
	local list, seen = {}, {}
	for _, pair in ipairs(names) do
		local inst, where = findAsset(pair[1])
		if inst and not seen[inst] then
			seen[inst] = true
			table.insert(list, { inst = inst, role = pair[2], where = where })
		end
	end
	return list
end

--=====================================================================
-- THE PREVIEW
--=====================================================================

local view = "side"   -- or "top"

-- The model placed as the game places it, going +X (right on screen),
-- with an arrow ahead of it.
local function preview(parent, inst, role)
	local frame = Instance.new("ViewportFrame")
	frame.Size = UDim2.new(1, 0, 0, 220)
	frame.BackgroundColor3 = Color3.fromRGB(34, 38, 46)
	frame.BorderSizePixel = 0
	frame.Ambient = Color3.fromRGB(160, 160, 170)
	frame.LightColor = Color3.fromRGB(255, 250, 240)
	frame.LightDirection = Vector3.new(-0.4, -1, -0.5)
	frame.Parent = parent
	local world = Instance.new("WorldModel")
	world.Parent = frame
	local cam = Instance.new("Camera")
	cam.FieldOfView = 35
	cam.Parent = frame
	frame.CurrentCamera = cam

	local copy = inst:Clone()
	for _, d in ipairs(copy:GetDescendants()) do
		if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") then d:Destroy() end
	end
	local long = longOf(inst)
	local place
	if role == "case" then
		-- Shells: CFrame.lookAt(port, port + out) * (0, 90, 0) * fix(long -> X)
		place = CFrame.lookAt(Vector3.zero, Vector3.xAxis) * CFrame.Angles(0, math.rad(90), 0) * turn(long, Vector3.xAxis)
	else
		-- Rounds and thrown things: nose first, fix(long -> -Z).
		place = CFrame.lookAt(Vector3.zero, Vector3.xAxis) * turn(long, -Vector3.zAxis)
	end
	if copy:IsA("Model") then copy:PivotTo(place) else copy.CFrame = place end
	for _, d in ipairs(copy:IsA("BasePart") and { copy } or copy:GetDescendants()) do
		if d:IsA("BasePart") then d.Anchored = true end
	end
	copy.Parent = world

	local size = extent(inst) or Vector3.one
	local L = math.max(size.X, size.Y, size.Z, 0.05)
	-- The arrow: the way it goes.
	local shaft = Instance.new("Part")
	shaft.Anchored = true
	shaft.Material = Enum.Material.Neon
	shaft.Color = Color3.fromRGB(90, 220, 120)
	shaft.Size = Vector3.new(L * 1.2, L * 0.06, L * 0.06)
	shaft.CFrame = CFrame.new(L * 1.4, 0, 0)
	shaft.Parent = world
	local head = Instance.new("Part")
	head.Shape = Enum.PartType.Ball
	head.Anchored = true
	head.Material = Enum.Material.Neon
	head.Color = shaft.Color
	head.Size = Vector3.one * (L * 0.22)
	head.CFrame = CFrame.new(L * 2.05, 0, 0)
	head.Parent = world

	local focus = Vector3.new(L * 0.8, 0, 0)
	if view == "top" then
		cam.CFrame = CFrame.lookAt(focus + Vector3.new(0, L * 5.5, 0.001), focus)
	else
		cam.CFrame = CFrame.lookAt(focus + Vector3.new(0, L * 0.9, L * 5.5), focus)
	end
	return frame
end

--=====================================================================
-- THE TAB
--=====================================================================

local chosen = nil   -- { inst, role, where }

function ProjectileTab.Render(body, ctx)
	local list = candidates()
	if chosen and not (chosen.inst and chosen.inst.Parent) then chosen = nil end
	if not chosen and list[1] then chosen = list[1] end

	local pick = UI.Section(body, "BULLETS, CASES & THROWN THINGS")
	UI.Label(pick, "The models the game flies and throws out of guns, as Play installs them (a pack's Assets). "
		.. "Pick one to see it placed as the game places it, and turn it the right way round.", { dim = true, small = true })
	if #list == 0 then
		UI.Label(pick, "None found: no BulletProjectile or Case in a pack's Assets, and no weapon names a model.",
			{ dim = true, small = true })
	else
		local grid = UI.Grid(pick, 160, 22)
		for _, c in ipairs(list) do
			UI.Button(grid, ("%s (%s)"):format(c.inst.Name, ROLE_TEXT[c.role]), function()
				chosen = c
				ctx.rebuild()
			end, { active = chosen ~= nil and chosen.inst == c.inst })
		end
	end
	local selRow = UI.Row(pick)
	UI.Button(selRow, "Use selected model", function()
		local sel = Selection:Get()[1]
		if not (sel and (sel:IsA("Model") or sel:IsA("BasePart"))) then
			ctx.setStatus("Select a Model or a part first", true)
			return
		end
		chosen = { inst = sel, role = chosen and chosen.role or "round", where = sel.Parent and sel.Parent:GetFullName() or "?" }
		ctx.rebuild()
	end, { width = 150 })

	if not chosen then return end
	local inst, role = chosen.inst, chosen.role
	local sec = UI.Section(body, string.upper(inst.Name))
	UI.Label(sec, ("%s -- in %s"):format(inst:GetFullName(), tostring(chosen.where)), { dim = true, small = true })

	local roleRow = UI.Row(sec)
	UI.Label(roleRow, "Show it as", { width = UDim.new(0, 90), small = true })
	for _, r in ipairs({ "round", "case", "thrown" }) do
		UI.Button(roleRow, r, function()
			chosen.role = r
			ctx.rebuild()
		end, { width = 60, active = role == r })
	end
	UI.Label(roleRow, "", { width = UDim.new(0, 10) })
	UI.Button(roleRow, view == "top" and "from above" or "from the side", function()
		view = view == "top" and "side" or "top"
		ctx.rebuild()
	end, { width = 110 })

	preview(sec, inst, role)
	local goes = role == "case" and "thrown out of the gun this way (the arrow), lying as a spent case does"
		or "flies this way (the arrow): the nose should point along it"
	UI.Label(sec, "-> " .. goes, { small = true })

	local _, key, guessed = longOf(inst)
	local size = extent(inst)
	local sizeText = size and ("%.3f x %.3f x %.3f studs"):format(size.X, size.Y, size.Z) or "no parts"
	UI.Label(sec, guessed
		and ("Its %s: guessed from its longest side, %s (%s, in its pivot's space)"):format(
			role == "case" and "long side" or "nose", key, sizeText)
		or ("Its %s: %s, set on it (ForwardAxis) -- %s"):format(role == "case" and "long side" or "nose", key, sizeText),
		{ dim = true, small = true })

	local function setAxis(value, what)
		local ok, err = History.Record("ForwardAxis of " .. inst.Name, function()
			inst:SetAttribute("ForwardAxis", value)
			-- An installed copy at the ReplicatedStorage root, kept the same.
			local copy = ReplicatedStorage:FindFirstChild(inst.Name)
			if copy and copy ~= inst and (copy:IsA("Model") or copy:IsA("BasePart")) then
				copy:SetAttribute("ForwardAxis", value)
			end
		end)
		ctx.setStatus(ok and what or tostring(err), not ok)
		ctx.rebuild()
	end

	local axisRow = UI.Row(sec)
	UI.Label(axisRow, role == "case" and "Long side" or "Nose", { width = UDim.new(0, 70), small = true })
	UI.Button(axisRow, "Auto", function()
		setAxis(nil, inst.Name .. ": its longest side, guessed")
	end, { width = 44, active = guessed })
	for _, name in ipairs(AXIS_NAMES) do
		UI.Button(axisRow, name, function()
			setAxis(name, ("%s: %s is its %s"):format(inst.Name, name, role == "case" and "long side" or "nose"))
		end, { width = 34, active = not guessed and key == name })
	end
	UI.Button(axisRow, "Flip", function()
		local flipped = string.sub(key, 1, 1) == "-" and string.sub(key, 2) or ("-" .. key)
		setAxis(flipped, ("%s: flipped, %s is its %s"):format(inst.Name, flipped, role == "case" and "long side" or "nose"))
	end, { width = 44 })

	UI.Label(sec, "Flying backwards: Flip. Sideways or upright: pick the side its tip is on (watch the arrow). "
		.. "A model built at an angle, its tip on no side: turn its pivot in Studio (the Pivot tool) so a side points "
		.. "along the tip, then pick that side. Written on the model as the attribute ForwardAxis; Play takes it from the pack.",
		{ dim = true, small = true })
end

return ProjectileTab
