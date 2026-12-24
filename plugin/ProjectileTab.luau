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
-- The engine turns each by its long side (ReplicatedStorage.GlacierModules.ModelAxis):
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
local Packs = require(script.Parent.Packs)
local CodeIndex = require(script.Parent.CodeIndex)
local WeaponSource = require(script.Parent.WeaponSource)
local ShotTest = require(script.Parent.ShotTest)

local ProjectileTab = {}

local Axis = require(script.Parent.Axis)
local AXES = Axis.AXES
local AXIS_NAMES = { "X", "-X", "Y", "-Y", "Z", "-Z" }
local extent, longOf, turn = Axis.Extent, Axis.Long, Axis.Turn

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

--=====================================================================
-- THE SHOT TEST
--=====================================================================

local testWeapon = nil   -- the module picked to test
local slowText = "0.05"

local function colorOf(text)
	if not text then return nil end
	local r, g, b = string.match(text, "fromRGB%(%s*(%d+)%s*,%s*(%d+)%s*,%s*(%d+)%s*%)")
	if r then return Color3.fromRGB(tonumber(r), tonumber(g), tonumber(b)) end
	return nil
end

local function weaponList()
	local out = {}
	local packs = Registry.PacksFolder()
	for _, pack in ipairs(packs and packs:GetChildren() or {}) do
		for _, entry in ipairs(Packs.Modules(pack:FindFirstChild("Weapons"))) do
			entry.pack = pack.Name
			table.insert(out, entry)
		end
	end
	table.sort(out, function(a, b) return a.module.Name < b.module.Name end)
	return out
end

-- What the test needs from a weapon module, read from its text as the
-- Weapons tab reads it (nothing is run).
local function testInfo(entry)
	local text = CodeIndex.SourceOf(entry.module) or ""
	local function get(path) return WeaponSource.Get(text, path) end
	local function num(path, default) return tonumber(get(path)) or default end
	local info = {}
	info.gun = entry.model or ReplicatedStorage:FindFirstChild(entry.module.Name)
	local melee = get("slot") == '"melee"' or (num("range", 500) < 20)
	info.thrown = get("projectile") ~= nil
	info.ballistic = not melee and not info.thrown and get("ballistic") ~= "false"
	info.bulletSpeed = num("bullet.speed", 2200)
	info.bulletDrop = num("bullet.drop", 1)
	info.bulletDrag = num("bullet.drag", 0.2)
	info.bulletSize = num("bullet.size", 0.12)
	info.bulletColor = colorOf(get("bullet.color"))
	if get("bullet.model") ~= "false" then
		info.bulletModel = findAsset(WeaponSource.Unquote(get("bullet.model")) or "BulletProjectile")
	end
	local function countOf(side)
		if side == "true" then return 1 end
		if side and side ~= "false" then return tonumber(string.match(side, "count%s*=%s*(%d+)") or "1") or 1 end
		return 0
	end
	info.casesOnFire = countOf(get("shells.fire"))
	info.casesOnReload = countOf(get("shells.reload"))
	if get("shells.model") ~= "false" then
		info.caseModel = findAsset(WeaponSource.Unquote(get("shells.model")) or "Case")
	end
	info.caseSize = num("shells.size", 0.22)
	info.caseSpeed = num("shells.speed", 8)
	info.caseSpin = math.clamp(num("shells.spin", 6), 0, 30)
	info.caseColor = colorOf(get("shells.color"))
	if get("muzzleFlash") == "false" or melee or info.thrown then info.flash = false end
	info.flashColor = colorOf(get("muzzleFlash.color"))
	return info, melee
end

