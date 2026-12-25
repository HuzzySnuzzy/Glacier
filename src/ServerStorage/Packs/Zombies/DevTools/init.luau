-- ModuleScript: Zombies/DevTools
--
-- THE ZOMBIES PACK'S PART OF GLACIER DEV TOOLS (its Hooks tab): what the
-- Mystery Crate holds, what the Upgrader makes of each gun, the power-ups
-- and how they look, the HUD's icons -- all in the pack's
-- Gamemodes/Zombies/Loot module, which this reads and writes (Save, one
-- Ctrl+Z) -- and the places on the map for the crate and the upgrader:
--
--   Mystery Crate   its price, when it moves on, and each gun in it with how
--                   often it comes up (none ticked: every installed gun)
--   Upgrader        its price, the name it adds, how much better a gun gets
--                   (times each number), and a gun of its own: becomes
--                   another weapon, or its own name
--   Power-ups       how often they drop, for how long, which ones, and each
--                   one's mesh and colour (the glow and size shared); seen
--                   in the corner of the 3D view, or all of them, glowing
--                   and turning, where the camera looks
--   Icons           an image for each perk and each thing the easter egg
--                   has you carry
--   Craftables      things built at a workbench from parts round the map:
--                   a new one (1 to 6 parts) on a sample bench, its looks
--                   kept in the pack, part spots and benches (CraftTools)
--   On the map      a crate place or an upgrader put down where you look,
--                   and the ones there selected
--   Make a map      a new map, and its windows, doors, wall buys, perks,
--                   spawns and clips, and a check of it (MapMaker)
--
-- Dev Tools runs a copy of this (Studio only; the game never does) and
-- hands it its widget kit in ctx: see the plugin's Hooks module. Plain Lua
-- 5.1, as the plugin is.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local CollectionService = game:GetService("CollectionService")
local Selection = game:GetService("Selection")
local ChangeHistoryService = game:GetService("ChangeHistoryService")
local RunService = game:GetService("RunService")

local LootSource = require(script.LootSource)
local MapMaker = require(script.MapMaker)
local MachineTools = require(script.MachineTools)
local CraftTools = require(script.CraftTools)

-- Dev Tools' kits, from ctx each time it draws.
local UI, History, Maps, ScenePreview, SoundWriter

local ZombiesTab = {}

local POWERUPS = LootSource.POWERUPS
local BOOSTS = LootSource.BOOSTS
local lit = LootSource.Lit

local state = {
	pack = nil,     -- the Zombies pack (ctx.pack)
	plugin = nil,
	module = nil,   -- the Loot ModuleScript
	data = nil,     -- what it holds, as edited here
	dirty = false,
	guns = nil,     -- { { name, label, stats } }
	gunsKey = nil,  -- the weapon modules they were read from
	pick = nil,     -- the colour being picked: { id = power-up or "glow", color }
	scene = nil,    -- the power-ups shown in the world: { folder, conn, parts }
	soundsModule = nil,  -- the pack's Sounds module (nil until there is one)
	sounds = nil,        -- its keys, as edited here
	soundsDirty = false,
	crateMap = nil,      -- whose crate list is being edited: nil every map's, else a map's (crate.maps)
	newSpecial = "",     -- the name typed for a new special weapon
}

-- The upgraded shot as the pack ships it.
local DEFAULT_SHOT = "fire_upgraded"
local DEFAULT_SHOT_DEF = { ids = { "rbxassetid://10998895498" }, volume = 0.85, range = 300 }

--=====================================================================
-- READING
--=====================================================================

local function loadModule(module)
	local copy = module:Clone()
	local ok, result = pcall(require, copy)
	copy:Destroy()
	if not ok then return nil, tostring(result) end
	if type(result) ~= "table" then return nil, "it does not return a table" end
	return result
end

local function deepCopy(t)
	if type(t) ~= "table" then return t end
	local out = {}
	for k, v in pairs(t) do out[k] = deepCopy(v) end
	return out
end

local function packRoots()
	local out = {}
	local packs = ServerStorage:FindFirstChild("Packs")
	if packs then
		for _, root in ipairs(packs:GetChildren()) do table.insert(out, root) end
	end
	return out
end

local function findLoot()
	local own = state.pack
	if own then
		local modes = own:FindFirstChild("Gamemodes")
		local zombies = modes and modes:FindFirstChild("Zombies")
		local loot = zombies and zombies:FindFirstChild("Loot")
		if loot and loot:IsA("ModuleScript") then return loot, zombies end
	end
	for _, root in ipairs(packRoots()) do
		local modes = root:FindFirstChild("Gamemodes")
		local zombies = modes and modes:FindFirstChild("Zombies")
		local loot = zombies and zombies:FindFirstChild("Loot")
		if loot and loot:IsA("ModuleScript") then return loot, zombies end
	end
	return nil
end

local function isGun(stats)
	return type(stats) == "table" and (stats.fireRate ~= nil or stats.magSize ~= nil)
		and stats.throwable == nil and stats.Action ~= "throw" and stats.slot ~= "melee"
end

-- Every gun in every pack (and ReplicatedStorage.Weapons), by its name.
local function readGuns()
	local out, seen = {}, {}
	local function from(folder)
		if not folder then return end
		for _, d in ipairs(folder:GetDescendants()) do
			if d:IsA("ModuleScript") and not d:FindFirstAncestorWhichIsA("ModuleScript") and not seen[d.Name] then
				local stats = loadModule(d)
				if isGun(stats) then
					seen[d.Name] = true
					local label = (type(stats.name) == "string" and stats.name ~= "") and stats.name or d.Name
					table.insert(out, { name = d.Name, label = label, stats = stats })
				end
			end
		end
	end
	for _, root in ipairs(packRoots()) do from(root:FindFirstChild("Weapons")) end
	from(ReplicatedStorage:FindFirstChild("Weapons"))
	table.sort(out, function(a, b) return string.lower(a.label) < string.lower(b.label) end)
	return out
end

-- Every melee weapon (a knife to swing on the quick melee), by its name.
local function readKnives()
	local out, seen = {}, {}
	local function from(folder)
		if not folder then return end
		for _, d in ipairs(folder:GetDescendants()) do
			if d:IsA("ModuleScript") and not d:FindFirstAncestorWhichIsA("ModuleScript") and not seen[d.Name] then
				local stats = loadModule(d)
				if type(stats) == "table" and stats.slot == "melee" and stats.throwable == nil then
					seen[d.Name] = true
					local label = (type(stats.name) == "string" and stats.name ~= "") and stats.name or d.Name
					table.insert(out, { name = d.Name, label = label, stats = stats })
				end
			end
		end
	end
	for _, root in ipairs(packRoots()) do from(root:FindFirstChild("Weapons")) end
	from(ReplicatedStorage:FindFirstChild("Weapons"))
	table.sort(out, function(a, b) return string.lower(a.label) < string.lower(b.label) end)
	return out
end

