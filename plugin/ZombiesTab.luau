-- ModuleScript: ZombiesTab
--
-- THE ZOMBIES TAB: what the Zombies pack's Mystery Crate holds, what its
-- Upgrader makes of each gun, and its power-ups -- all in the pack's
-- Gamemodes/Zombies/Loot module, which this reads and writes (Save, one
-- Ctrl+Z) -- and the places on the map for both:
--
--   Mystery Crate   its price, when it moves on, and each gun in it with how
--                   often it comes up (none ticked: every installed gun)
--   Upgrader        its price, the name it adds, how much better a gun gets
--                   (times each number), and a gun of its own: becomes
--                   another weapon, or its own name
--   Power-ups       how often they drop, for how long, which ones
--   On the map      a crate place or an upgrader put down where you look,
--                   and the ones there selected
--
-- Plain Lua 5.1, as the plugin is.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Selection = game:GetService("Selection")
local ChangeHistoryService = game:GetService("ChangeHistoryService")

local UI = require(script.Parent.UI)
local History = require(script.Parent.History)
local Registry = require(script.Parent.Registry)
local Maps = require(script.Parent.Maps)
local LootSource = require(script.Parent.LootSource)

local ZombiesTab = {}

local POWERUPS = LootSource.POWERUPS
local BOOSTS = LootSource.BOOSTS
local lit = LootSource.Lit

local state = {
	module = nil,   -- the Loot ModuleScript
	data = nil,     -- what it holds, as edited here
	dirty = false,
	guns = nil,     -- { { name, label, stats } }
	gunFilter = "",
}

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
	local packs = Registry.PacksFolder()
	if packs then
		for _, root in ipairs(packs:GetChildren()) do table.insert(out, root) end
	end
	return out
end

local function findLoot()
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
		d.upgrade = type(d.upgrade) == "table" and d.upgrade or {}
		d.upgrade.boost = type(d.upgrade.boost) == "table" and d.upgrade.boost or {}
		d.upgrade.weapons = type(d.upgrade.weapons) == "table" and d.upgrade.weapons or {}
		d.powerups = type(d.powerups) == "table" and d.powerups or {}
		d.powerups.enabled = type(d.powerups.enabled) == "table" and d.powerups.enabled or {}
		d.icons = type(d.icons) == "table" and d.icons or {}
		d.icons.perks = type(d.icons.perks) == "table" and d.icons.perks or {}
		d.icons.items = type(d.icons.items) == "table" and d.icons.items or {}
	end
	state.guns = readGuns()
end

--=====================================================================
-- WRITING
--=====================================================================

local function save(ctx)
	if not (state.module and state.data) then return end
	local text = LootSource.Render(state.data)
	local recording = nil
	pcall(function() recording = ChangeHistoryService:TryBeginRecording("Glacier: Zombies loot") end)
	local ok = pcall(function()
		game:GetService("ScriptEditorService"):UpdateSourceAsync(state.module, function() return text end)
	end)
	if not ok then ok = pcall(function() state.module.Source = text end) end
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
-- THE TAB
--=====================================================================

function ZombiesTab.Render(body, ctx)
	if state.data == nil and state.module == nil then reload() end

	local top = UI.Row(body)
	UI.Button(top, state.dirty and "Save (changed)" or "Save", function() save(ctx) end,
		{ width = 120, kind = state.dirty and "go" or nil })
	UI.Button(top, "Reload", function()
		reload()
		ctx.setStatus("Read Zombies/Loot and every gun again")
		ctx.rebuild()
	end, { width = 80 })
	UI.Button(top, "Open file", function()
		if state.module then pcall(function() plugin:OpenScript(state.module) end) end
	end, { width = 90 })

	if not state.module then
		UI.Label(body, "No Zombies pack here: the Zombies pack's Gamemodes/Zombies/Loot module was not found under ServerStorage.Packs (install it from the Packs tab).", { small = true, color = "ErrorText" })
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
	local ticked = 0
	for _ in pairs(d.crate.weapons) do ticked = ticked + 1 end
	UI.Label(crate, ticked == 0 and "Nothing ticked: every installed gun, the same." or
		"In it, and how often (a bigger number comes up more):", { small = true, dim = true })
	local quick = UI.Row(crate)
	UI.Button(quick, "All in", function()
		for _, g in ipairs(guns) do d.crate.weapons[g.name] = d.crate.weapons[g.name] or 1 end
		changed(ctx)
	end, { width = 70 })
	UI.Button(quick, "Clear", function()
		d.crate.weapons = {}
		changed(ctx)
	end, { width = 70 })
	for _, g in ipairs(guns) do
		local key = entryKey(d.crate.weapons, g.name)
		local weight = tonumber(d.crate.weapons[key])
		local row = UI.Row(crate)
		UI.Button(row, (weight and "[x] " or "[  ] ") .. g.label, function()
			if weight then d.crate.weapons[key] = nil else d.crate.weapons[g.name] = 1 end
			changed(ctx)
		end, { width = 190, left = true, active = weight ~= nil })
		if weight then
			numberBox(row, weight, 44, function(v)
				d.crate.weapons[key] = (v and v > 0) and v or nil
			end, ctx)
		end
	end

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
		end
	end

	-- ---- power-ups ----
	local pu = UI.Section(body, "Power-ups", true)
	UI.Label(pu, "Dropped now and then where a zombie dies; walk into one to take it, for everyone.", { small = true, dim = true })
	labelled(pu, "Chance a kill (0-1)", d.powerups.chance, function(v) d.powerups.chance = v end, ctx)
	labelled(pu, "Most a round", d.powerups.perRound, function(v) d.powerups.perRound = v end, ctx)
	labelled(pu, "Lies there (s)", d.powerups.life, function(v) d.powerups.life = v end, ctx)
	labelled(pu, "Timed ones last (s)", d.powerups.duration, function(v) d.powerups.duration = v end, ctx)
	for _, p in ipairs(POWERUPS) do
		local on = d.powerups.enabled[p[1]] ~= false
		local row = UI.Row(pu)
		UI.Button(row, (on and "[x] " or "[  ] ") .. p[2], function()
			d.powerups.enabled[p[1]] = not on
			changed(ctx)
		end, { width = 130, left = true, active = on })
		UI.Label(row, p[3], { small = true, dim = true, width = UDim.new(1, -140) })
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

	-- ---- on the map ----
	local map = UI.Section(body, "On the map", true)
	local crates, ups = tagged("ZombieCrate"), tagged("ZombieUpgrader")
	UI.Label(map, ("%d Mystery Crate place%s, %d upgrader%s. A new one goes where the camera looks, into the selected folder or the map being edited."):format(
		#crates, #crates == 1 and "" or "s", #ups, #ups == 1 and "" or "s"), { small = true, dim = true })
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
end

return ZombiesTab