local function shotTestSection(body, ctx)
	local sec = UI.Section(body, "SHOT TEST")
	UI.Label(sec, "One shot of a weapon, played out in Studio without Play: a range high above the map with the gun on it, "
		.. "the round it fires and the case it throws out, with the weapon's own speed, drop, models and nose. Eight passes: "
		.. "full speed, slow motion, then both following the round, both following the case, and both from the side -- the "
		.. "whole flight drawn as a line, with a straight one at the muzzle's height to read the drop against. A pass ends "
		.. "once nothing is left to watch. The case is a stand-in for "
		.. "Roblox's physics (Studio runs none outside Play): close to the game, not the same.", { dim = true, small = true })
	local list = weaponList()
	if #list == 0 then
		UI.Label(sec, "No weapons in any pack.", { dim = true, small = true })
		return
	end
	if testWeapon and not testWeapon.Parent then testWeapon = nil end
	local grid = UI.Grid(sec, 120, 22)
	for _, entry in ipairs(list) do
		UI.Button(grid, entry.module.Name, function()
			testWeapon = entry.module
			ctx.rebuild()
		end, { active = testWeapon == entry.module })
	end
	local entry = nil
	for _, e in ipairs(list) do
		if e.module == testWeapon then entry = e end
	end
	if not entry then
		UI.Label(sec, "Pick a weapon to test.", { dim = true, small = true })
		return
	end
	local info, melee = testInfo(entry)
	local notes = {}
	if melee then table.insert(notes, "a blade: nothing flies") end
	if info.thrown then table.insert(notes, "it throws a projectile: no round (its look is the projectile's)") end
	if not info.gun then table.insert(notes, "no world model found: the shot leaves from the range's start") end
	if not info.ballistic and not melee and not info.thrown then table.insert(notes, "hitscan (ballistic = false): a tracer, no round") end
	if info.casesOnFire == 0 and info.casesOnReload == 0 then table.insert(notes, "throws no cases (shells)") end
	local cases
	if info.casesOnFire > 0 then
		cases = ("x%d on each shot"):format(info.casesOnFire)
	elseif info.casesOnReload > 0 then
		cases = ("x%d on reload -- thrown just after the shot here"):format(info.casesOnReload)
	else
		cases = "none"
	end
	UI.Label(sec, ("%s: round %s at %d studs/s, drop %s; case %s, %s"):format(entry.module.Name,
		info.bulletModel and info.bulletModel.Name or "sphere", info.bulletSpeed, tostring(info.bulletDrop),
		info.caseModel and info.caseModel.Name or "cylinder", cases), { small = true })
	if #notes > 0 then
		UI.Label(sec, table.concat(notes, "; "), { small = true, color = "ErrorText" })
	end

	local slowRow = UI.Row(sec)
	UI.Label(slowRow, "Slow motion", { width = UDim.new(0, 90), small = true })
	local slowBox = UI.TextBox(slowRow, "0.05", UDim.new(0, 60))
	slowBox.Text = slowText
	slowBox.FocusLost:Connect(function()
		if tonumber(slowBox.Text) then slowText = slowBox.Text else slowBox.Text = slowText end
	end)
	UI.Label(slowRow, "of full speed (0.05: a twentieth)", { dim = true, small = true, width = UDim.new(1, -160) })

	local function go(passes)
		ShotTest.Run(info, {
			passes = passes,
			slow = tonumber(slowText) or 0.05,
			status = function(text) ctx.setStatus(text) end,
			onDone = function() ctx.rebuild() end,
		})
		ctx.rebuild()
	end
	local buttons = UI.Grid(sec, 120, 22)
	if ShotTest.Running() then
		UI.Button(buttons, "Stop", function() ShotTest.Stop() ctx.setStatus("Shot test stopped") ctx.rebuild() end)
	else
		UI.Button(buttons, "All", function() go(ShotTest.ALL) end, { active = true })
		UI.Button(buttons, "Full speed", function() go({ 1 }) end)
		UI.Button(buttons, "Slow motion", function() go({ 2 }) end)
		UI.Button(buttons, "Follow round", function() go({ 3, 4 }) end)
		UI.Button(buttons, "Follow case", function() go({ 5, 6 }) end)
		UI.Button(buttons, "From the side", function() go({ 7, 8 }) end)
	end
end

--=====================================================================
-- TEXTURES
--=====================================================================

local SURFACE_ORDER = { "default", "concrete", "metal", "wood", "glass", "dirt", "grass", "sand",
	"snow", "ice", "water", "plastic", "fabric", "flesh" }

local function cleanTexture(t)
	if type(t) == "number" then return "rbxassetid://" .. string.format("%d", t) end
	if type(t) == "string" and string.match(t, "^%d+$") then return "rbxassetid://" .. t end
	return type(t) == "string" and t or ""
end

-- A small picture of an image, tinted as it is drawn.
local function thumb(parent, image, tint, tip)
	local frame = Instance.new("ImageLabel")
	frame.Size = UDim2.fromOffset(34, 34)
	frame.BackgroundColor3 = Color3.fromRGB(24, 26, 30)
	frame.BorderSizePixel = 0
	frame.Image = image or ""
	frame.ImageColor3 = tint or Color3.new(1, 1, 1)
	frame.ScaleType = Enum.ScaleType.Fit
	frame.Parent = parent
	if tip then frame:SetAttribute("Tip", tip) end
	return frame