-- The weapon modules there are now: when a pack goes in or comes out (the
-- Packs tab's Load), the guns are read again.
local function gunsKey()
	local bits = {}
	local function from(folder)
		if not folder then return end
		for _, d in ipairs(folder:GetDescendants()) do
			if d:IsA("ModuleScript") then table.insert(bits, d.Name) end
		end
	end
	for _, root in ipairs(packRoots()) do
		table.insert(bits, "#" .. root.Name)
		from(root:FindFirstChild("Weapons"))
	end
	from(ReplicatedStorage:FindFirstChild("Weapons"))
	return table.concat(bits, "|")
end

local function reload()
	state.module = findLoot()
	state.data, state.dirty = nil, false
	if state.module then
		local data, why = loadModule(state.module)
		if data then
			state.data = deepCopy(data)
		else
			state.error = why
		end
	end
	local d = state.data
	if d then
		d.crate = type(d.crate) == "table" and d.crate or {}
		d.crate.weapons = type(d.crate.weapons) == "table" and d.crate.weapons or {}
		d.crate.maps = type(d.crate.maps) == "table" and d.crate.maps or {}
		d.specials = type(d.specials) == "table" and d.specials or {}
		d.upgrade = type(d.upgrade) == "table" and d.upgrade or {}
		d.upgrade.boost = type(d.upgrade.boost) == "table" and d.upgrade.boost or {}
		d.upgrade.weapons = type(d.upgrade.weapons) == "table" and d.upgrade.weapons or {}
		d.powerups = type(d.powerups) == "table" and d.powerups or {}
		d.powerups.enabled = type(d.powerups.enabled) == "table" and d.powerups.enabled or {}
		d.powerups.looks = type(d.powerups.looks) == "table" and d.powerups.looks or {}
		d.icons = type(d.icons) == "table" and d.icons or {}
		d.icons.perks = type(d.icons.perks) == "table" and d.icons.perks or {}
		d.icons.items = type(d.icons.items) == "table" and d.icons.items or {}
		d.knife = type(d.knife) == "table" and d.knife or {}
		d.knife.default = type(d.knife.default) == "string" and d.knife.default or ""
		d.knife.maps = type(d.knife.maps) == "table" and d.knife.maps or {}
		d.start = type(d.start) == "table" and d.start or {}
		d.start.default = type(d.start.default) == "string" and d.start.default or ""
		d.start.maps = type(d.start.maps) == "table" and d.start.maps or {}
	end
	-- The pack's own sound keys (Sounds), where an upgraded gun's shot is.
	state.soundsModule = state.pack and state.pack:FindFirstChild("Sounds")
	if state.soundsModule and not state.soundsModule:IsA("ModuleScript") then state.soundsModule = nil end
	state.sounds, state.soundsDirty = nil, false
	if state.soundsModule then
		local defs = loadModule(state.soundsModule)
		if type(defs) == "table" then state.sounds = deepCopy(defs) end
	end
	state.sounds = state.sounds or { [DEFAULT_SHOT] = deepCopy(DEFAULT_SHOT_DEF) }
	state.guns = readGuns()
	state.knives = readKnives()
	state.gunsKey = gunsKey()
end

--=====================================================================
-- WRITING
--=====================================================================

local function writeSource(module, text)
	local ok = pcall(function()
		game:GetService("ScriptEditorService"):UpdateSourceAsync(module, function() return text end)
	end)
	if not ok then ok = pcall(function() module.Source = text end) end
	return ok
end

local function save(ctx)
	if not (state.module and state.data) then return end
	local text = LootSource.Render(state.data)
	local recording = nil
	pcall(function() recording = ChangeHistoryService:TryBeginRecording("Glacier: Zombies loot") end)
	local ok = writeSource(state.module, text)
	-- The pack's sound keys, when a shot was given as an id here.
	if ok and state.soundsDirty and state.sounds and state.pack then
		if not state.soundsModule then
			local m = Instance.new("ModuleScript")
			m.Name = "Sounds"
			m.Parent = state.pack
			state.soundsModule = m
		end
		ok = writeSource(state.soundsModule, LootSource.RenderSounds(state.sounds))
		if ok then state.soundsDirty = false end
	end
	if recording then
		pcall(function()
			ChangeHistoryService:FinishRecording(recording,
				ok and Enum.FinishRecordingOperation.Commit or Enum.FinishRecordingOperation.Cancel)
		end)
	end
	if ok then
		state.dirty = false
		ctx.setStatus("Saved Zombies/Loot -- it is read when a game of Zombies starts")
	else
		ctx.setStatus("Could not write Zombies/Loot", true)
	end
	ctx.rebuild()
end

--=====================================================================
-- PIECES
--=====================================================================

local function changed(ctx)
	state.dirty = true
	ctx.rebuild()
end

-- A number box: `get` reads it, `set` takes what was typed (nil: cleared).
local function numberBox(row, value, width, set, ctx)
	local box = UI.TextBox(row, "", UDim.new(0, width or 56))
	box.Text = value ~= nil and lit(value) or ""
	box.FocusLost:Connect(function()
		local typed = string.match(box.Text, "^%s*(.-)%s*$")
		if typed == "" then
			set(nil)
		else
			local n = tonumber(typed)
			if not n then
				box.Text = value ~= nil and lit(value) or ""
				return
			end
			set(n)
		end
		changed(ctx)
	end)
	return box
end

local function labelled(parent, text, value, set, ctx, width)
	local row = UI.Row(parent)
	UI.Label(row, text, { width = UDim.new(0, 150) })
	numberBox(row, value, width, set, ctx)
	return row
end

-- What a gun's numbers become, for the line under it.
local function preview(gun, entry, boost, suffix)
	local s = gun.stats
	local scale = {}
	for k, v in pairs(boost) do if type(v) == "number" then scale[k] = v end end
	if entry then for k, v in pairs(entry) do if type(v) == "number" then scale[k] = v end end end
	local function show(key, label)
		local base = s[key]
		local f = scale[key]
		if type(base) ~= "number" or not f or base == math.huge then return nil end
		local v = base * f
		if key == "magSize" or key == "maxReserve" then v = math.ceil(v - 1e-6) end
		return ("%s %s>%s"):format(label, lit(math.floor(base * 10 + 0.5) / 10), lit(math.floor(v * 10 + 0.5) / 10))
	end
	local bits = {}
	for _, pair in ipairs({ { "damage", "dmg" }, { "magSize", "mag" }, { "maxReserve", "res" }, { "fireRate", "rpm" }, { "reloadTime", "reload" } }) do
		local b = show(pair[1], pair[2])
		if b then table.insert(bits, b) end
	end
	local name = (entry and type(entry.name) == "string" and entry.name ~= "") and entry.name or (gun.label .. suffix)
	return name .. ":  " .. table.concat(bits, "  ")
end

local function entryKey(t, name)
	local want = string.lower(name)
	for k in pairs(t) do
		if string.lower(tostring(k)) == want then return k end
	end
	return name
end

--=====================================================================
-- ON THE MAP
--=====================================================================

local function parentFor()
	local first = Selection:Get()[1]
	if first and first:IsA("Folder") and first:IsDescendantOf(workspace) then return first end
	return Maps.Current() or workspace
end

-- Where the camera looks, on the ground (or 30 studs out).
local function lookPoint()
	local cam = workspace.CurrentCamera
	if not cam then return Vector3.new(0, 0, 0) end
	local from = cam.CFrame.Position
	local dir = cam.CFrame.LookVector * 300
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local hit = workspace:Raycast(from, dir, params)
	if hit then return hit.Position end
	return from + cam.CFrame.LookVector * 30
end

local function place(ctx, kind)
	local made = nil
	local ok, why = History.Record("Glacier: add " .. kind, function()
		local p = Instance.new("Part")
		p.Anchored = true
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		local at = lookPoint()
		if kind == "crate" then
			p.Name = "Crate_" .. tostring(#CollectionService:GetTagged("ZombieCrate") + 1)
			p.Size = Vector3.new(4.5, 2.5, 2)
			p.Material = Enum.Material.WoodPlanks
			p.Color = Color3.fromRGB(120, 86, 52)
			CollectionService:AddTag(p, "ZombieCrate")
		elseif kind == "card machine" then
			p.Name = "CardMachine_" .. tostring(#CollectionService:GetTagged("ZombieCardMachine") + 1)
			p.Size = Vector3.new(4, 7, 3)
			p.Material = Enum.Material.Metal
			p.Color = Color3.fromRGB(17, 28, 43)
			p:SetAttribute("Face", "Front")
			CollectionService:AddTag(p, "ZombieCardMachine")
		else
			p.Name = "Upgrader"
			p.Size = Vector3.new(3, 5, 3)
			p.Material = Enum.Material.DiamondPlate
			p.Color = Color3.fromRGB(60, 64, 80)
			p:SetAttribute("Cost", 5000)
			p:SetAttribute("Power", true)
			CollectionService:AddTag(p, "ZombieUpgrader")
		end
		p.CFrame = CFrame.new(at + Vector3.new(0, p.Size.Y / 2, 0))
		p.Parent = parentFor()
		made = p
	end)
	if ok and made then
		Selection:Set({ made })
		ctx.setStatus(("Put down %s in %s -- selected: move and turn it with Studio's tools"):format(made.Name, made.Parent.Name))
	else
		ctx.setStatus("Could not put it down: " .. tostring(why), true)
	end
end

local function tagged(tag)
	local out = {}
	for _, inst in ipairs(CollectionService:GetTagged(tag)) do
		if inst:IsDescendantOf(workspace) or inst:IsDescendantOf(game:GetService("ServerStorage")) then
			table.insert(out, inst)
		end
	end
	return out
end

--=====================================================================
-- HOW THE POWER-UPS LOOK
--=====================================================================

-- The game mode's Powerups module (a copy), for its Look, Build, Pose and
-- Breath: what is shown here is built the way the game builds it.
local function powerupsModule()
	local modes = state.pack and state.pack:FindFirstChild("Gamemodes")
	local zombies = modes and modes:FindFirstChild("Zombies")
	local src = zombies and zombies:FindFirstChild("Powerups")
	if not (src and src:IsA("ModuleScript")) then return nil, "the pack has no Gamemodes/Zombies/Powerups" end
	local key = ""
	pcall(function() key = src.Source end)
	if state.pu and state.puKey == key then return state.pu end
	local ok, mod = pcall(require, src:Clone())
	if not ok then return nil, tostring(mod) end
	if type(mod) ~= "table" or type(mod.Build) ~= "function" or type(mod.Look) ~= "function" then
		return nil, "Powerups has no Build and Look"
	end
	state.pu, state.puKey = mod, key
	return mod
end

local function rgbList(c)
	return { math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5) }
end

local function lookEntry(d, id)
	local looks = d.powerups.looks
	if type(looks[id]) ~= "table" then looks[id] = {} end
	return looks[id]
end

local function hideScene()
	local sc = state.scene
	state.scene = nil
	state.sceneToken = nil
	if sc then
		if sc.conn then sc.conn:Disconnect() end
		if sc.folder then sc.folder:Destroy() end
	end
end

-- Every power-up, built as the game builds it, in a row where the camera
-- looks: turning, bobbing, rocking, the light breathing, the sparks going
-- up. Not saved with the place; gone after a minute, or on Take away.
local function showScene(ctx)
	local Powerups, why = powerupsModule()
	if not Powerups then
		ctx.setStatus("Could not read the power-ups: " .. tostring(why), true)
		return
	end
	hideScene()
	local cfg = state.data.powerups
	local ids = {}
	for _, pu in ipairs(POWERUPS) do table.insert(ids, pu[1]) end
	local token = {}
	state.sceneToken = token
	local left, built = #ids, false
	local function build()
		if built or state.sceneToken ~= token then return end
		built = true
		local cam = workspace.CurrentCamera
		local at = lookPoint()
		local camPos = cam and cam.CFrame.Position or (at + Vector3.new(0, 5, 20))
		local back = Vector3.new(camPos.X - at.X, 0, camPos.Z - at.Z)
		if back.Magnitude < 1e-3 then back = Vector3.new(0, 0, 1) end
		back = back.Unit
		local right = Vector3.new(0, 1, 0):Cross(back).Unit
		local folder = Instance.new("Folder")
		folder.Name = "GlacierPowerupPreview"
		folder.Archivable = false
		local rows = {}
		local size = tonumber(cfg.size) or 2.4
		local gap = math.max(size * 1.9, 3)
		for i, id in ipairs(ids) do
			local part = Powerups.Build(id, Powerups.Look(id, cfg))
			local pos = at + right * ((i - (#ids + 1) / 2) * gap) + Vector3.new(0, 2.5, 0)
			local base = CFrame.lookAt(pos, pos + back)
			part.CFrame = base
			part.Archivable = false
			part.Parent = folder
			local light = part:FindFirstChild("Glow")
			local halo = part:FindFirstChild("Halo")
			table.insert(rows, {
				part = part, base = base, phase = i * 1.07,
				light = light, bright = light and light.Brightness or 0,
				halo = halo and halo:FindFirstChild("Image"),
			})
		end
		folder.Parent = workspace
		local started = os.clock()
		local conn
		conn = RunService.Heartbeat:Connect(function()
			local t = os.clock()
			if t - started > 60 or not folder.Parent then
				if state.scene and state.scene.folder == folder then hideScene() else conn:Disconnect() end
				return
			end
			for _, r in ipairs(rows) do
				r.part.CFrame = Powerups.Pose(r.base, t, r.phase)
				local b = Powerups.Breath(t, r.phase)
				if r.light then r.light.Brightness = r.bright * b end
				if r.halo then r.halo.ImageTransparency = math.clamp(0.75 - 0.3 * b, 0, 1) end
			end
		end)
		state.scene = { folder = folder, conn = conn }
		ctx.setStatus("The power-ups are where the camera looks, for a minute (not saved with the place)")
	end
	ctx.setStatus("Reading the power-ups' meshes...")
	for _, id in ipairs(ids) do
		local url = Powerups.Look(id, cfg).mesh
		if url then
			Powerups.Preload(url, function()
				left = left - 1
				if left <= 0 then build() end
			end)
		else
			left = left - 1
		end
	end
	if left <= 0 then build() end
	-- A mesh that never answers holds nothing up for long.
	task.delay(8, build)
end

-- One, in the corner of the 3D view (its mesh and colour; a view there
-- shows no light or sparks).
local function showOne(ctx, id, name)
	local Powerups, why = powerupsModule()
	if not Powerups then
		ctx.setStatus("Could not read the power-ups: " .. tostring(why), true)
		return
	end
	local look = Powerups.Look(id, state.data.powerups)
	local function put()
		local part = Powerups.Build(id, look)
		for _, d in ipairs(part:GetChildren()) do
			if not d:IsA("DataModelMesh") then d:Destroy() end
		end
		ScenePreview.Show("hooks", part, name .. (look.mesh and "" or " (no mesh: a box)"))
		part:Destroy()
	end
	if look.mesh then
		ctx.setStatus("Reading " .. name .. "'s mesh...")
		Powerups.Preload(look.mesh, function(ok)
			put()
			ctx.setStatus(ok and (name .. " is in the corner of the 3D view")
				or (name .. "'s mesh did not load: shown as uploaded"), not ok)
		end)
	else
		put()
	end
end

--=====================================================================
-- THE TAB
--=====================================================================

ZombiesTab.Title = "Zombies"

-- Leaving the Hooks tab (or Dev Tools closing): point markers come down.
function ZombiesTab.Leave()
	MachineTools.Leave()
	MapMaker.ShowArrows(false)
end

function ZombiesTab.Render(body, ctx)
	UI, History, Maps, ScenePreview, SoundWriter = ctx.UI, ctx.History, ctx.Maps, ctx.ScenePreview, ctx.SoundWriter
	if ctx.pack ~= state.pack then
		state.pack, state.module, state.data = ctx.pack, nil, nil
	end
	state.plugin = ctx.plugin
	if state.data == nil and state.module == nil then reload() end
	if state.gunsKey ~= gunsKey() then
		state.guns = readGuns()
		state.knives = readKnives()
		state.gunsKey = gunsKey()
	end

	local top = UI.Row(body)
	UI.Button(top, state.dirty and "Save (changed)" or "Save", function() save(ctx) end,
		{ width = 120, kind = state.dirty and "go" or nil })
	UI.Button(top, "Reload", function()
		reload()
		ctx.setStatus("Read Zombies/Loot and every gun again")
		ctx.rebuild()
	end, { width = 80 })
	UI.Button(top, "Open file", function()
		if state.module then pcall(function() state.plugin:OpenScript(state.module) end) end
	end, { width = 90 })

	-- MAKING A MAP (DevTools/MapMaker): first, and there with or without Loot.
	local gunNames = {}
	for _, g in ipairs(state.guns or {}) do table.insert(gunNames, g.name) end
	-- (A knife on a wall changes your knife.)
	for _, k in ipairs(state.knives or {}) do table.insert(gunNames, k.name) end
	MapMaker.Render(body, ctx, gunNames)

	if not state.module then
		UI.Label(body, "This pack has no Gamemodes/Zombies/Loot module to edit.", { small = true, color = "ErrorText" })
		return
	end
	if not state.data then
		UI.Label(body, "Zombies/Loot did not load: " .. tostring(state.error or "?"), { small = true, color = "ErrorText" })
		return
	end
	local d = state.data
	local guns = state.guns or {}

	-- ---- the Mystery Crate ----
	local crate = UI.Section(body, "Mystery Crate", true)
	UI.Label(crate, "Pay, and it makes a random gun; a beam of light marks where it is. Tag places for it ZombieCrate (below).", { small = true, dim = true })
	labelled(crate, "Cost", d.crate.cost, function(v) d.crate.cost = v end, ctx)
	labelled(crate, "Moves after (goes)", d.crate.moveAfter, function(v) d.crate.moveAfter = v end, ctx)
	labelled(crate, "Move chance (0-1)", d.crate.moveChance, function(v) d.crate.moveChance = v end, ctx)
	do
		local on = d.crate.upgraded == true
		local row = UI.Row(crate)
		UI.Button(row, (on and "[x] " or "[  ] ") .. "Upgraded weapons come out too", function()
			d.crate.upgraded = not on
			changed(ctx)
		end, { width = 240, left = true, active = on })
	end
	UI.Label(crate, "Upgraded: a quarter as often as their own gun -- another weapon (Upgrader \"becomes\") or the gun made better. A gun another one becomes (the Hellock, the Flintlock's) is left out of the crate unless ticked here. The host can change all of this in the lobby (MYSTERY CRATE).", { small = true, dim = true })
	-- WHOSE LIST: every map's (crate.weapons), or one map's own (crate.maps),
	-- used instead on that map.
	local zmaps = {}
	for _, entry in ipairs(Maps.List()) do
		local short = string.match(entry.map.Name, "^Zombies_(.+)$")
		if short then table.insert(zmaps, short) end
	end
	for key in pairs(d.crate.maps) do
		local seen = false
		for _, k in ipairs(zmaps) do if string.lower(k) == string.lower(tostring(key)) then seen = true end end
		if not seen then table.insert(zmaps, tostring(key)) end
	end
	table.sort(zmaps)
	local whose = UI.Row(crate)
	UI.Button(whose, "Every map", function()
		state.crateMap = nil
		ctx.rebuild()
	end, { width = 90, active = state.crateMap == nil })
	for _, short in ipairs(zmaps) do
		local own = d.crate.maps[entryKey(d.crate.maps, short)]
		UI.Button(whose, short .. ((type(own) == "table" and next(own) ~= nil) and " *" or ""), function()
			state.crateMap = short
			ctx.rebuild()
		end, { width = 90, active = state.crateMap == short })
	end
	local list
	if state.crateMap then
		local mk = entryKey(d.crate.maps, state.crateMap)
		d.crate.maps[mk] = type(d.crate.maps[mk]) == "table" and d.crate.maps[mk] or {}
		list = d.crate.maps[mk]
	else
		list = d.crate.weapons
	end
	local ticked = 0
	for _ in pairs(list) do ticked = ticked + 1 end
	if state.crateMap then
		UI.Label(crate, ticked == 0 and ("Nothing ticked: " .. state.crateMap .. " uses every map's list.") or
			(state.crateMap .. "'s own list (instead of every map's), and how often:"), { small = true, dim = true })
	else
		UI.Label(crate, ticked == 0 and "Nothing ticked: every installed gun, the same." or
			"In it, and how often (a bigger number comes up more):", { small = true, dim = true })
	end
	-- The guns, and the special weapons (made in the game from a gun).
	local choices = {}
	for _, g in ipairs(guns) do table.insert(choices, { name = g.name, label = g.label }) end
	local specialNames = {}
	for k in pairs(d.specials) do table.insert(specialNames, k) end
	table.sort(specialNames)
	for _, k in ipairs(specialNames) do
		local e = d.specials[k]
		local shown = (type(e) == "table" and type(e.name) == "string" and e.name ~= "") and e.name or k
		table.insert(choices, { name = k, label = shown .. " (special)" })
	end
	local quick = UI.Row(crate)
	UI.Button(quick, "All in", function()
		for _, g in ipairs(choices) do list[g.name] = list[g.name] or 1 end
		changed(ctx)
	end, { width = 70 })
	UI.Button(quick, "Clear", function()
		for k in pairs(list) do list[k] = nil end
		changed(ctx)
	end, { width = 70 })
	for _, g in ipairs(choices) do
		local key = entryKey(list, g.name)
		local weight = tonumber(list[key])
		local row = UI.Row(crate)
		UI.Button(row, (weight and "[x] " or "[  ] ") .. g.label, function()
			if weight then list[key] = nil else list[g.name] = 1 end
			changed(ctx)
		end, { width = 190, left = true, active = weight ~= nil })
		if weight then
			numberBox(row, weight, 44, function(v)
				list[key] = (v and v > 0) and v or nil
			end, ctx)
		end
	end

	-- ---- special weapons ----
	-- ---- the knife ----
	local kn = UI.Section(body, "Knife", true)
	UI.Label(kn, "The knife everyone starts each life with: its model, its swing and its meleeDamage on the quick melee. Engine's: sv_melee_knife (Bayonet). A map's own is over every map's. A knife on a wall buy (Make a map > Wall buy, with a knife's name) changes yours until you are out.", { small = true, dim = true })
	local knives = state.knives or {}
	local function knifeRow(label, current, set)
		local row = UI.Row(kn)
		UI.Label(row, label, { width = UDim.new(0, 110), small = true })
		UI.Button(row, "Engine's", function()
			set("")
			changed(ctx)
		end, { width = 80, active = current == "" })
		for _, k in ipairs(knives) do
			UI.Button(row, k.label, function()
				set(k.name)
				changed(ctx)
			end, { width = 90, active = string.lower(current) == string.lower(k.name) })
		end
	end
	knifeRow("Every map", d.knife.default, function(v) d.knife.default = v end)
	for _, short in ipairs(zmaps) do
		local key = entryKey(d.knife.maps, short)
		local current = tostring(d.knife.maps[key] or "")
		knifeRow(short, current, function(v)
			if v == "" then d.knife.maps[key] = nil else d.knife.maps[key] = v end
		end)
	end
	if #knives == 0 then
		UI.Label(kn, "No melee weapon (slot = \"melee\") is installed: the built-in knife is used.", { small = true, dim = true })
	end

	-- ---- the starting weapon ----
	local sw = UI.Section(body, "Starting weapon", true)
	UI.Label(sw, "The gun everyone starts each life with, and the companion soldiers too. A gun's name (M1911), or several with commas: the first one installed. A map's own is over every map's; blank uses every map's. None installed: sv_zombies_start_weapon (glock, USP).", { small = true, dim = true })
	local installed = {}
	for _, g in ipairs(state.guns or {}) do installed[string.lower(g.name)] = true end
	local function startRow(label, current, set, placeholder)
		local row = UI.Row(sw)
		UI.Label(row, label, { width = UDim.new(0, 110), small = true })
		local box = UI.TextBox(row, placeholder, UDim.new(0, 160))
		box.Text = current
		box.FocusLost:Connect(function()
			local typed = string.gsub(string.gsub(box.Text, "^%s+", ""), "%s+$", "")
			set(typed)
			changed(ctx)
		end)
		-- Whether any of it is installed here.
		if current ~= "" then
			local found = false
			for name in string.gmatch(current, "[^,%s]+") do
				if installed[string.lower(name)] then found = true end
			end
			UI.Label(row, found and "installed" or "not installed here", { small = true, dim = found })
		end
	end
	startRow("Every map", d.start.default, function(v) d.start.default = v end, "M1911")
	for _, short in ipairs(zmaps) do
		local key = entryKey(d.start.maps, short)
		startRow(short, tostring(d.start.maps[key] or ""), function(v)
			if v == "" then d.start.maps[key] = nil else d.start.maps[key] = v end
		end, "(every map's)")
	end

	local sp = UI.Section(body, "Special weapons", true)
	UI.Label(sp, "Each is made when a game starts from a gun that is installed, and looks like it. Only the Mystery Crate gives them, less often than a gun, and one at a time each. Chain: lightning jumps from the body it hits on to the next. Blast: a cone of force out of the muzzle instead of a round, throwing what it hits. Shock (with either, or alone): every body it strikes stands stunned and burns.", { small = true, dim = true })
	labelled(sp, "How often (0-1)", d.crate.specials or 0.25, function(v) d.crate.specials = v end, ctx)
	for _, key in ipairs(specialNames) do
		local e = d.specials[key]
		if type(e) == "table" then
			e.set = type(e.set) == "table" and e.set or {}
			local head = UI.Row(sp)
			UI.Label(head, key, { width = UDim.new(0, 150) })
			UI.Button(head, "Remove", function()
				d.specials[key] = nil
				changed(ctx)
			end, { width = 80 })
			local function textRow(label, value, set)
				local row = UI.Row(sp)
				UI.Label(row, label, { width = UDim.new(0, 150) })
				local box = UI.TextBox(row, "", UDim.new(0, 140))
				box.Text = tostring(value or "")
				box.FocusLost:Connect(function()
					set(string.match(box.Text, "^%s*(.-)%s*$"))
					changed(ctx)
				end)
			end
			textRow("Made from (a gun)", e.base, function(v) e.base = v end)
			textRow("Its name", e.name, function(v) e.name = (v ~= "" and v) or nil end)
			local kind = (type(e.set.chain) == "table" and "chain") or (type(e.set.blast) == "table" and "blast") or "none"
			local kinds = UI.Row(sp)
			UI.Label(kinds, "What it does", { width = UDim.new(0, 150) })
			for _, k in ipairs({ "chain", "blast", "none" }) do
				UI.Button(kinds, k, function()
					e.set.chain, e.set.blast = nil, nil
					if k == "chain" then
						e.set.chain = { hops = 4, range = 12, falloff = 0.8 }
					elseif k == "blast" then
						e.set.blast = { cone = 25, range = 20, falloff = 0.6, push = 80, lift = 25 }
					end
					changed(ctx)
				end, { width = 60, active = kind == k })
			end
			labelled(sp, "Damage", e.set.damage, function(v) e.set.damage = v end, ctx)
			labelled(sp, "Magazine", e.set.magSize, function(v) e.set.magSize = v end, ctx)
			labelled(sp, "Fire rate (a minute)", e.set.fireRate, function(v) e.set.fireRate = v end, ctx)
			labelled(sp, "Reload (s)", e.set.reloadTime, function(v) e.set.reloadTime = v end, ctx)
			if kind == "chain" then
				local c = e.set.chain
				labelled(sp, "Jumps", c.hops, function(v) c.hops = v end, ctx)
				labelled(sp, "Jump reach (studs)", c.range, function(v) c.range = v end, ctx)
				labelled(sp, "Each jump keeps (x)", c.falloff, function(v) c.falloff = v end, ctx)
			elseif kind == "blast" then
				local b = e.set.blast
				labelled(sp, "Cone (degrees)", b.cone, function(v) b.cone = v end, ctx)
				labelled(sp, "Reach (studs)", b.range, function(v) b.range = v end, ctx)
				labelled(sp, "Throw (studs/s)", b.push, function(v) b.push = v end, ctx)
				labelled(sp, "Lift (studs/s)", b.lift, function(v) b.lift = v end, ctx)
			end
			local shockRow = UI.Row(sp)
			UI.Label(shockRow, "Shock (stun, burn)", { width = UDim.new(0, 150) })
			local shocked = type(e.set.shock) == "table"
			for _, on in ipairs({ true, false }) do
				UI.Button(shockRow, on and "on" or "off", function()
					if on then
						e.set.shock = type(e.set.shock) == "table" and e.set.shock
							or { stun = 2, time = 3, dps = 300, percent = 0.3 }
					else
						e.set.shock = nil
					end
					changed(ctx)
				end, { width = 60, active = shocked == on })
			end
			if shocked then
				local k = e.set.shock
				labelled(sp, "Stunned for (s)", k.stun, function(v) k.stun = v end, ctx)
				labelled(sp, "Burns for (s)", k.time, function(v) k.time = v end, ctx)
				labelled(sp, "Burn a second", k.dps, function(v) k.dps = v end, ctx)
				labelled(sp, "Or x full health/s", k.percent, function(v) k.percent = v end, ctx)
			end
		end
	end
	local addRow = UI.Row(sp)
	local nameBox = UI.TextBox(addRow, "New_Special", UDim.new(0, 150))
	nameBox.Text = state.newSpecial or ""
	nameBox.FocusLost:Connect(function() state.newSpecial = nameBox.Text end)
	UI.Button(addRow, "Add a special weapon", function()
		local name = string.gsub(string.match(nameBox.Text, "^%s*(.-)%s*$") or "", "[^%w_]", "_")
		if name == "" then name = "Special_" .. tostring(#specialNames + 1) end
		if d.specials[name] then
			ctx.setStatus(name .. " is already one", true)
			return
		end
		d.specials[name] = {
			base = (guns[1] and guns[1].name) or "USP",
			name = string.gsub(name, "_", " "),
			set = { damage = 150, chain = { hops = 4, range = 12, falloff = 0.8 } },
		}
		state.newSpecial = ""
		changed(ctx)
	end, { width = 170 })

	-- ---- the Upgrader ----
	local up = UI.Section(body, "Upgrader", true)
	UI.Label(up, "A gun in, a better one out: the same gun with these numbers times what is below, or another weapon of its own. Tag machines ZombieUpgrader (below).", { small = true, dim = true })
	labelled(up, "Cost", d.upgrade.cost, function(v) d.upgrade.cost = v end, ctx)
	do
		local row = UI.Row(up)
		UI.Label(row, "Name it gets", { width = UDim.new(0, 150) })
		local box = UI.TextBox(row, " Mk II", UDim.new(0, 110))
		box.Text = tostring(d.upgrade.suffix or " Mk II")
		box.FocusLost:Connect(function()
			d.upgrade.suffix = box.Text
			changed(ctx)
		end)
	end
	do
		-- The camo every upgraded gun wears, over the player's own.
		local row = UI.Row(up)
		UI.Label(row, "Upgraded camo", { width = UDim.new(0, 150) })
		local box = UI.TextBox(row, "Obsidian (blank: none)", UDim.new(0, 150))
		box.Text = tostring(d.upgrade.camo == nil and "Obsidian" or d.upgrade.camo)
		box.FocusLost:Connect(function()
			d.upgrade.camo = box.Text
			changed(ctx)
		end)
	end
	-- ITS SHOT: a sound key, or an id (written into the pack's Sounds as a
	-- key, so everyone near hears it too).
	local function shotIdOf(key)
		local def = state.sounds and state.sounds[key]
		local first = type(def) == "table" and type(def.ids) == "table" and def.ids[1]
		return first and string.match(tostring(first), "%d+") or nil
	end
	local function setShot(typed, keyForId)
		typed = string.match(tostring(typed or ""), "^%s*(.-)%s*$")
		if typed == "" then return nil end
		local digits = string.match(typed, "^(%d+)$") or string.match(typed, "^rbxassetid://(%d+)$")
		if digits then
			local def = state.sounds[keyForId] or deepCopy(DEFAULT_SHOT_DEF)
			def.ids = { "rbxassetid://" .. digits }
			state.sounds[keyForId] = def
			state.soundsDirty = true
			return keyForId
		end
		return typed
	end
	local function playShot(key)
		local id = string.match(tostring(key or ""), "^%d+$") or shotIdOf(key)
		if not id then
			ctx.setStatus(tostring(key) .. " is not one of this pack's sounds (an engine or other pack's key plays in game)", true)
			return
		end
		local def = state.sounds[key]
		SoundWriter.Preview(id, function(ok, why)
			if not ok then ctx.setStatus("Could not play " .. id .. ": " .. tostring(why), true) end
		end, type(def) == "table" and tonumber(def.volume) or 0.85)
	end
	do
		local current = (d.upgrade.sound ~= nil and d.upgrade.sound ~= "") and tostring(d.upgrade.sound) or DEFAULT_SHOT
		local row = UI.Row(up)
		UI.Label(row, "Shot (every upgraded gun)", { width = UDim.new(0, 150) })
		local box = UI.TextBox(row, "a sound key, or an id", UDim.new(0, 120))
		box.Text = current
		box.FocusLost:Connect(function()
			local v = setShot(box.Text, DEFAULT_SHOT)
			d.upgrade.sound = v or DEFAULT_SHOT
			changed(ctx)
		end)
		UI.Button(row, "Play", function() playShot(current) end, { width = 50 })
		local id = shotIdOf(current)
		UI.Label(up, (id and ("%s is %s. "):format(current, id) or "")
			.. "A key is heard by everyone near; an id typed here becomes the pack's " .. DEFAULT_SHOT
			.. " (in its Sounds, on Save). A gun's own shot below, or a FireUpgraded in its module, comes first; one that becomes another weapon fires as that one does.",
			{ small = true, dim = true })
	end
	UI.Label(up, "Every gun's numbers times (blank: unchanged):", { small = true, dim = true })
	for _, b in ipairs(BOOSTS) do
		labelled(up, b[2], d.upgrade.boost[b[1]], function(v) d.upgrade.boost[b[1]] = v end, ctx)
	end
	UI.Label(up, "Each gun -- \"becomes\" another weapon's name, or its own upgraded name:", { small = true, dim = true })
	for _, g in ipairs(guns) do
		local key = entryKey(d.upgrade.weapons, g.name)
		local entry = d.upgrade.weapons[key]
		local row = UI.Row(up)
		UI.Label(row, g.label, { width = UDim.new(0, 100) })
		local to = UI.TextBox(row, "becomes", UDim.new(0, 90))
		to.Text = (entry and entry.to) or ""
		local nm = UI.TextBox(row, g.label .. tostring(d.upgrade.suffix or ""), UDim.new(0, 110))
		nm.Text = (entry and entry.name) or ""
		local function commit()
			local e = d.upgrade.weapons[key] or {}
			e.to = to.Text ~= "" and to.Text or nil
			e.name = nm.Text ~= "" and nm.Text or nil
			local any = false
			for _ in pairs(e) do any = true end
			d.upgrade.weapons[key] = any and e or nil
			changed(ctx)
		end
		to.FocusLost:Connect(commit)
		nm.FocusLost:Connect(commit)
		if not (entry and entry.to) then
			UI.Label(up, "    " .. preview(g, entry, d.upgrade.boost, tostring(d.upgrade.suffix or "")), { small = true, dim = true })
			-- Its own shot (blank: the one above).
			local shotRow = UI.Row(up)
			UI.Label(shotRow, "", { width = UDim.new(0, 12) })
			UI.Label(shotRow, "its shot", { small = true, dim = true, width = UDim.new(0, 60) })
			local shot = UI.TextBox(shotRow, "(every gun's)", UDim.new(0, 150))
			shot.Text = (entry and entry.sound ~= nil) and tostring(entry.sound) or ""
			shot.FocusLost:Connect(function()
				local own = DEFAULT_SHOT .. "_" .. string.lower((string.gsub(g.name, "[^%w]", "")))
				local v = setShot(shot.Text, own)
				local e = d.upgrade.weapons[key] or {}
				e.sound = v
				local any = false
				for _ in pairs(e) do any = true end
				d.upgrade.weapons[key] = any and e or nil
				changed(ctx)
			end)
			if entry and entry.sound then
				UI.Button(shotRow, "Play", function() playShot(entry.sound) end, { width = 50 })
			end
		end
	end

	-- ---- power-ups ----
	local pu = UI.Section(body, "Power-ups", true)
	UI.Label(pu, "Dropped now and then where a zombie dies; walk into one to take it, for everyone.", { small = true, dim = true })
	labelled(pu, "Chance a kill (0-1)", d.powerups.chance, function(v) d.powerups.chance = v end, ctx)
	labelled(pu, "Most a round", d.powerups.perRound, function(v) d.powerups.perRound = v end, ctx)
	labelled(pu, "Lies there (s)", d.powerups.life, function(v) d.powerups.life = v end, ctx)
	labelled(pu, "Timed ones last (s)", d.powerups.duration, function(v) d.powerups.duration = v end, ctx)
	local Powerups = powerupsModule()
	local function colourNow(id)
		if Powerups then
			local look = Powerups.Look(id == "glow" and POWERUPS[1][1] or id, d.powerups)
			return id == "glow" and look.glow or look.colour
		end
		return Color3.fromRGB(255, 196, 70)
	end
	local function picker(parent, id, label)
		if not (state.pick and state.pick.id == id) then return end
		UI.ColorPicker(parent, state.pick.color, function(c) state.pick.color = c end, function(c)
			if id == "glow" then
				d.powerups.glow = rgbList(c)
			else
				lookEntry(d, id).colour = rgbList(c)
			end
			state.pick = nil
			ctx.setStatus(label .. ": " .. UI.Hex(c))
			changed(ctx)
		end, "Use this colour")
	end
	local function swatch(row, id)
		local c = colourNow(id)
		UI.Swatch(row, c, function()
			if state.pick and state.pick.id == id then
				state.pick = nil
			else
				state.pick = { id = id, color = c }
			end
			ctx.rebuild()
		end, state.pick ~= nil and state.pick.id == id)
	end

	UI.Label(pu, "EACH ONE", { small = true, bold = true })
	UI.Label(pu, "A mesh id each, shown in neon of its colour (the square: click it to change). No mesh: a glowing box with its name over it. See puts one in the corner of the 3D view.", { small = true, dim = true })
	for _, p in ipairs(POWERUPS) do
		local id = p[1]
		local on = d.powerups.enabled[id] ~= false
		local row = UI.Row(pu)
		UI.Button(row, (on and "[x] " or "[  ] ") .. p[2], function()
			d.powerups.enabled[id] = not on
			changed(ctx)
		end, { width = 130, left = true, active = on })
		UI.Label(row, p[3], { small = true, dim = true, width = UDim.new(1, -140) })
		local looks = UI.Row(pu)
		UI.Label(looks, "", { width = UDim.new(0, 8) })
		swatch(looks, id)
		local entry = d.powerups.looks[id]
		local box = UI.TextBox(looks, "mesh id", UDim.new(0, 130))
		box.Text = (type(entry) == "table" and string.match(tostring(entry.mesh or ""), "%d+")) or ""
		box.FocusLost:Connect(function()
			local typed = string.match(box.Text, "%d+")
			local e = lookEntry(d, id)
			if (e.mesh or "") ~= (typed or "") then
				e.mesh = typed
				changed(ctx)
			end
		end)
		UI.Button(looks, "See", function() showOne(ctx, id, p[2]) end, { width = 50 })
		picker(pu, id, p[2])
	end

	UI.Label(pu, "ALL OF THEM", { small = true, bold = true })
	labelled(pu, "Size (studs across)", d.powerups.size, function(v) d.powerups.size = v end, ctx)
	do
		local row = UI.Row(pu)
		UI.Label(row, "Glow (light, sparks)", { width = UDim.new(0, 150) })
		swatch(row, "glow")
		picker(pu, "glow", "Glow")
	end
	local sceneRow = UI.Row(pu)
	UI.Button(sceneRow, state.scene and "Show them again" or "Show them where I look", function()
		showScene(ctx)
	end, { width = 170, kind = "go" })
	if state.scene then
		UI.Button(sceneRow, "Take them away", function()
			hideScene()
			ctx.setStatus("Took the power-ups away")
			ctx.rebuild()
		end, { width = 120 })
	end
	UI.Label(pu, "In the world they turn, bob and rock, their light breathing, sparks going up -- as in a game (unsaved edits too). Save to keep them.", { small = true, dim = true })
	if not Powerups then
		UI.Label(pu, "The pack's Gamemodes/Zombies/Powerups module did not load, so the colours here are guesses and nothing can be shown.", { small = true, color = "ErrorText" })
	end

	-- ---- icons ----
	local ic = UI.Section(body, "Icons", true)
	UI.Label(ic, "What the HUD shows for each perk you have, and for what the easter egg has you carrying (after the perks, edged in gold). An image id each; blank shows its initials on its colour.", { small = true, dim = true })
	local function iconRow(parent, labelText, get, set)
		local row = UI.Row(parent, 30)
		local pic = Instance.new("ImageLabel")
		pic.Size = UDim2.fromOffset(28, 28)
		pic.BackgroundColor3 = Color3.fromRGB(30, 32, 38)
		pic.BorderSizePixel = 0
		pic.ScaleType = Enum.ScaleType.Fit
		local id = string.match(tostring(get() or ""), "%d+")
		pic.Image = id and ("rbxassetid://" .. id) or ""
		pic.Parent = row
		UI.Label(row, labelText, { width = UDim.new(0, 110) })
		local box = UI.TextBox(row, "image id", UDim.new(0, 130))
		box.Text = id or ""
		box.FocusLost:Connect(function()
			local typed = string.match(box.Text, "%d+")
			set(typed or "")
			changed(ctx)
		end)
	end
	UI.Label(ic, "Perks", { small = true, bold = true })
	local perkNames = { ironhide = "Iron Hide", quickhands = "Quickhands", rapidround = "Rapid Round",
		fleetfoot = "Fleet Foot", thirdhand = "Third Hand", secondwind = "Second Wind" }
	for _, id in ipairs(LootSource.PERKS) do
		iconRow(ic, perkNames[id] or id, function() return d.icons.perks[id] end, function(v) d.icons.perks[id] = v end)
	end
	-- Carried things: every ZombieEgg part's Gives in the maps here, and any
	-- named already.
	local items, seen = {}, {}
	local function addItem(name)
		name = tostring(name or "")
		if name ~= "" and not seen[string.lower(name)] then
			seen[string.lower(name)] = true
			table.insert(items, name)
		end
	end
	for name in pairs(d.icons.items) do addItem(name) end
	for _, inst in ipairs(tagged("ZombieEgg")) do addItem(inst:GetAttribute("Gives")) end
	table.sort(items, function(a, b) return string.lower(a) < string.lower(b) end)
	UI.Label(ic, "Carried (the easter egg's Gives)", { small = true, bold = true })
	for _, name in ipairs(items) do
		iconRow(ic, name, function() return d.icons.items[name] end, function(v) d.icons.items[name] = v end)
	end
	local addRow = UI.Row(ic)
	local newName = UI.TextBox(addRow, "another thing's name", UDim.new(0, 170))
	UI.Button(addRow, "Add", function()
		local name = string.match(newName.Text, "^%s*(.-)%s*$")
		if name ~= "" then
			d.icons.items[name] = d.icons.items[name] or ""
			changed(ctx)
		end
	end, { width = 60 })

	-- ---- craftables (CraftTools) ----
	CraftTools.Render(body, ctx, { UI = UI, History = History, parentFor = parentFor })

	-- ---- on the map ----
	local map = UI.Section(body, "On the map", true)
	local crates, ups, cards = tagged("ZombieCrate"), tagged("ZombieUpgrader"), tagged("ZombieCardMachine")
	UI.Label(map, ("%d Mystery Crate place%s, %d upgrader%s, %d card machine%s. A new one goes where the camera looks, into the selected folder or the map being edited."):format(
		#crates, #crates == 1 and "" or "s", #ups, #ups == 1 and "" or "s", #cards, #cards == 1 and "" or "s"), { small = true, dim = true })
	if #cards == 0 then UI.Label(map, "With no card machine on the map, nobody has a card in it.", { small = true }) end
	local r1 = UI.Row(map)
	UI.Button(r1, "Add a crate place", function() place(ctx, "crate") end, { width = 140 })
	UI.Button(r1, "Add an upgrader", function() place(ctx, "upgrader") end, { width = 140 })
	local r2 = UI.Row(map)
	UI.Button(r2, "Select crate places", function()
		Selection:Set(crates)
		ctx.setStatus(("%d selected -- give one Start to have it start there"):format(#crates))
	end, { width = 140 })
	UI.Button(r2, "Select upgraders", function()
		Selection:Set(ups)
		ctx.setStatus(("%d selected"):format(#ups))
	end, { width = 140 })
	local rc = UI.Row(map)
	UI.Button(rc, "Add a card machine", function() place(ctx, "card machine") end, { width = 140 })
	UI.Button(rc, "Select card machines", function()
		Selection:Set(cards)
		ctx.setStatus(("%d selected -- Face says which side its screen is on"):format(#cards))
	end, { width = 140 })
	-- Your own model for a machine, and where its guns go (MachineTools).
	MachineTools.Render(map, ctx, state.guns, UI, History)

	local traps, pads = tagged("ZombieTrap"), tagged("ZombieTeleporter")
	UI.Label(map, ("%d trap%s, %d teleporter%s. A trap is a handle (ZombieTrap) and trigger zones with the same Trap name; a teleporter is a pad, a mainframe, where it sends you and the scene's camera, all with the same Teleporter name. Their settings are attributes on the handle and the pad."):format(
		#traps, #traps == 1 and "" or "s", #pads, #pads == 1 and "" or "s"), { small = true, dim = true })
	local r3 = UI.Row(map)
	UI.Button(r3, "Add a trap", function() ZombiesTab.PlaceTrap(ctx) end, { width = 140 })
	UI.Button(r3, "Add a teleporter", function() ZombiesTab.PlaceTeleporter(ctx) end, { width = 140 })
	local r4 = UI.Row(map)
	UI.Button(r4, "Select traps", function()
		Selection:Set(traps)
		ctx.setStatus(("%d selected"):format(#traps))
	end, { width = 140 })
	UI.Button(r4, "Select teleporters", function()
		Selection:Set(pads)
		ctx.setStatus(("%d selected"):format(#pads))
	end, { width = 140 })
end

-- A box part, anchored, put down `at` (its bottom there).
local function box(name, size, colour, material, at, parent)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.Color = colour
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.CFrame = CFrame.new(at + Vector3.new(0, size.Y / 2, 0))
	p.Parent = parent
	return p
end

-- A name no other one of `tag` has: "Trap", "Trap2", ...
local function freeName(tag, attr, base)
	local used = {}
	for _, inst in ipairs(CollectionService:GetTagged(tag)) do used[tostring(inst:GetAttribute(attr) or base)] = true end
	if not used[base] then return base end
	local i = 2
	while used[base .. i] do i = i + 1 end
	return base .. i
end

-- A TRAP where the camera looks: its handle on the wall side, and a zone
-- (an engine trigger) in front of it with the same name.
function ZombiesTab.PlaceTrap(ctx)
	local made = {}
	local ok, why = History.Record("Glacier: add a trap", function()
		local at = lookPoint()
		local parent = parentFor()
		local name = freeName("ZombieTrap", "Trap", "Trap")
		local handle = box("TrapHandle_" .. name, Vector3.new(1.5, 3, 1), Color3.fromRGB(60, 64, 80),
			Enum.Material.DiamondPlate, at, parent)
		handle:SetAttribute("Trap", name)
		handle:SetAttribute("Cost", 1000)
		handle:SetAttribute("Duration", 25)
		handle:SetAttribute("Cooldown", 60)
		handle:SetAttribute("Power", true)
		handle:SetAttribute("HurtPerSecond", 40)
		handle:SetAttribute("Kind", "electric")
		CollectionService:AddTag(handle, "ZombieTrap")
		local zone = box("TrapZone_" .. name, Vector3.new(10, 8, 6), Color3.fromRGB(90, 170, 255),
			Enum.Material.ForceField, at + Vector3.new(0, 0, -6), parent)
		zone.Transparency = 0.6
		zone.CanCollide = false
		zone:SetAttribute("Trap", name)
		zone:SetAttribute("TriggerFor", "all")
		zone:SetAttribute("TriggerEnabled", false)
		CollectionService:AddTag(zone, "Trigger")
		made = { handle, zone }
	end)
	if ok then
		Selection:Set(made)
		ctx.setStatus("Put down a trap's handle and one zone -- add more zones with the same Trap name")
	else
		ctx.setStatus("Could not put it down: " .. tostring(why), true)
	end
end

-- A TELEPORTER where the camera looks: the pad, the mainframe a little way
-- off, where it sends you further on, and the scene's camera looking at it.
function ZombiesTab.PlaceTeleporter(ctx)
	local made = {}
	local ok, why = History.Record("Glacier: add a teleporter", function()
		local at = lookPoint()
		local parent = parentFor()
		local name = freeName("ZombieTeleporter", "Teleporter", "Teleporter")
		local pad = box("TeleportPad_" .. name, Vector3.new(8, 0.6, 8), Color3.fromRGB(80, 90, 110),
			Enum.Material.DiamondPlate, at, parent)
		pad:SetAttribute("Teleporter", name)
		pad:SetAttribute("Cost", 0)
		pad:SetAttribute("Power", true)
		pad:SetAttribute("LinkTime", 30)
		pad:SetAttribute("Duration", 25)
		pad:SetAttribute("Cooldown", 60)
		pad:SetAttribute("Radius", 6)
		pad:SetAttribute("SceneTime", 2.5)
		CollectionService:AddTag(pad, "ZombieTeleporter")
		local main = box("Mainframe_" .. name, Vector3.new(4, 6, 2), Color3.fromRGB(50, 56, 70),
			Enum.Material.Metal, at + Vector3.new(14, 0, 0), parent)
		main:SetAttribute("Teleporter", name)
		CollectionService:AddTag(main, "ZombieMainframe")
		local dest = box("TeleportDest_" .. name, Vector3.new(4, 0.4, 4), Color3.fromRGB(120, 200, 255),
			Enum.Material.Neon, at + Vector3.new(0, 0, -40), parent)
		dest:SetAttribute("Teleporter", name)
		dest.CanCollide = false
		CollectionService:AddTag(dest, "ZombieTeleportDest")
		local cam = box("TeleportCamera_" .. name, Vector3.new(1, 1, 2), Color3.fromRGB(255, 214, 90),
			Enum.Material.Neon, at + Vector3.new(-12, 8, -12), parent)
		cam.CFrame = CFrame.lookAt(cam.Position, at + Vector3.new(0, 2, 0))
		cam.Transparency = 0.5
		cam.CanCollide = false
		cam:SetAttribute("Teleporter", name)
		CollectionService:AddTag(cam, "ZombieTeleportCamera")
		made = { pad, main, dest, cam }
	end)
	if ok then
		Selection:Set(made)
		ctx.setStatus("Put down a teleporter: the pad, its mainframe, where it sends you and the scene's camera (it looks out of its front)")
	else
		ctx.setStatus("Could not put it down: " .. tostring(why), true)
	end
end

return ZombiesTab