end
ProjectileTab.Thumb = thumb

-- ReplicatedStorage.GlacierModules.ImpactEffects, read fresh (a copy, so an edit shows).
local function impactData()
	local module = (ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):FindFirstChild("ImpactEffects")
	if not (module and module:IsA("ModuleScript")) then return nil end
	local ok, data = pcall(function() return require(module:Clone()) end)
	if ok and type(data) == "table" then return data end
	return nil
end

-- WeaponFX, with WeaponFXImages' ids as they are now (copies, as above).
local function weaponFX()
	local folder = ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage
	local module, ids = folder:FindFirstChild("WeaponFX"), folder:FindFirstChild("WeaponFXImages")
	if not (module and ids and module:IsA("ModuleScript") and ids:IsA("ModuleScript")) then return nil end
	local ok, fx = pcall(function()
		local fx = require(module:Clone())
		fx.Use(require(ids:Clone()))
		return fx
	end)
	return ok and type(fx) == "table" and fx or nil
end

local function texturesSection(body)
	local sec = UI.Section(body, "TEXTURES", true)
	local data = impactData()
	if not data or type(data.Surfaces) ~= "table" then
		UI.Label(sec, "ReplicatedStorage.GlacierModules.ImpactEffects did not load.", { color = "ErrorText", small = true })
		return
	end
	UI.Label(sec, "What each surface throws up where a shot lands (ImpactEffects): each emitter's image, tinted its colour, "
		.. "then its bullet hole. A painted one (WeaponFXImages, once its id is in) shows as its whole sheet of frames; "
		.. "the rest are Roblox's own. Change them in ReplicatedStorage.GlacierModules: WeaponFXImages for the painted, "
		.. "ImpactEffects for the others (TEX at the top, or an emitter's texture).",
		{ dim = true, small = true })
	local fx = weaponFX()
	-- The picture `sheet` is drawn with now, or `other` while it has none.
	local function drawn(sheet, other)
		return sheet and fx and fx.Painted(sheet) or other
	end
	for _, name in ipairs(SURFACE_ORDER) do
		local def = data.Surfaces[name]
		if def then
			local row = UI.Row(sec, 38)
			UI.Label(row, name, { width = UDim.new(0, 70), small = true })
			for _, spec in ipairs(def.emit or {}) do
				local c = spec.color
				local tint = typeof(c) == "Color3" and c or (type(c) == "table" and typeof(c[1]) == "Color3" and c[1]) or nil
				thumb(row, drawn(spec.sheet, cleanTexture(spec.texture)), tint)
			end
			if def.hole ~= false then
				UI.Label(row, "hole", { width = UDim.new(0, 30), small = true, dim = true })
				thumb(row, drawn(def.holeSheet, def.hole and cleanTexture(def.hole) or "rbxassetid://6032220890"))
			end
		end
	end
	local flash = UI.Row(sec, 38)
	UI.Label(flash, "muzzle flash", { width = UDim.new(0, 70), small = true })
	thumb(flash, drawn("flash", "rbxasset://textures/particles/fire_main.dds"), Color3.fromRGB(255, 196, 120))
	thumb(flash, drawn("jet", "rbxasset://textures/particles/fire_main.dds"), Color3.fromRGB(255, 225, 190))
	thumb(flash, drawn("spark", "rbxasset://textures/particles/sparkles_main.dds"), Color3.fromRGB(255, 225, 190))
	thumb(flash, drawn("puff", "rbxasset://textures/particles/smoke_main.dds"), Color3.fromRGB(170, 170, 170))
	thumb(flash, drawn("arcs", "rbxasset://textures/particles/sparkles_main.dds"), Color3.fromRGB(150, 190, 255))
	UI.Label(flash, "core, jet, sparks, smoke, arcs (a weapon's own: Weapons tab)", { dim = true, small = true, width = UDim.new(1, -276) })
end

function ProjectileTab.Render(body, ctx)
	local list = candidates()
	if chosen and not (chosen.inst and chosen.inst.Parent) then chosen = nil end
	if not chosen and list[1] then chosen = list[1] end

	local pick = UI.Section(body, "BULLETS, CASES & THROWN THINGS", false)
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
	local sec = UI.Section(body, string.upper(inst.Name), false)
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

-- The shot test and the textures, after the model being turned.
local renderModels = ProjectileTab.Render
function ProjectileTab.Render(body, ctx)
	renderModels(body, ctx)
	shotTestSection(body, ctx)
	texturesSection(body)
end

return ProjectileTab
