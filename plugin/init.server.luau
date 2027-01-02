-- Plugin: Glacier Dev Tools
--
-- An assistant for making a Glacier game in Studio. Studio's own tools do
-- the building; this does the Glacier-specific parts that are easy to get
-- wrong by hand. Its tabs:
--
--   TAG     the selection's tags, from the engine's list and every pack's
--           (MapTags modules), grouped by who reads them, searchable. Each
--           tag on the selection shows its help and an editor for the
--           attributes it reads -- typed, with the allowed values as
--           buttons, defaults filled in when the tag goes on.
--   PACKS   make a pack, and items, weapons, systems and maps in it from
--           templates; give an item the selection as its world model; set
--           the part a held model is gripped by; export a pack to a file.
--           LOAD one from Roblox by asset id (or from PackList) to edit it
--           here; whether each installs when Play starts (Autoload).
--   MAPS    open a map -- the place's or a pack's -- to edit it and Play-test
--           it; close it back where it came from; export it.
--   REGIONS boxes of any size (two corners: clicked, or round the
--           selection) with their own name, lighting, atmosphere, sky and
--           ambience; the map's default region and the engine's.
--   NPCS    the dresser: every kind of NPC (from the code that defines it,
--           its settings, the spawners that name it), each dropped down to
--           change how it looks (clothes, face, hair, hats, skin, or a
--           user's avatar; Preview) and how it behaves (whom it fights,
--           health, speeds, accuracy, strength).
--   ANIMS   an R15 animation -- by id, or selected -- made into an R6 one, seen
--           on both bodies side by side, and published.
--   CHECK   what would go wrong: what the pack install would strip or skip,
--           maps nobody can spawn in, tagged things missing what their tag
--           needs. Click a finding to select what it is about.
--   CODE    help writing code for Glacier and packs: autocomplete and
--           warnings in the script editor (the engine's names, read from
--           its own source in the place), a check of every pack's and map's
--           scripts, snippets to insert, and a searchable reference.
--   HOOKS   what the packs here add to Dev Tools themselves: each pack's
--           DevTools module draws its own sections (the Zombies pack's:
--           its Mystery Crate, Upgrader, power-ups and how they look,
--           icons). See the Hooks module.
--
-- A thing tagged Destructible or Usable can carry its own code -- a
-- Behavior module the engine runs (OnUse, OnDamaged, OnBreak, ...); the
-- Tag tab adds one from a template.
--
-- Over the world while the panel is open: an arrow on every spawn showing
-- which way players will face and on every conveyor the way it runs, every region's box with its name, and (a
-- toggle on the Tag tab) a label on
-- everything carrying a tag the engine or a pack reads.
--
-- Build:  rojo build plugin.project.json --plugin GlacierDevTools.rbxm
--
-- Written in the Lua 5.1 subset of Luau (no +=, no if-expressions) so that
-- `luac -p` can syntax-check it; tools/check_place.py does.

local RunService = game:GetService("RunService")

-- Edit mode only. Studio runs a plugin in the play session's DataModels as
-- well, where editing would be editing a copy that is about to be thrown away.
if RunService:IsRunning() then return end

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Selection = game:GetService("Selection")

local UI = require(script.UI)
local Registry = require(script.Registry)
local Tags = require(script.Tags)
local Attributes = require(script.Attributes)
local Maps = require(script.Maps)
local Packs = require(script.Packs)
local Check = require(script.Check)
local Overlay = require(script.Overlay)
local SceneHud = require(script.SceneHud)
local Behaviors = require(script.Behaviors)
local Create = require(script.Create)
local Regions = require(script.Regions)
local NPCs = require(script.NPCs)
local History = require(script.History)
local Editor = require(script.Editor)
local CodeTab = require(script.CodeTab)
local WeaponsTab = require(script.WeaponsTab)
local ProjectileTab = require(script.ProjectileTab)
local PropPlacer = require(script.PropPlacer)
local Hooks = require(script.Hooks)
local GunsmithTab = require(script.GunsmithTab)
local ScenePreview = require(script.ScenePreview)
local RegionPreview = require(script.RegionPreview)
local AnimTab = require(script.AnimTab)

Maps.Init(plugin)
PropPlacer.Init(plugin)
Regions.Init(plugin)
RegionPreview.Init(plugin)
Behaviors.Init(plugin)
Packs.Init(plugin)
NPCs.Init(plugin)
Overlay.Init(plugin)
Editor.Init(plugin)
Hooks.Init(plugin)
AnimTab.Init(plugin)

-- Glacier's icon: the toolbar button, the debug shortcut. (The game shows the
-- same one on its load screen and scoreboard.)
local GLACIER_ICON = "rbxassetid://139773569388926"

local toolbar = plugin:CreateToolbar("Glacier")
local button = toolbar:CreateButton("GlacierDevTools",
	"Tags, packs, maps and checks for a Glacier game", GLACIER_ICON, "Dev Tools")
button.ClickableWhenViewportHidden = true

local widget = plugin:CreateDockWidgetPluginGui("GlacierDevTools",
	DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Right, false, false, 340, 640, 280, 340))
widget.Title = "Glacier Dev Tools"
widget.Name = "GlacierDevTools"
widget.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

--=====================================================================
-- STATE
--=====================================================================

local TABS = { "Tag", "Packs", "Maps", "Props", "Regions", "NPCs", "Weapons", "Items", "Bullets", "Gunsmith", "Anims", "Hooks", "Check", "Code" }
local tab = "Tag"
do
	local ok, saved = pcall(function() return plugin:GetSetting("GlacierDevTools_tab") end)
	-- The Zombies tab is the Zombies pack's part of Hooks now.
	if saved == "Zombies" then saved = "Hooks" end
	if ok and type(saved) == "string" then
		for _, name in ipairs(TABS) do
			if name == saved then tab = saved end
		end
	end
end

local root, body, tagList
local search = ""
local chosenPack = nil   -- a pack's name, on the Packs tab
local issues = nil       -- the last Check run
local chosenRegion = nil -- the region the Regions tab is editing
local regionHeight = 20  -- studs a two-click box rises above the clicks

local build   -- forward

-- What an action did pops up on the 3D view (SceneHud.Toast), not in the
-- panel. A hint -- help as you point at something -- is brief and dim.
local function setStatus(text, isError)
	SceneHud.Toast(text, isError)
end

local function setHint(text)
	SceneHud.Toast(text, false, true)
end

-- For the (ok, err) every action returns.
local function report(ok, err, success)
	if ok then
		setStatus(success or "")
	else
		setStatus(err or "that did not work", true)
	end
end

-- "2 selected: Sink, WaterCooler"
local function describeSelection(selected)
	local names = {}
	for i, inst in ipairs(selected) do
		if i > 3 then
			table.insert(names, "...")
			break
		end
		table.insert(names, ("%s (%s)"):format(inst.Name, inst.ClassName))
	end
	return ("%d selected: %s"):format(#selected, table.concat(names, ", "))
end

--=====================================================================
-- TAG
--=====================================================================

local renderTagList   -- forward

-- One attribute of one tag, for the things carrying it: a box to type in,
-- a true/false switch, or a button per allowed value.
local function attributeEditor(parent, attr, insts)
	local value, mixed, missing = Attributes.Read(insts, attr.name)
	local nameColor = "MainText"
	if attr.required and missing > 0 then nameColor = "ErrorText" end

	local row = UI.Row(parent)
	UI.Label(row, attr.name, { width = UDim.new(0, 104), color = nameColor })

	if attr.link then
		-- Names things tagged attr.link: a button per one in the map (a list
		-- toggles each in or out), and one to clear it (the nearest, when
		-- the tag uses that). The debug view's Links draw where it points.
		local have, chosen = {}, Attributes.LinkNames(attr, (not mixed) and value or nil)
		for _, name in ipairs(chosen) do have[name] = true end
		local shown = "(not set)"
		if mixed then
			shown = "mixed"
		elseif #chosen > 0 then
			shown = table.concat(chosen, ", ")
		elseif attr.nearest then
			shown = "(the nearest)"
		end
		UI.Label(row, shown, { width = UDim.new(1, -110), dim = true })
		local targets = Attributes.LinkTargets(attr)
		local names = {}
		for name in pairs(targets) do table.insert(names, name) end
		table.sort(names)
		local function setNames(list)
			local text = #list > 0 and table.concat(list, ",") or nil
			report(Attributes.Set(insts, attr.name, text), nil, ("%s = %s"):format(attr.name, text or (attr.nearest and "the nearest" or "nothing")))
			renderTagList()
		end
		local grid = UI.Grid(parent, 150, 22)
		UI.Button(grid, attr.nearest and "Nearest" or "None", function() setNames({}) end,
			{ active = (not mixed) and #chosen == 0 })
		for _, name in ipairs(names) do
			UI.Button(grid, name, function()
				local list = {}
				if attr.list then
					for _, n in ipairs(chosen) do
						if n ~= name then table.insert(list, n) end
					end
					if not have[name] then table.insert(list, name) end
				elseif not have[name] then
					list = { name }
				end
				setNames(list)
			end, { active = have[name] == true })
		end
		for _, name in ipairs(chosen) do
			if not targets[name] then
				UI.Label(parent, ("%q: nothing tagged %s is called that%s"):format(name, attr.link,
					attr.nearest and " -- the nearest is used" or ""), { color = "ErrorText", small = true })
			end
		end
		if #names == 0 then
			UI.Label(parent, ("Nothing in the map is tagged %s yet."):format(attr.link), { dim = true, small = true })
		end
	elseif attr.options then
		local shown = "(not set)"
		if mixed then shown = "mixed" elseif value ~= nil then shown = tostring(value) end
		UI.Label(row, shown, { width = UDim.new(1, -110), dim = true })
		local grid = UI.Grid(parent, 96, 22)
		for _, option in ipairs(attr.options) do
			UI.Button(grid, tostring(option), function()
				report(Attributes.Set(insts, attr.name, option), nil, ("%s = %s"):format(attr.name, tostring(option)))
				renderTagList()
			end, { active = (not mixed) and value == option })
		end
	elseif attr.type == "boolean" then
		local text = "false"
		if mixed then text = "mixed" elseif value == true then text = "true" end
		UI.Button(row, text, function()
			report(Attributes.Set(insts, attr.name, not (value == true)))
			renderTagList()
		end, { width = 80, active = value == true })
	else
		local placeholder = ""
		if mixed then placeholder = "mixed" elseif missing == #insts then placeholder = "(not set)" end
		local box = UI.TextBox(row, placeholder, UDim.new(1, -110))
		local initial = ""
		if (not mixed) and value ~= nil then initial = Attributes.Show(attr, value) end
		box.Text = initial
		box.FocusLost:Connect(function()
			if not box.Parent or box.Text == initial then return end
			local ok, parsed = Attributes.Parse(attr, box.Text)
			if not ok then
				report(false, parsed)
				box.Text = initial
				return
			end
			report(Attributes.Set(insts, attr.name, parsed), nil, ("%s = %s"):format(attr.name, Attributes.Show(attr, parsed)))
			initial = box.Text
		end)
	end
	if attr.help then UI.Label(parent, attr.help, { dim = true, small = true }) end
end

local function matches(row, text)
	if text == "" then return true end
	local lower = string.lower(text)
	local hay = string.lower(row.name .. " " .. row.label .. " " .. (row.def.help or "") .. " " .. row.def.group)
	return string.find(hay, lower, 1, true) ~= nil
end

local function tagRow(parent, row, selected)
	local state = "none"
	if #selected > 0 then state = Tags.State(row.name, selected) end
	local mark = "[  ]"
	if state == "all" then mark = "[x]" elseif state == "some" then mark = "[-]" end

	UI.Button(parent, ("%s  %s   %s"):format(mark, row.label, row.name), function()
		report(Tags.Toggle(row.name, Selection:Get()))
		renderTagList()
	end, { active = state == "all", left = true })

	if row.def.help and (state ~= "none" or search ~= "") then
		UI.Label(parent, row.def.help, { dim = true, small = true })
	end
	if state == "none" then return end

	local carriers = Tags.Carriers(row.name, selected)
	if row.def.classes then
		local misfits = 0
		for _, inst in ipairs(carriers) do
			if not Registry.Fits(row.def, inst) then misfits = misfits + 1 end
		end
		if misfits > 0 then
			UI.Label(parent, ("Works on %s -- %d of these is not one."):format(table.concat(row.def.classes, " or "), misfits),
				{ small = true, color = "WarningText" })
		end
	end
	for _, attr in ipairs(row.def.attributes) do attributeEditor(parent, attr, carriers) end

	-- ITS OWN CODE: the Behavior module the engine runs for this tag.
	if row.def.behavior then
		local have = 0
		for _, inst in ipairs(carriers) do
			if Behaviors.Of(inst) then have = have + 1 end
		end
		local label = "Add script (Behavior)"
		if have == #carriers then
			label = "Edit script (Behavior)"
		elseif have > 0 then
			label = ("Add script to the %d without one"):format(#carriers - have)
		end
		UI.Button(parent, label, function()
			local ok, err, did = Behaviors.AddOrOpen(Tags.Carriers(row.name, Selection:Get()))
			report(ok, err, did)
			renderTagList()
		end)
	end
end

renderTagList = function()
	if not tagList then return end
	UI.Clear(tagList)
	local selected = Selection:Get()
	if #selected == 0 then
		UI.Label(tagList, "Select something to tag it. These are the tags the engine and the packs read.",
			{ dim = true, small = true })
	else
		UI.Label(tagList, describeSelection(selected), { bold = true })
	end

	local known, groups, order = {}, {}, {}
	for _, row in ipairs(Registry.Rows()) do
		known[row.name] = true
		if matches(row, search) then
			local g = row.def.group
			if not groups[g] then
				groups[g] = {}
				table.insert(order, g)
			end
			table.insert(groups[g], row)
		end
	end
	-- Folded, but open while a search matches in it, or a tag in it is on
	-- the selection.
	for _, g in ipairs(order) do
		local onSelection = false
		for _, row in ipairs(groups[g]) do
			if #selected > 0 and Tags.State(row.name, selected) ~= "none" then onSelection = true end
		end
		local section = UI.Section(tagList, string.upper(g), nil, search ~= "" or onSelection)
		for _, row in ipairs(groups[g]) do tagRow(section, row, selected) end
	end
	if #order == 0 then
		UI.Label(tagList, ("No tag matches %q."):format(search), { dim = true, small = true })
	end

	local others = Tags.Others(selected, known)
	if #others > 0 then
		local section = UI.Section(tagList, "OTHER TAGS ON THE SELECTION", false)
		for _, name in ipairs(others) do
			local mark = "[-]"
			if Tags.State(name, selected) == "all" then mark = "[x]" end
			UI.Button(section, ("%s  %s"):format(mark, name), function()
				report(Tags.Toggle(name, Selection:Get()))
				renderTagList()
			end, { left = true })
		end
	end

	local row = UI.Row(tagList)
	local box = UI.TextBox(row, "another tag, e.g. spawn_CT", UDim.new(1, -66))
	UI.Button(row, "Add", function()
		report(Tags.Add(box.Text, Selection:Get()))
		renderTagList()
	end, { width = 60 })
	UI.Label(tagList, "A pack lists its own tags in a MapTags module (Packs tab: MapTags).", { dim = true, small = true })
end

local function renderTag()
	local head = UI.Row(body)
	local box = UI.TextBox(head, "search tags", UDim.new(1, -212))
	box.Text = search
	box:GetPropertyChangedSignal("Text"):Connect(function()
		if box.Text == search then return end
		search = box.Text
		renderTagList()
	end)
	local on = Overlay.LabelsOn()
	UI.Button(head, on and "Labels: on" or "Labels: off", function()
		Overlay.SetLabels(not Overlay.LabelsOn())
		SceneHud.Refresh()
		build()
	end, { width = 100, active = on })
	-- Everything the engine will do with the map, drawn over it (DebugView).
	local dbg = Overlay.DebugOn()
	UI.Button(head, dbg and "Debug: on" or "Debug: off", function()
		Overlay.SetDebug(not Overlay.DebugOn())
		SceneHud.Refresh()
		build()
	end, { width = 100, active = dbg })

	-- MAKERS: a trigger, and the selection made into a door or a lift.
	local create = UI.Section(body, "CREATE", true)
	UI.Label(create, "A trigger runs code while someone is in it (a hazard, a message). A death barrier kills "
		.. "whoever touches it (with parts selected, it is made of those). A jump pad throws "
		.. "whoever steps on it along an arc you shape. Walk on mesh makes the selected meshes solid to players by their own shape. "
		.. "Door and Lift make the selection a mover; a call button sends a selected mover.",
		{ dim = true, small = true })
	local grid = UI.Grid(create, 120, 24)
	UI.Button(grid, "New trigger", function()
		report(Create.Trigger())
		renderTagList()
	end)
	UI.Button(grid, "Death barrier", function()
		report(Create.DeathBarrier())
		renderTagList()
	end)
	UI.Button(grid, "New jump pad", function()
		report(Create.JumpPad())
		renderTagList()
	end)
	UI.Button(grid, "Conveyor", function()
		report(Create.Conveyor(false))
		renderTagList()
	end)
	UI.Button(grid, "Slide", function()
		report(Create.Conveyor(true))
		renderTagList()
	end)
	UI.Button(grid, "Walk on mesh", function()
		report(Create.WalkMesh())
		renderTagList()
	end)
	UI.Button(grid, "Make door", function()
		report(Create.Door())
		renderTagList()
	end)
	UI.Button(grid, "Make lift", function()
		report(Create.Lift())
		renderTagList()
	end)
	UI.Button(grid, "Add call button", function()
		report(Create.CallButton())
		renderTagList()
	end)
	UI.Button(grid, "Lock: unlock here", function()
		report(Create.LockFromCamera())
		renderTagList()
	end)

	tagList = UI.Block(body)
	renderTagList()
end

--=====================================================================
-- PACKS
--=====================================================================

local function currentPack(list)
	for _, pack in ipairs(list) do
		if pack.Name == chosenPack then return pack end
	end
	return list[1]
end

local function renderPacks()
	local list = Packs.List()
	local pack = currentPack(list)
	if pack then chosenPack = pack.Name end

	local section = UI.Section(body, "PACKS", false)
	if #list == 0 then
		UI.Label(section, "No packs yet. ServerStorage.Packs is where the engine installs packs from when Play starts -- make one below.",
			{ dim = true, small = true })
	else
		local grid = UI.Grid(section, 150, 22)
		for _, p in ipairs(list) do
			local outer, games = Packs.Within(p), #Packs.Games(p)
			local text = (outer and outer.Name .. " / " or "") .. p.Name
			if games > 0 then text = ("%s (%d game%s)"):format(text, games, games == 1 and "" or "s") end
			UI.Button(grid, text, function()
				chosenPack = p.Name
				build()
			end, { active = p == pack })
		end
	end

	if pack then
		local info = Packs.Info(pack)
		local games = Packs.Games(pack)
		local this = UI.Section(body, string.upper(pack.Name))
		local auto, why = Packs.AutoLoad(pack, info)
		local when = "installs when Play starts"
		if not auto then when = "off when Play starts: pack_load " .. info.name end
		if #games > 0 then when = "a pack of games" end
		local line = ("%s  v%s  by %s  --  %s"):format(info.name, tostring(info.version or "?"), tostring(info.author or "?"), when)
		if info.broken then line = "PackInfo does not load -- open it" end
		UI.Label(this, line, { small = true, color = info.broken and "ErrorText" or "MainText" })
		if info.short then UI.Label(this, "It will not be installed: " .. info.short, { small = true, color = "ErrorText" }) end
		local s = Packs.Summary(pack)
		UI.Label(this, ("%d weapons, %d items, %d maps, %d systems, %d vehicles, %d assets, %d NPC kinds, %d materials")
			:format(s.weapons, s.items, s.maps, s.systems, s.vehicles, s.assets, s.npcs, s.materials or 0), { dim = true, small = true })

		-- (One of them at a time in a pack of games: ticking one unticks the others.)
		local function autoload(which, label, width, on, reason)
			local autoRow = UI.Row(this)
			UI.Label(autoRow, label, { width = UDim.new(0, width) })
			UI.Button(autoRow, on and "On" or "Off", function()
				local ok, err = Packs.SetAutoLoad(which, not on)
				report(ok, err, (not on) and (which.Name .. " installs when Play starts") or (which.Name .. " stays off until pack_load"))
				build()
			end, { width = 60, active = on })
			UI.Label(autoRow, reason == "ticked" and "(ticked here)" or "(PackInfo's Enabled)", { width = UDim.new(1, -72 - width), dim = true })
		end
		for _, game_ in ipairs(games) do
			local on, reason = Packs.AutoLoad(game_)
			autoload(game_, game_.Name, 120, on, reason)
		end
		if #games > 0 then
			UI.Label(this, "Autoload starts one of them at Play. Each is a pack of its own to the engine: pick it above for its weapons, maps and tools. What is in this pack beside Games goes in with whichever is played.",
				{ dim = true, small = true })
		else
			autoload(pack, "Autoload", 70, auto, why)
		end
		local source = tonumber(pack:GetAttribute("SourceAssetId"))
		if source and #games > 0 then
			UI.Label(this, ("A copy of asset %d. It is used instead of that asset in PackList, so your edits are what plays."):format(source),
				{ dim = true, small = true })
		elseif source then
			UI.Label(this, ("A copy of asset %d. With Autoload on it installs INSTEAD of that asset in PackList, so your edits are what plays; off, the original loads as usual."):format(source),
				{ dim = true, small = true })
		end

		local actions = UI.Grid(this, 96, 22)
		UI.Button(actions, "Select", function() Selection:Set({ pack }) end)
		UI.Button(actions, "PackInfo", function() report(Packs.OpenModule(pack, "PackInfo")) end)
		UI.Button(actions, "MapTags", function() report(Packs.OpenModule(pack, "MapTags")) end)
		UI.Button(actions, "Mats to Studio", function()
			local ok, err, text = Packs.MaterialsToStudio(pack)
			report(ok, err, text)
		end)
		UI.Button(actions, "Save mats", function()
			local ok, err, text = Packs.SaveMaterials(pack, Selection:Get())
			report(ok, err, text)
			build()
		end)
		UI.Button(actions, "Export...", function()
			report(Packs.Export(pack), nil, "Exported " .. pack.Name .. ". To ship it from Roblox: right-click it, Save to Roblox, add the ID to PackList.")
		end)

		local new = UI.Section(body, "NEW IN " .. string.upper(pack.Name))
		local nameRow = UI.Row(new)
		local nameBox = UI.TextBox(nameRow, "name, e.g. Crowbar", UDim.new(1, 0))
		local kinds = UI.Grid(new, 74, 22)
		UI.Button(kinds, "Item", function()
			report(Packs.NewItem(pack, nameBox.Text, "Items"), nil, "Made item " .. nameBox.Text)
		end)
		UI.Button(kinds, "Weapon", function()
			report(Packs.NewItem(pack, nameBox.Text, "Weapons"), nil, "Made weapon " .. nameBox.Text)
		end)
		UI.Button(kinds, "System", function()
			report(Packs.NewSystem(pack, nameBox.Text), nil, "Made system " .. nameBox.Text)
		end)
		UI.Button(kinds, "Map", function()
			report(Packs.NewMap(pack, nameBox.Text), nil, "Made map " .. nameBox.Text .. " -- it is open; Play tests it")
		end)
		if #games > 0 or not (Packs.Within(pack) or pack:FindFirstChild("Gamemodes") or pack:FindFirstChild("Systems")) then
			UI.Button(kinds, "Game", function()
				local ok, err, made = Packs.CreateGame(pack, nameBox.Text)
				report(ok, err, made and ("Made the game " .. made.Name .. " in " .. pack.Name) or nil)
				if ok and made then
					chosenPack = made.Name
					build()
				end
			end)
		end
		UI.Label(new, "From a template, opened for editing. Items and weapons get a placeholder box for a world model; a map gets a floor and a spawn, and opens.",
			{ dim = true, small = true })

		local models = UI.Section(body, "WORLD MODELS")
		if #s.missing > 0 then
			UI.Label(models, "No world model yet -- invisible in hand and on the floor. Select a Model (or parts) and:",
				{ small = true })
			for _, m in ipairs(s.missing) do
				local row = UI.Row(models)
				UI.Label(row, m.module.Name, { width = UDim.new(1, -118) })
				UI.Button(row, "Use selection", function()
					report(Packs.ModelFromSelection(pack, m.module.Name), nil, "Gave " .. m.module.Name .. " the selection as its model")
				end, { width = 112 })
			end
		end
		local row = UI.Row(models)
		local classBox = UI.TextBox(row, "item or weapon name", UDim.new(1, -118))
		UI.Button(row, "Use selection", function()
			report(Packs.ModelFromSelection(pack, classBox.Text), nil, "Gave " .. classBox.Text .. " the selection as its model")
		end, { width = 112 })
		UI.Label(models, "A copy of the selected Model (or parts) goes beside the module, under its name, replacing the old one.",
			{ dim = true, small = true })
		UI.Button(models, "Grip it here: the selected part (or Attachment)", function()
			report(Packs.MakeGrip(Selection:Get()), nil, "Grip set -- move the GripAttachment to adjust")
		end)
		UI.Label(models, "A held model is gripped by its PrimaryPart, at a GripAttachment in it (or its centre).",
			{ dim = true, small = true })
	end

	local newPack = UI.Section(body, "NEW PACK")
	local row = UI.Row(newPack)
	local box = UI.TextBox(row, "pack name, e.g. MyGame", UDim.new(1, -66))
	UI.Button(row, "Create", function()
		local name = box.Text
		local ok, err = Packs.Create(name, nil)
		report(ok, err, "Made pack " .. name)
		if ok then
			chosenPack = string.match(name, "^%s*(.-)%s*$")
			build()
		end
	end, { width = 60 })
	UI.Label(newPack, "In ServerStorage.Packs with its folders, a PackInfo and an empty MapTags. Play installs it.",
		{ dim = true, small = true })

	-- THE PACK LOADER: a pack from Roblox, into the place to edit.
	local loader = UI.Section(body, "LOAD A PACK")
	local loadRow = UI.Row(loader)
	local idBox = UI.TextBox(loadRow, "asset id or link", UDim.new(1, -66))
	local function insert(text)
		setStatus("Loading the pack...")
		local ok, err, inserted = Packs.Insert(text)
		report(ok, err, inserted and ("Inserted " .. inserted.Name .. " -- it stays off when Play starts until you tick Autoload") or nil)
		if ok and inserted then
			chosenPack = inserted.Name
			NPCs.Invalidate()
		end
		build()
	end
	UI.Button(loadRow, "Insert", function() insert(idBox.Text) end, { width = 60 })
	local listed = Packs.PackList()
	if #listed > 0 then
		UI.Label(loader, "In PackList (what Play loads from Roblox):", { small = true })
		for _, entry in ipairs(listed) do
			local row = UI.Row(loader)
			UI.Label(row, ("%s  (%d)"):format(entry.label, entry.id), { width = UDim.new(1, -100) })
			local have = Packs.FromAsset(entry.id)
			if have then
				UI.Button(row, "Show", function()
					chosenPack = have.Name
					Selection:Set({ have })
					build()
				end, { width = 94 })
			else
				UI.Button(row, "Insert", function() insert(tostring(entry.id)) end, { width = 94 })
			end
		end
	end
	UI.Label(loader, "A copy goes in ServerStorage.Packs, to edit with these tabs: its maps on Maps, its NPCs on NPCs, its modules here. It does NOT install when Play starts until you tick Autoload; on, it installs instead of the same asset in PackList. A pack is code: insert only packs you trust.",
		{ dim = true, small = true })
end

--=====================================================================
-- MAPS
--=====================================================================

local function renderMaps()
	local open = UI.Section(body, "OPEN", false)
	local current = Maps.Current()
	if current then
		local row = UI.Row(open)
		UI.Label(row, ("%s  (%s)"):format(current.Name, Maps.Home(current)), { width = UDim.new(1, -138), bold = true })
		UI.Button(row, "Close", function()
			report(Maps.Close())
			build()
		end, { width = 60 })
		UI.Button(row, "Export", function()
			local name = current.Name
			report(Maps.Export(), nil, ("Exported %s. A repo map goes in src/ReplicatedStorage/Maps/ or a pack's Maps/."):format(name))
		end, { width = 66 })
		UI.Label(open, "Press Play to test it: an open map loads instead of mp_startmap. Close puts it back where it came from.",
			{ dim = true, small = true })
		do
			local pr = UI.Row(open)
			UI.Label(pr, "Region looks in the view", { width = UDim.new(1, -128) })
			for _, on in ipairs({ true, false }) do
				UI.Button(pr, on and "On" or "Off", function()
					RegionPreview.SetEnabled(on)
					build()
				end, { width = 60, active = RegionPreview.Enabled() == on })
			end
		end
		if current:IsA("Model") then
			local fr = UI.Row(open)
			UI.Label(fr, "It's a Model: clicking any part selects the whole map.", { width = UDim.new(1, -128) })
			UI.Button(fr, "Make it a folder", function()
				report(Maps.MakeFolder(), nil, current.Name .. " is a folder now (Ctrl+Z puts it back)")
				build()
			end, { width = 124, kind = "go" })
		end

		-- ITS TERRAIN: the Terrain down now is this map's own (sculpt it with
		-- Studio's Terrain Editor); Close and Export keep it in the map, and
		-- the game puts it down when the map loads.
		local cells = Maps.TerrainCells()
		local tr = UI.Row(open)
		UI.Label(tr, cells > 0 and ("Terrain: %d cells, its own"):format(cells) or "Terrain: none",
			{ width = UDim.new(1, -236) })
		if Maps.BaseTerrain() then
			UI.Button(tr, "Use the place's", function()
				report(Maps.UsePlaceTerrain(), nil, current.Name .. " has the place's terrain now -- Close or Export keeps it")
				build()
			end, { width = 120, kind = "plain" })
		end
		UI.Button(tr, "Clear terrain", function()
			report(Maps.ClearTerrain(), nil, current.Name .. "'s terrain is gone (Ctrl+Z brings it back)")
			build()
		end, { width = 104, kind = "danger" })
		UI.Label(open, "Every map has its own Roblox terrain: the place's own is set aside while a map is open, and comes back when you close it. In the game, loading a map puts its terrain down; one without puts the place's back.",
			{ dim = true, small = true })

		-- ITS PICTURE (MapImage): the loading screen's, and menus' (the
		-- Zombies lobby's map list). tools/art/map_image.py draws one from a
		-- repo map; upload it and paste the id here.
		local pic = UI.Row(open)
		UI.Label(pic, "Picture", { width = UDim.new(0, 60) })
		local idBox = UI.TextBox(pic, "image id", UDim.new(1, -70))
		local had = current:GetAttribute("MapImage")
		idBox.Text = had ~= nil and tostring(had) or ""
		local holder = UI.Row(open, 120)
		local frame = Instance.new("ImageLabel")
		frame.Size = UDim2.fromOffset(213, 120)
		frame.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
		frame.BorderSizePixel = 0
		frame.ScaleType = Enum.ScaleType.Crop
		local function idOf(text)
			text = string.match(tostring(text or ""), "%d+")
			return text
		end
		local function showPic()
			local id = idOf(current:GetAttribute("MapImage"))
			frame.Image = id and ("rbxassetid://" .. id) or ""
		end
		showPic()
		frame.Parent = holder
		UI.Label(holder, "The loading screen shows it full screen, with the map's name and a bar along the bottom.",
			{ dim = true, small = true, width = UDim.new(1, -220) })
		idBox.FocusLost:Connect(function()
			local id = idOf(idBox.Text)
			History.Record("Glacier: map picture", function()
				current:SetAttribute("MapImage", id)
			end)
			idBox.Text = id or ""
			showPic()
			setStatus(id and ("%s's picture is %s -- Export to keep it in the repo"):format(current.Name, id)
				or (current.Name .. " has no picture now"))
		end)
		-- And it from above (MapTopDown), if it has one drawn: the Zombies
		-- lobby's TOP-DOWN VIEW.
		local top = UI.Row(open)
		UI.Label(top, "Top-down", { width = UDim.new(0, 60) })
		local topBox = UI.TextBox(top, "image id, if it has one", UDim.new(1, -70))
		topBox.Text = tostring(current:GetAttribute("MapTopDown") or "")
		topBox.FocusLost:Connect(function()
			local id = idOf(topBox.Text)
			History.Record("Glacier: map from above", function()
				current:SetAttribute("MapTopDown", id)
			end)
			topBox.Text = id or ""
			setStatus(id and ("%s from above is %s -- Export to keep it in the repo"):format(current.Name, id)
				or (current.Name .. " has no top-down view now"))
		end)

		-- ITS WEATHER (Weather): one of GlacierModules.WeatherKinds, the
		-- whole of a Zombies game on it but for special rounds.
		local wr = UI.Row(open)
		UI.Label(wr, "Weather", { width = UDim.new(0, 60) })
		local kinds = { "clear" }
		do
			local gm = ReplicatedStorage:FindFirstChild("GlacierModules")
			local src = gm and gm:FindFirstChild("WeatherKinds")
			local okW, W = pcall(function() return require(src:Clone()) end)
			if okW and type(W) == "table" then
				for _, name in ipairs(W.Names()) do table.insert(kinds, name) end
			end
		end
		local weather = tostring(current:GetAttribute("Weather") or "clear")
		UI.Button(wr, weather, function()
			local nextKind = kinds[(table.find(kinds, weather) or 0) % #kinds + 1]
			History.Record("Glacier: map weather", function()
				current:SetAttribute("Weather", nextKind ~= "clear" and nextKind or nil)
			end)
			setStatus(("%s's weather is %s -- Export to keep it in the repo"):format(current.Name, nextKind))
			build()
		end, { width = 110 })
		UI.Label(wr, "Zombies plays the map in it; only a special round changes it.", { dim = true, small = true, width = UDim.new(1, -180) })
	else
		UI.Label(open, "No map open. Opening one moves it into Workspace to edit and Play-test.", { dim = true, small = true })
	end

	local all = UI.Section(body, "MAPS", false)
	local list = Maps.List()
	if #list == 0 then
		UI.Label(all, "None yet: ReplicatedStorage.Maps and every pack's Maps folder are empty.", { dim = true, small = true })
	end
	for _, entry in ipairs(list) do
		local row = UI.Row(all)
		UI.Label(row, ("%s  (%s)"):format(entry.map.Name, entry.where), { width = UDim.new(1, -66) })
		UI.Button(row, "Open", function()
			report(Maps.Open(entry.map), nil, "Opened " .. entry.map.Name)
			build()
		end, { width = 60 })
	end

	local new = UI.Section(body, "NEW MAP")
	local row = UI.Row(new)
	local box = UI.TextBox(row, "map name", UDim.new(1, -66))
	UI.Button(row, "New", function()
		local name = box.Text
		report(Maps.New(name), nil, "Made " .. name .. " -- it is open")
		build()
	end, { width = 60 })
	UI.Label(new, "In ReplicatedStorage.Maps. For a map that belongs to a pack, use the Packs tab.", { dim = true, small = true })
end

--=====================================================================
-- REGIONS
--=====================================================================

-- A text box that sets a region attribute when you leave it.
local function regionBox(parent, region, attr, kind, label, help)
	local row = UI.Row(parent)
	UI.Label(row, label, { width = UDim.new(0, 150) })
	local box = UI.TextBox(row, "(not set)", UDim.new(1, -156))
	local initial = Regions.Format(region:GetAttribute(attr))
	box.Text = initial
	box.FocusLost:Connect(function()
		if not box.Parent or box.Text == initial then return end
		local ok, value = Regions.Parse(kind, box.Text)
		if not ok then
			report(false, label .. ": " .. tostring(value))
			box.Text = initial
			return
		end
		report(Regions.Set(region, attr, value), nil, ("%s = %s"):format(label, value == nil and "(not set)" or Regions.Format(value)))
		initial = Regions.Format(value)
		box.Text = initial
	end)
	if help then UI.Label(parent, help, { dim = true, small = true }) end
	return box
end

-- not set -> true -> false -> not set
local function regionSwitch(parent, region, attr, label)
	local row = UI.Row(parent)
	UI.Label(row, label, { width = UDim.new(0, 150) })
	local value = region:GetAttribute(attr)
	local shown = "(not set)"
	if value == true then shown = "true" elseif value == false then shown = "false" end
	UI.Button(row, shown, function()
		local nextValue = true
		if value == true then nextValue = false elseif value == false then nextValue = nil end
		report(Regions.Set(region, attr, nextValue))
		build()
	end, { width = 90 })
end

local function shortName(attr, group)
	local prefix = group.name .. "_"
	if string.sub(attr, 1, #prefix) == prefix then return string.sub(attr, #prefix + 1) end
	return attr
end

local function regionEditor(region)
	local F = Regions.Fields()
	local engineDefault = region == Regions.EngineDefault()
	local isDefault = engineDefault or Regions.IsDefault(region)

	local head = UI.Section(body, "EDITING  " .. region.Name, false)
	if engineDefault then
		UI.Label(head, "The engine's default region (ReplicatedStorage.GlacierContent.DefaultRegion): under every map and every region. It lives in the repo -- Export it and save the file over src/ReplicatedStorage/GlacierContent/DefaultRegion, or a rebuild puts the empty one back.", { dim = true, small = true })
		UI.Button(head, "Export DefaultRegion...", function()
			report(Regions.ExportDefault(), nil, "Exported")
		end)
	elseif isDefault then
		UI.Label(head, "This map's default region: the whole map, under its other regions and over the engine's default.", { dim = true, small = true })
	end

	regionBox(head, region, "DisplayName", "string", "Display name",
		"What the place is called where it is shown -- \"The Office\". A pack decides whether it pops up (Entropy Station does).")
	if not engineDefault then
		local row = UI.Row(head)
		UI.Label(row, "Name", { width = UDim.new(0, 150) })
		local nameBox = UI.TextBox(row, "instance name", UDim.new(1, -156))
		nameBox.Text = region.Name
		nameBox.FocusLost:Connect(function()
			local text = nameBox.Text:match("^%s*(.-)%s*$")
			if text == "" or text == region.Name then return end
			report(History.Record("Rename region", function() region.Name = text end), nil, "Renamed")
			build()
		end)
	end
	if not isDefault then
		regionBox(head, region, "Priority", "number", "Priority", "Where regions overlap the higher wins; then the smaller.")
		regionBox(head, region, "Min", "Vector3", "Corner (min)")
		regionBox(head, region, "Max", "Vector3", "Corner (max)")
		local lo, hi = Regions.Bounds(region)
		if lo then
			local size = hi - lo
			UI.Label(head, ("%.0f x %.0f x %.0f studs"):format(size.X, size.Y, size.Z), { dim = true, small = true })
		end
		local tools = UI.Grid(head, 120, 24)
		UI.Button(tools, "Pick corners", function()
			setStatus("Click the first corner in the viewport...")
			Regions.StartPick(2, function(i)
				if i == 1 then setStatus("...and the opposite corner.") end
			end, function(points)
				local a, b = Regions.BoxFromCorners(points[1], points[2], regionHeight)
				report(Regions.SetBox(region, a, b), nil, "Corners set")
				build()
			end, function() setStatus("Picking cancelled") end)
		end)
		UI.Button(tools, "Fit to selection", function()
			local a, b = Regions.SelectionBox()
			if not a then report(false, "select the parts or models to fit it round") return end
			report(Regions.SetBox(region, a, b), nil, "Fitted")
			Selection:Set({ region })
			build()
		end)
		UI.Button(tools, "Show it", function()
			Selection:Set({ region })
			report(Regions.Focus(region))
		end)
		UI.Button(tools, "Make map default", function()
			report(Regions.MakeDefault(region, true), nil, "It is the map's default now")
			build()
		end)
	elseif not engineDefault then
		UI.Button(head, "Not the map default (give it a box)", function()
			report(Regions.MakeDefault(region, false))
			build()
		end)
	end
	if not engineDefault then
		UI.Button(head, "Delete region", function()
			report(Regions.Delete(region), nil, "Deleted")
			chosenRegion = nil
			build()
		end)
	end

	for _, group in ipairs(F.groups) do
		local section = UI.Section(body, string.upper(group.name))
		if group.help then UI.Label(section, group.help, { dim = true, small = true }) end
		local tools = UI.Grid(section, 120, 24)
		if group.target ~= "Ambience" and not group.world then
			UI.Button(tools, "Capture current", function()
				report(Regions.Capture(region, group), nil, "Captured " .. group.name .. " from the place as it looks now")
				build()
			end)
		end
		UI.Button(tools, "Clear all", function()
			report(Regions.ClearGroup(region, group), nil, "Cleared " .. group.name)
			build()
		end)
		for _, field in ipairs(group.fields) do
			local label = shortName(field.attr, group)
			if field.type == "boolean" then
				regionSwitch(section, region, field.attr, label)
			else
				local kind = field.type
				if kind == "content" then kind = "string" end
				regionBox(section, region, field.attr, kind, label, field.help)
			end
		end
	end
	UI.Label(body, "Empty is not set: the value comes from the region under it (the map's default, then the engine's), or the place's own. Colours: r, g, b (0-255) or #rrggbb.", { dim = true, small = true })
end

local function renderRegions()
	local F, live = Regions.Fields()
	if not live then
		UI.Label(body, "This place has no ReplicatedStorage.GlacierModules.RegionFields (an older engine): regions can be drawn but not given settings.", { small = true, color = "WarningText" })
	end
	local _, map = Regions.Container(false)
	do
		local pr = UI.Row(body)
		UI.Label(pr, "Region looks in the view", { width = UDim.new(1, -128) })
		for _, on in ipairs({ true, false }) do
			UI.Button(pr, on and "On" or "Off", function()
				RegionPreview.SetEnabled(on)
				build()
			end, { width = 60, active = RegionPreview.Enabled() == on })
		end
		UI.Label(body, "On: the lighting, atmosphere and sky of the regions where the camera is, as in play (the map's default under them); the place's own comes back when it's off or the map is closed. Turn it off to change the place's own Lighting.", { dim = true, small = true })
	end
	if map then
		UI.Label(body, "New regions go in the open map: " .. map.Name .. "." .. F.FOLDER .. " (saved and exported with it).", { dim = true, small = true })
	else
		UI.Label(body, "No map is open: new regions go in Workspace." .. F.FOLDER .. ". Open a map (Maps tab) to keep them with it.", { dim = true, small = true })
	end

	local new = UI.Section(body, "NEW REGION")
	local row = UI.Row(new)
	local nameBox = UI.TextBox(row, "name (TheOffice)", UDim.new(1, -96))
	local heightBox = UI.TextBox(row, "height", UDim.new(0, 90))
	heightBox.Text = tostring(regionHeight)
	heightBox.FocusLost:Connect(function()
		regionHeight = tonumber(heightBox.Text) or regionHeight
		heightBox.Text = tostring(regionHeight)
	end)
	local tools = UI.Grid(new, 120, 24)
	UI.Button(tools, "Pick 2 corners", function()
		local name = nameBox.Text
		setStatus("Click the first corner in the viewport...")
		Regions.StartPick(2, function(i)
			if i == 1 then setStatus("...and the opposite corner.") end
		end, function(points)
			local a, b = Regions.BoxFromCorners(points[1], points[2], regionHeight)
			local region, err = Regions.Create(name, a, b, false)
			if region then
				chosenRegion = region
				Selection:Set({ region })
				setStatus("Made " .. region.Name)
			else
				report(false, err)
			end
			build()
		end, function() setStatus("Picking cancelled") end)
	end)
	UI.Button(tools, "Round selection", function()
		local a, b = Regions.SelectionBox()
		if not a then report(false, "select the parts or models to put it round (two corner markers will do)") return end
		local region, err = Regions.Create(nameBox.Text, a, b, false)
		if region then
			chosenRegion = region
			Selection:Set({ region })
			setStatus("Made " .. region.Name)
		else
			report(false, err)
		end
		build()
	end)
	UI.Button(tools, "Map default", function()
		local region, err = Regions.Create(nameBox.Text, nil, nil, true)
		if region then
			Regions.MakeDefault(region, true)
			chosenRegion = region
			setStatus("Made the map's default region")
		else
			report(false, err)
		end
		build()
	end)
	UI.Label(new, "Two clicks at the same height make a box `height` studs tall above them. Regions can be any size: there is no part under them.", { dim = true, small = true })
	if Regions.Picking() then
		UI.Button(new, "Cancel picking", function()
			Regions.StopPick()
			build()
		end)
	end

	local list = UI.Section(body, "REGIONS", false)
	local engineDefault = Regions.EngineDefault()
	if engineDefault then
		UI.Item(list, "Engine default  (ReplicatedStorage." .. engineDefault.Name .. ")", { small = true, color = chosenRegion == engineDefault and "BrightText" or "MainText" }, function()
			chosenRegion = engineDefault
			build()
		end)
	end
	local regions = Regions.List()
	if #regions == 0 then
		UI.Label(list, "None in the world yet.", { dim = true, small = true })
	end
	for _, region in ipairs(regions) do
		local text = region.Name
		local shown = region:GetAttribute("DisplayName")
		if type(shown) == "string" and shown ~= "" then text = text .. '  "' .. shown .. '"' end
		if Regions.IsDefault(region) then
			text = text .. "  (map default)"
		else
			local lo, hi = Regions.Bounds(region)
			if lo then
				local size = hi - lo
				text = text .. ("  %.0f x %.0f x %.0f"):format(size.X, size.Y, size.Z)
			end
		end
		UI.Item(list, text, { small = true, color = chosenRegion == region and "BrightText" or "MainText" }, function()
			chosenRegion = region
			Selection:Set({ region })
			build()
		end)
	end

	if chosenRegion and not chosenRegion.Parent then chosenRegion = nil end
	if chosenRegion then regionEditor(chosenRegion) end
end

--=====================================================================
-- NPCS (the dresser)
--=====================================================================

-- What a faction hunts when its kind does not say (NPCServer's FACTION_HUNTS).
local FACTION_HUNTS = { human = "zombie", zombie = "human" }

local function npcTrim(text)
	return string.match(text or "", "^%s*(.-)%s*$")
end

-- (true, value) -- nil for an empty box, which gives the kind its own back --
-- or (false, why).
local function npcParse(kind, text)
	text = npcTrim(text)
	if text == "" then return true, nil end
	if kind == "number" then
		local n = tonumber(text)
		if not n then return false, "a number, please" end
		return true, n
	elseif kind == "ids" then
		if not string.find(text, "%d%d%d") then return false, "asset ids: the numbers (or links), commas between" end
	elseif kind == "colors" then
		for piece in string.gmatch(text, "[^;]+") do
			local item = npcTrim(piece)
			if not (string.match(item, "^#?%x%x%x%x%x%x$") or string.match(item, "^%d+%s*,%s*%d+%s*,%s*%d+$")) then
				return false, "colours: #rrggbb or r, g, b (0-255), with ; between"
			end
		end
	end
	return true, text
end

-- The kind's own value of a field, as its definition writes it, if it does.
local function npcOwn(k, f)
	if f.look then return k.defaults["look." .. f.look] end
	if not f.def then return nil end
	local own = k.defaults[f.def]
	if own == nil and f.def == "hunts" and k.defaults.faction then own = FACTION_HUNTS[k.defaults.faction] end
	return own
end

-- SKIN TONES to click, light to dark, then the classic yellow, greys and the
-- greens of the dead.
local SKIN_TONES = {
	"#ffdbac", "#f1c27d", "#eab892", "#e0ac69", "#cc8e69", "#c68642",
	"#a0663c", "#8d5524", "#7c5c46", "#694028", "#5c3a1e", "#3d2616",
	"#f5cd30", "#e6e6e6", "#a3a2a5", "#7f8c6e", "#6b8e4e", "#4f6b3a",
}
local colourPickers = {}   -- [kind:attr] = { open, color }: kept across rebuilds

-- The colours a field holds: { { hex, color } }, as written ("#hex; r, g, b").
local function npcColourList(text)
	local out = {}
	for piece in string.gmatch(text or "", "[^;]+") do
		local c = UI.FromHex(piece)
		if not c then
			local r, g, b = string.match(piece, "^%s*(%d+)%s*,%s*(%d+)%s*,%s*(%d+)%s*$")
			if r then c = Color3.fromRGB(math.min(tonumber(r), 255), math.min(tonumber(g), 255), math.min(tonumber(b), 255)) end
		end
		if c then table.insert(out, { hex = UI.Hex(c), color = c }) end
	end
	return out
end

-- A COLOURS FIELD (skin): the colours it has (click one to take it off), a
-- palette of skin tones (click to put on or take off), and a picker for any
-- other. Several: each NPC gets one at random.
local function npcColours(parent, k, cfg, f)
	local label = f.label or f.attr
	local value = nil
	if cfg then value = cfg:GetAttribute(f.attr) end
	local list = npcColourList(type(value) == "string" and value or "")
	local has = {}
	for _, entry in ipairs(list) do has[entry.hex] = true end

	local function save(newList)
		local hexes = {}
		for _, entry in ipairs(newList) do table.insert(hexes, entry.hex) end
		local text = nil
		if #hexes > 0 then text = table.concat(hexes, "; ") end
		local ok, err = NPCs.Set(k, f.attr, text)
		report(ok, err, ("%s: %s = %s"):format(k.name, label, text or "its own"))
		build()
	end
	local function without(hex)
		local out = {}
		for _, entry in ipairs(list) do
			if entry.hex ~= hex then table.insert(out, entry) end
		end
		return out
	end
	local function with(c)
		local out = without(UI.Hex(c))
		table.insert(out, { hex = UI.Hex(c), color = c })
		return out
	end

	local own = npcColourList(npcOwn(k, f) or "")
	local row = UI.Row(parent)
	UI.Label(row, label, { width = UDim.new(0, 130) })
	local summary = "its own"
	if #list == 0 and #own > 0 then summary = ("its own: %d colour%s"):format(#own, #own == 1 and "" or "s") end
	if #list == 1 then summary = list[1].hex elseif #list > 1 then summary = #list .. " colours: one each, at random" end
	UI.Label(row, summary, { width = UDim.new(1, -136), dim = #list == 0 })
	-- Not set: the kind's own, as its code gives them, to look at.
	if #list == 0 and #own > 0 then
		local theirs = UI.Grid(parent, 22, 22)
		for _, entry in ipairs(own) do
			local hex = entry.hex
			local chip = UI.Swatch(theirs, entry.color, function()
				setStatus(hex .. ": the kind's own. Pick colours below to use yours instead.")
			end, false)
			chip.BackgroundTransparency = 0.35
		end
	end
	if #list > 0 then
		local chosen = UI.Grid(parent, 22, 22)
		for _, entry in ipairs(list) do
			local hex = entry.hex
			local chip = UI.Swatch(chosen, entry.color, function() save(without(hex)) end, true)
			chip.MouseEnter:Connect(function() setHint(hex .. ": click to take it off") end)
		end
	end
	local palette = UI.Grid(parent, 22, 22)
	for _, hex in ipairs(f.swatches or SKIN_TONES) do
		local c = UI.FromHex(hex)
		local chip = UI.Swatch(palette, c, function()
			if has[UI.Hex(c)] then save(without(UI.Hex(c))) else save(with(c)) end
		end, has[UI.Hex(c)])
		chip.MouseEnter:Connect(function()
			setStatus(hex .. (has[UI.Hex(c)] and ": click to take it off" or ": click to add it"))
		end)
	end

	local key = k.key .. ":" .. f.attr
	local state = colourPickers[key]
	local tools = UI.Row(parent)
	UI.Button(tools, (state and state.open) and "Hide picker" or "Pick a colour...", function()
		if not colourPickers[key] then
			local start = f.start and UI.FromHex(f.start) or Color3.fromRGB(224, 172, 105)
			if list[1] then start = list[1].color end
			colourPickers[key] = { open = false, color = start }
		end
		colourPickers[key].open = not colourPickers[key].open
		build()
	end, { width = 130 })
	if #list > 0 then
		UI.Button(tools, "Clear", function() save({}) end, { width = 60 })
	end
	if state and state.open then
		UI.ColorPicker(parent, state.color, function(c) state.color = c end, function(c)
			save(with(c))
		end, "Add")
	end
	if f.help then UI.Label(parent, f.help, { dim = true, small = true }) end
end

-- One field: a box (empty: the kind's own, shown greyed), or for a switch,
-- its own -> true -> false. Its help pops up on the 3D view as you use it.
local function npcField(parent, k, cfg, f)
	if f.type == "colors" then
		npcColours(parent, k, cfg, f)
		return
	end
	local value = nil
	if cfg then value = cfg:GetAttribute(f.attr) end
	local own = npcOwn(k, f)
	local label = f.label or f.attr
	local row = UI.Row(parent)
	UI.Label(row, label, { width = UDim.new(0, 130) })
	if f.type == "boolean" then
		local shown = "its own"
		if own then shown = "its own: " .. own end
		if value == true then shown = "true" elseif value == false then shown = "false" end
		local b = UI.Button(row, shown, function()
			local nextValue = true
			if value == true then nextValue = false elseif value == false then nextValue = nil end
			local ok, err = NPCs.Set(k, f.attr, nextValue)
			report(ok, err)
			build()
		end, { width = 150, active = value ~= nil })
		b.MouseEnter:Connect(function() setHint(label .. ": " .. tostring(f.help or "")) end)
		return
	end
	local placeholder = "its own"
	if own then placeholder = own .. "   (its own)" end
	local box = UI.TextBox(row, placeholder, UDim.new(1, -136))
	local initial = ""
	if value ~= nil then initial = Regions.Format(value) end
	box.Text = initial
	box.Focused:Connect(function() setHint(label .. ": " .. tostring(f.help or "")) end)
	box.FocusLost:Connect(function()
		if not box.Parent or box.Text == initial then return end
		local ok, parsed = npcParse(f.type, box.Text)
		if not ok then
			report(false, label .. ": " .. tostring(parsed))
			box.Text = initial
			return
		end
		local done, err = NPCs.Set(k, f.attr, parsed)
		local shownValue = "its own"
		if parsed ~= nil then shownValue = Regions.Format(parsed) end
		report(done, err, ("%s: %s = %s"):format(k.name, label, shownValue))
		if done then
			initial = ""
			if parsed ~= nil then initial = Regions.Format(parsed) end
		end
		box.Text = initial
	end)
end

-- WHOM IT FIGHTS, as switches: players, and each faction there is.
local function npcTargets(parent, k, cfg, factions)
	local hunts = {}
	local set = nil
	if cfg then set = cfg:GetAttribute("TargetFactions") end
	local text = npcOwn(k, { def = "hunts" }) or ""
	if type(set) == "string" and npcTrim(set) ~= "" then text = set end
	for item in string.gmatch(text, "[^,;]+") do
		local name = string.lower(npcTrim(item))
		if name ~= "" and name ~= "none" then hunts[name] = true end
	end
	local players = nil
	if cfg then players = cfg:GetAttribute("TargetPlayers") end
	if type(players) ~= "boolean" then players = k.defaults.hostile ~= "false" end

	local grid = UI.Grid(parent, 76, 22)
	UI.Button(grid, "players", function()
		local ok, err = NPCs.Set(k, "TargetPlayers", not players)
		report(ok, err, k.name .. (players and " leaves players be (unless hurt)" or " fights players"))
		build()
	end, { active = players })
	for _, faction in ipairs(factions) do
		UI.Button(grid, faction, function()
			if hunts[faction] then hunts[faction] = nil else hunts[faction] = true end
			local list = {}
			for name in pairs(hunts) do table.insert(list, name) end
			table.sort(list)
			local value = "none"
			if #list > 0 then value = table.concat(list, ", ") end
			local ok, err = NPCs.Set(k, "TargetFactions", value)
			report(ok, err, k.name .. " hunts: " .. value)
			build()
		end, { active = hunts[faction] == true })
	end
	UI.Label(parent, "Lit: what it fights. \"all\" is every NPC not of its own faction.", { dim = true, small = true })
end

-- MAKE A KIND FROM A MODEL: a character model of your own rigged as a
-- kind's body (GlacierModules.NPCRig), with its settings and a sample
-- behaviour (docs/NPC.md, A body of its own).
local npcMake = { model = nil, name = "", base = nil, pack = nil, hangFrom = nil }

-- One of an any-shape body's animations: what it has, and a box for a
-- published id.
local function npcAnimRow(parent, model, name, help)
	local row = UI.Row(parent)
	local has = NPCs.AnimationState(model, name)
	UI.Label(row, name, { width = UDim.new(0, 72) })
	UI.Label(row, has or "none", { width = UDim.new(0, 180), small = true, color = has and "MainText" or "DimmedText" })
	local box = UI.TextBox(row, "published id (none: take out)", UDim.new(1, -258))
	box.FocusLost:Connect(function()
		if not box.Parent or box.Text == "" then return end
		local ok, e = NPCs.SetAnimation(model, name, box.Text)
		report(ok, e, name .. ": " .. box.Text)
		build()
	end)
	if help then UI.Label(parent, help, { dim = true, small = true }) end
end

-- The any-shape tools: its front, its joints, where it is hit, its animations.
local function npcFreeTools(section, model)
	NPCs.ShowFront(model)
	UI.Label(section, "FRONT", { bold = true })
	local fRow = UI.Row(section)
	UI.Button(fRow, "Turn it", function()
		local ok, e = NPCs.Turn(model)
		report(ok, e, "Turned a quarter: the blue arrow is its front")
		build()
	end, { width = 80 })
	UI.Label(fRow, "The blue arrow on the 3D view is the way it faces and walks.",
		{ dim = true, small = true, width = UDim.new(1, -86) })

	UI.Label(section, "JOINTS", { bold = true })
	UI.Label(section, "The parts that move turn on joints. Select the part they hang from (its body, a hip) and press Hang from it; then select the parts that move from it (legs, a tail, its head) and press Join. Each turns at its face nearest that part. Anything not joined is welded on.",
		{ dim = true, small = true })
	local hf = npcMake.hangFrom
	if hf and not (hf.Parent and hf:IsDescendantOf(model)) then
		npcMake.hangFrom = nil
		hf = nil
	end
	local jRow = UI.Row(section)
	UI.Button(jRow, "Hang from it", function()
		local picked = Selection:Get()[1]
		if not (picked and picked:IsA("BasePart") and picked:IsDescendantOf(model)) then
			report(false, "select one part of " .. model.Name)
			return
		end
		npcMake.hangFrom = picked
		build()
	end, { width = 110 })
	UI.Button(jRow, "Join", function()
		local ok, e, n = NPCs.Join(model, Selection:Get(), npcMake.hangFrom)
		report(ok, e, n and ("Joined %d part%s to %s"):format(n, n == 1 and "" or "s", npcMake.hangFrom.Name) or nil)
		build()
	end, { width = 70 })
	local motors = 0
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Motor6D") then motors = motors + 1 end
	end
	UI.Label(jRow, ("from: %s  --  %d joint%s"):format(hf and hf.Name or "(none yet)", motors, motors == 1 and "" or "s"),
		{ dim = true, small = true, width = UDim.new(1, -186) })

	UI.Label(section, "WHERE IT IS HIT", { bold = true })
	local c = NPCs.HitCounts(model)
	UI.Label(section, ("Select parts, then press what they are. Now: %d head, %d body, %d limb, %d not hit. A part left alone is body; a head hit counts four times, a limb three quarters; not hit lets shots through (hair, a cape).")
		:format(c.head, c.chest, c.leg, c.none), { dim = true, small = true })
	local hGrid = UI.Grid(section, 96, 22)
	for _, g in ipairs({ { "head", "Head" }, { "chest", "Body" }, { "leg", "Limb" }, { "none", "Not hit" } }) do
		UI.Button(hGrid, g[2], function()
			local ok, e, n = NPCs.SetHit(model, Selection:Get(), g[1])
			report(ok, e, n and ("%d part%s: %s"):format(n, n == 1 and "" or "s", g[2]) or nil)
			build()
		end)
	end

	UI.Label(section, "ANIMATIONS", { bold = true })
	UI.Label(section, "Make them in the Animation Editor on this model, named for what they are (Idle, Walk, Run, Attack, Death...), then Take the editor's saves: they play in a test straight away. For the live game, publish each from the editor and paste its id here. Any other name is one of its own, for a behaviour to play (ai:Play).",
		{ dim = true, small = true })
	local saves = NPCs.EditorSaves(model)
	local aRow = UI.Row(section)
	UI.Button(aRow, "Take the editor's saves", function()
		local ok, e, n = NPCs.TakeSaves(model)
		report(ok, e, n and ("Took %d animation%s into %s.Animations"):format(n, n == 1 and "" or "s", model.Name) or nil)
		build()
	end, { width = 170 })
	UI.Label(aRow, ("%d saved for %s"):format(#saves, model.Name), { dim = true, small = true, width = UDim.new(1, -176) })
	local Rig = NPCs.RigRules()
	local listed = {}
	for _, st in ipairs(type(Rig) == "table" and Rig.STATES or {}) do
		listed[st.name] = true
		npcAnimRow(section, model, st.name, st.help)
	end
	local folder = model:FindFirstChild("Animations")
	for _, a in ipairs(folder and folder:GetChildren() or {}) do
		if not listed[a.Name] and (a:IsA("Animation") or a:IsA("KeyframeSequence")) then
			listed[a.Name] = true
			npcAnimRow(section, model, a.Name, ("its own: a behaviour plays it with ai:Play(\"%s\")"):format(a.Name))
		end
	end
end

local function npcMakeSection(kinds)
	local section = UI.Section(body, "MAKE A KIND FROM A MODEL", true)
	UI.Label(section, "Your own character as a kind of NPC. It must be R6-shaped: a Head, a Torso, a Left Arm, a Right Arm, a Left Leg and a Right Leg -- any size, any mesh. Those are the parts that move; anything else on it is welded to the nearest of them. Select it in the Explorer, then Check selected.",
		{ dim = true, small = true })
	local row = UI.Row(section)
	UI.Button(row, "Check selected", function()
		local picked = NPCs.ModelOf(Selection:Get())
		if not picked then
			report(false, "select the character model first")
			return
		end
		if picked ~= npcMake.model then npcMake.name = NPCs.CleanName(picked.Name) end
		npcMake.model = picked
		build()
	end, { width = 120 })
	local model = npcMake.model
	if model and not model.Parent then
		npcMake.model = nil
		model = nil
	end
	if not model then
		NPCs.HideFront()
		UI.Label(row, "Nothing checked yet.", { dim = true, small = true, width = UDim.new(1, -126) })
		return
	end
	UI.Button(row, "Select it", function() Selection:Set({ model }) end, { width = 80 })

	-- ITS SHAPE: a person (R6), or anything at all.
	local free = NPCs.IsFree(model)
	local shapeRow = UI.Row(section)
	UI.Label(shapeRow, "Shape", { width = UDim.new(0, 60) })
	UI.Button(shapeRow, "Person (R6)", function()
		report(NPCs.SetShape(model, false))
		build()
	end, { width = 110, active = not free })
	UI.Button(shapeRow, "Any shape", function()
		report(NPCs.SetShape(model, true))
		build()
	end, { width = 100, active = free })
	UI.Label(section, free
		and "Any shape: a dog, a spider, a monster. It moves only by its own animations, fights with its blows (no gun), is hit where you say, and plays its Death animation when it dies (none: it tips over)."
		or "Person-shaped: a torso, a head, two arms, two legs. It plays the players' animations (or its kind's), can hold a gun, ragdolls and loses limbs.",
		{ dim = true, small = true })
	if not free then NPCs.HideFront() end

	local problems, err = NPCs.CheckRig(model)
	if not problems then
		UI.Label(section, err, { small = true, color = "ErrorText" })
		return
	end
	UI.Label(section, model:GetFullName(), { bold = true })
	local blocking, fixable = 0, 0
	for _, p in ipairs(problems) do
		if p.fixable then fixable = fixable + 1 elseif not p.note then blocking = blocking + 1 end
		if p.note then
			UI.Label(section, "note:  " .. p.text, { small = true, dim = true })
		else
			UI.Label(section, (p.fixable and "to fix:  " or "needs:  ") .. p.text,
				{ small = true, color = p.fixable and "WarningText" or "ErrorText" })
		end
	end
	if #problems == 0 then
		UI.Label(section, "Ready: every part, joint and weld is in place.", { small = true })
	end

	if free then
		if fixable > 0 then
			local fixRow = UI.Row(section)
			UI.Button(fixRow, "Put it right", function()
				local ok, e, did = NPCs.FixRig(model)
				local said = "Nothing to put right"
				if did and #did > 0 then said = "Done: " .. table.concat(did, "; ") end
				report(ok, e, said)
				build()
			end, { width = 110 })
			UI.Label(fixRow, "Makes its root and Humanoid and welds loose parts on. Every part stays where it is.",
				{ dim = true, small = true, width = UDim.new(1, -116) })
		end
		npcFreeTools(section, model)
	end
	if free and blocking > 0 then return end

	-- NAME A PART: pick one of its parts, press what it is.
	if not free then
		UI.Label(section, "NAME A PART", { bold = true })
		UI.Label(section, "Select one part of it, then press what that part is. It is renamed to that (and moved to the top of the model). Lit: it has one.",
			{ dim = true, small = true })
		local grid = UI.Grid(section, 96, 22)
		for _, slot in ipairs({ "Head", "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg", "HumanoidRootPart" }) do
			local has = model:FindFirstChild(slot) ~= nil
			UI.Button(grid, slot == "HumanoidRootPart" and "Root" or slot, function()
				local picked = Selection:Get()[1]
				local ok, e = NPCs.NamePart(model, picked, slot)
				report(ok, e, (picked and picked.Name or "?") .. " is now its " .. slot)
				build()
			end, { active = has })
		end
		if fixable > 0 then
			local fixRow = UI.Row(section)
			UI.Button(fixRow, "Put it right", function()
				local ok, e, did = NPCs.FixRig(model)
				local said = "Nothing to put right"
				if did and #did > 0 then said = "Done: " .. table.concat(did, "; ") end
				report(ok, e, said)
				build()
			end, { width = 110 })
			UI.Label(fixRow, "Makes what is missing (Make the kind does too). Every part stays where it is.",
				{ dim = true, small = true, width = UDim.new(1, -116) })
		end
		if blocking > 0 then return end
	end

	-- THE KIND: a name, what it starts as, where it goes.
	UI.Label(section, "THE KIND", { bold = true })
	local nameRow = UI.Row(section)
	UI.Label(nameRow, "Name", { width = UDim.new(0, 60) })
	local box = UI.TextBox(nameRow, "e.g. brute", UDim.new(1, -66))
	box.Text = npcMake.name
	box.FocusLost:Connect(function()
		if not box.Parent then return end
		npcMake.name = NPCs.CleanName(box.Text)
		box.Text = npcMake.name
	end)

	UI.Label(section, "Starts as: how it fights and moves until you change it (its settings below, once made).",
		{ dim = true, small = true })
	local bases = UI.Grid(section, 96, 22)
	local any = false
	for _, k in ipairs(kinds) do
		if k.script then
			any = true
			if not npcMake.base then npcMake.base = k.name end
			UI.Button(bases, k.name, function()
				npcMake.base = k.name
				build()
			end, { active = npcMake.base == k.name })
		end
	end
	if not any then
		UI.Label(section, "No kind is defined in a script here to start from. Load a pack that defines one (Packs tab): Entropy Station's zed or soldier, the Zombies pack's zombie.",
			{ small = true, color = "WarningText" })
		return
	end

	UI.Label(section, "Goes in: a pack (it travels with it) or this place.", { dim = true, small = true })
	local where = UI.Grid(section, 96, 22)
	UI.Button(where, "This place", function()
		npcMake.pack = nil
		build()
	end, { active = npcMake.pack == nil })
	for _, pack in ipairs(Packs.List()) do
		UI.Button(where, pack.Name, function()
			npcMake.pack = pack
			build()
		end, { active = npcMake.pack == pack })
	end

	local go = UI.Row(section)
	UI.Button(go, "Make the kind", function()
		local name = NPCs.CleanName(box.Text ~= "" and box.Text or npcMake.name)
		local module, e = NPCs.MakeKind(model, name, npcMake.base, npcMake.pack)
		if module then
			pcall(function() plugin:OpenScript(module) end)
			report(true, nil, ("Made %s: its body, its settings and a sample behaviour (opened). In a test: npc_create %s"):format(name, name))
			npcMake.model = nil
			npcMake.name = ""
		else
			report(false, e)
		end
		build()
	end, { width = 120 })
	UI.Label(go, "Copies the model as its body (NPCs.Rigs), makes its settings (NPCs) and a sample behaviour (Behaviors) to change.",
		{ dim = true, small = true, width = UDim.new(1, -126) })
end

local function renderNPCs()
	local F, live = NPCs.Fields()
	if not live then
		UI.Label(body, "ReplicatedStorage.GlacierModules.NPCKindFields is missing -- the engine's list of what can be set. Sync or rebuild the place, then come back.",
			{ small = true, color = "ErrorText" })
		return
	end
	local kinds = NPCs.Kinds()

	local head = UI.Row(body)
	UI.Button(head, "Refresh", function()
		NPCs.Invalidate()
		build()
	end, { width = 80 })
	if NPCs.HasPreviews() then
		UI.Button(head, "Clear previews", function()
			NPCs.ClearPreviews()
			build()
		end, { width = 120 })
	end

	npcMakeSection(kinds)

	if #kinds == 0 then
		UI.Label(body, "No kinds of NPC found: none defined (DefineNPC) in any script here, no settings made, no NPCSpawner. A pack from Roblox defines its own -- insert it with the Packs tab's pack loader to dress them.",
			{ dim = true, small = true })
		return
	end
	UI.Label(body, "Click a kind to drop it down. An empty box is the kind's own (shown greyed, where its code says). Changes apply to every one that spawns after.",
		{ dim = true, small = true })

	-- Every faction there is, for the target switches; "all" last.
	local factions, seen = {}, {}
	local function addFaction(name)
		name = string.lower(npcTrim(name or ""))
		if name ~= "" and name ~= "all" and name ~= "none" and not seen[name] then
			seen[name] = true
			table.insert(factions, name)
		end
	end
	addFaction("human")
	addFaction("zombie")
	for _, k in ipairs(kinds) do
		addFaction(k.defaults.faction)
		local cfg = NPCs.Settings(k)
		if cfg then addFaction(cfg:GetAttribute("Faction")) end
	end
	table.insert(factions, "all")

	for _, k in ipairs(kinds) do
		local section = UI.Section(body, string.upper(k.name), true)
		local cfg, where, shadowed = NPCs.Settings(k)

		local whence = "Not defined in any script here (a pack from Roblox, or a spawner's typo)"
		if k.script then
			whence = "Defined in " .. (k.pack and k.pack.Name or k.script:GetFullName())
		elseif k.madeFrom then
			whence = ("Made from %s, no code (%s)"):format(k.madeFrom, k.pack and k.pack.Name or "this place")
		end
		local spawners = #k.spawners
		UI.Label(section, ("%s  --  %d spawner%s"):format(whence, spawners, spawners == 1 and "" or "s"),
			{ small = true, color = (k.script or k.madeFrom) and "MainText" or "WarningText" })
		local setCount = 0
		if cfg then
			for _ in pairs(cfg:GetAttributes()) do setCount = setCount + 1 end
		end
		if cfg and setCount > 0 then
			UI.Label(section, ("%d set, in %s"):format(setCount, where), { small = true, dim = true })
		else
			UI.Label(section, ("Nothing set: it is as its code made it. Changes go in %s.")
				:format(k.pack and (k.pack.Name .. "." .. F.PACK_FOLDER) or ("ServerStorage." .. F.FOLDER)), { small = true, dim = true })
		end
		if shadowed then
			UI.Label(section, ("%s.%s has settings for it too: this place's win."):format(k.pack.Name, F.PACK_FOLDER),
				{ small = true, color = "WarningText" })
		end

		local actions = UI.Grid(section, 96, 22)
		UI.Button(actions, "Preview", function()
			setStatus("Building a preview...")
			local ok, err = NPCs.Preview(k)
			report(ok, err, "Previewing " .. k.name .. " in front of the camera -- Preview again for another pick")
			build()
		end)
		UI.Button(actions, "Take look", function()
			local ok, err, said = NPCs.TakeLook(k, Selection:Get())
			report(ok, err, said)
			build()
		end)
		UI.Button(actions, "Export...", function()
			local ok, err = NPCs.Export(k)
			report(ok, err, "Exported " .. k.name .. "'s settings -- for a repo pack, into its NPCs folder")
		end)
		UI.Button(actions, "Reset", function()
			local ok, err = NPCs.Reset(k)
			report(ok, err, k.name .. " is as its code made it")
			build()
		end)
		if spawners > 0 then
			UI.Button(actions, "Spawners", function() Selection:Set(k.spawners) end)
		end
		local ownBody = NPCs.RigFor(k)
		if ownBody then
			UI.Button(actions, "Its body", function() Selection:Set({ ownBody }) end)
		end
		if k.script then
			UI.Button(actions, "Its code", function()
				pcall(function() plugin:OpenScript(k.script) end)
			end)
		end
		-- ITS OWN MIND: open the behaviour it runs, or start one.
		local mind, mindName = NPCs.BehaviorOf(k)
		UI.Button(actions, mind and "Behaviour" or "Add behaviour", function()
			local module, err = mind, nil
			if not module then module, err = NPCs.AddBehavior(k) end
			if module then
				pcall(function() plugin:OpenScript(module) end)
				report(true, nil, mind and ("Opened " .. module:GetFullName())
					or ("Made " .. module:GetFullName() .. " -- " .. k.name .. " runs it from its next spawn"))
			else
				report(false, err)
			end
			build()
		end)
		UI.Label(section, "Take look: select a character dressed from the catalog and its clothes, hair, hats and skin come over.",
			{ dim = true, small = true })
		UI.Label(section, mind and ("Its mind: " .. mind:GetFullName() .. " (Behaviour opens it).")
			or ("Its mind: the engine's own. Add behaviour makes " .. tostring(mindName) .. " to write its own choices in."),
			{ dim = true, small = true })

		for _, group in ipairs(F.groups) do
			UI.Label(section, string.upper(group.name), { bold = true })
			if group.help then UI.Label(section, group.help, { dim = true, small = true }) end
			if group.name == "Targets" then npcTargets(section, k, cfg, factions) end
			for _, f in ipairs(F.fields) do
				if f.group == group.name then npcField(section, k, cfg, f) end
			end
		end
	end
end

--=====================================================================
-- CHECK
--=====================================================================

local LEVEL_COLOR = { error = "ErrorText", warn = "WarningText", info = "DimmedText" }
local LEVEL_MARK = { error = "ERROR  ", warn = "warn  ", info = "note  " }

local function renderCheck()
	local row = UI.Row(body)
	UI.Button(row, "Run checks", function()
		issues = Check.Run()
		build()
	end, { width = 110 })
	local summary = "Not run yet."
	if issues then
		local c = Check.Count(issues)
		summary = ("%d errors, %d warnings, %d notes"):format(c.error, c.warn, c.info)
	end
	UI.Label(row, summary, { width = UDim.new(1, -116) })

	if not issues then
		UI.Label(body, "Checks every pack in ServerStorage.Packs the way the install will, every map (the place's, the packs', the open one), and everything in the place carrying a tag the engine or a pack reads.",
			{ dim = true, small = true })
		return
	end
	if #issues == 0 then
		UI.Label(body, "Nothing found.", { small = true })
		return
	end
	UI.Label(body, "Click one to select what it is about.", { dim = true, small = true })
	for _, issue in ipairs(issues) do
		local onClick = nil
		if issue.insts and #issue.insts > 0 then
			onClick = function()
				local live = {}
				for _, inst in ipairs(issue.insts) do
					if inst.Parent then table.insert(live, inst) end
				end
				Selection:Set(live)
			end
		end
		UI.Item(body, LEVEL_MARK[issue.level] .. issue.text, { color = LEVEL_COLOR[issue.level], small = true }, onClick)
	end
end

--=====================================================================
-- THE PANEL
--=====================================================================

local function renderCode()
	CodeTab.Render(body, { setStatus = setStatus, rebuild = function() build() end })
end

local function renderWeapons()
	WeaponsTab.Render(body, { setStatus = setStatus, rebuild = function() build() end }, "weapons")
end

-- Items: the Weapons tab's sections for a pack's Items (and New item).
local function renderItems()
	WeaponsTab.Render(body, { setStatus = setStatus, rebuild = function() build() end }, "items")
end

-- Bullets: the models that fly and are thrown out of guns, turned the
-- right way round (ProjectileTab).
local function renderBullets()
	ProjectileTab.Render(body, { setStatus = setStatus, rebuild = function() build() end })
end

-- Gunsmith: attachments and camos, made, changed and seen on a gun
-- (GunsmithTab; docs/ATTACHMENTS.md).
local function renderGunsmith()
	GunsmithTab.Render(body, { setStatus = setStatus, rebuild = function() build() end })
end

-- Anims: R15 animations made into R6 ones (AnimTab, R15ToR6).
local function renderAnims()
	AnimTab.Render(body, { setStatus = setStatus, rebuild = function() build() end })
end

local function renderProps()
	PropPlacer.Render(body, { setStatus = setStatus, rebuild = function() build() end })
end

-- Hooks: what the packs here add to Dev Tools themselves (each pack's
-- DevTools module) -- the Zombies pack's Mystery Crate, Upgrader, power-ups
-- and icons, for one (Hooks).
local function renderHooks()
	Hooks.Render(body, { setStatus = setStatus, rebuild = function() build() end })
end

local RENDER = { Tag = renderTag, Packs = renderPacks, Maps = renderMaps, Props = renderProps, Regions = renderRegions, NPCs = renderNPCs, Weapons = renderWeapons, Items = renderItems, Bullets = renderBullets, Gunsmith = renderGunsmith, Anims = renderAnims, Hooks = renderHooks, Check = renderCheck, Code = renderCode }

-- WHERE EACH TAB WAS SCROLLED TO: a button redraws the tab, and the
-- redraw comes back where it was rather than at the top. Put back once the
-- new page is tall enough to scroll there (its size settles after the
-- layout runs).
local scrollFor = {}
local shownTab = nil

build = function()
	if root then
		if shownTab then scrollFor[shownTab] = root.CanvasPosition end
		root:Destroy()
	end
	tagList = nil

	root = Instance.new("ScrollingFrame")
	root.Size = UDim2.fromScale(1, 1)
	root.CanvasSize = UDim2.new()
	root.AutomaticCanvasSize = Enum.AutomaticSize.Y
	root.ScrollingDirection = Enum.ScrollingDirection.Y
	root.ScrollBarThickness = 6
	root.BorderSizePixel = 0
	root.BackgroundColor3 = UI.Color("MainBackground")
	root.Parent = widget

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 14)
	pad.Parent = root
	UI.List(root, 10)

	local tabs = UI.Grid(root, 66, 24)
	for _, name in ipairs(TABS) do
		UI.Button(tabs, name, function()
			tab = name
			-- The NPCs tab's front arrow is its own.
			if name ~= "NPCs" then NPCs.HideFront() end
			pcall(function() plugin:SetSetting("GlacierDevTools_tab", name) end)
			setStatus("")
			build()
		end, { active = tab == name })
	end

	body = UI.Block(root)
	-- The Props and Weapons tabs' previews sit over the 3D view: there only
	-- with their tab.
	if tab ~= "Props" then PropPlacer.HidePreview() end
	if tab ~= "Weapons" and tab ~= "Items" then ScenePreview.Hide("weapons") end
	if tab ~= "Hooks" then Hooks.Leave() end
	if tab ~= "Gunsmith" then GunsmithTab.Leave() end
	if tab ~= "Anims" then AnimTab.Leave() end
	local ok, err = pcall(RENDER[tab])
	if not ok then
		UI.Label(body, "This tab hit an error: " .. tostring(err), { small = true, color = "ErrorText" })
		warn("[Glacier Dev Tools] " .. tostring(err))
	end

	shownTab = tab
	local want = scrollFor[tab]
	if want and want.Y > 0 then
		local page = root
		local conn = nil
		local function restore()
			if root ~= page or not page.Parent then
				if conn then conn:Disconnect() end
				return
			end
			page.CanvasPosition = want
			if math.abs(page.CanvasPosition.Y - want.Y) < 1 and conn then
				conn:Disconnect()
				conn = nil
			end
		end
		conn = page:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(restore)
		restore()
		task.defer(restore)
		-- Never longer than this: a page that stays shorter keeps where it
		-- could get to, and scrolling is the user's again.
		task.delay(1, function()
			if conn then conn:Disconnect() end
		end)
	end
end

-- Coalesced: a burst of changes is one redraw at the end of the frame.
-- "tags" redraws only the Tag tab's list, so its search box keeps focus.
local pending = {}
local scheduled = false
local function refresh(which)
	if not widget.Enabled or not root then return end
	pending[which] = true
	if scheduled then return end
	scheduled = true
	task.defer(function()
		scheduled = false
		local todo = pending
		pending = {}
		if not root then return end
		if todo.all then
			build()
		elseif todo.tags and tab == "Tag" then
			renderTagList()
		end
	end)
end

--=====================================================================
-- WIRING
--=====================================================================

-- The overlay draws while the panel is open, and -- switched on from the
-- scene's own panel (SceneHud) -- the debug view or the labels while it is
-- closed.
local function overlayWanted()
	return widget.Enabled or Overlay.DebugOn() or Overlay.LabelsOn()
end

local function onEnabled()
	button:SetActive(widget.Enabled)
	Overlay.SetEnabled(overlayWanted())
	if not widget.Enabled then
		ScenePreview.Hide()
		NPCs.HideFront()
	end
	if widget.Enabled then build() end
end

local function sceneChanged()
	Overlay.SetEnabled(overlayWanted())
	if widget.Enabled then build() end
end
SceneHud.Init(plugin, sceneChanged)

-- A shortcut you can bind (File > Advanced > Customize Shortcuts).
local debugAction = plugin:CreatePluginAction("GlacierToggleDebug", "Glacier: debug view",
	"Show or hide Glacier's debug view on the scene", GLACIER_ICON, true)
debugAction.Triggered:Connect(function()
	Overlay.SetDebug(not Overlay.DebugOn())
	SceneHud.Refresh()
	sceneChanged()
end)

button.Click:Connect(function()
	widget.Enabled = not widget.Enabled
end)
widget:GetPropertyChangedSignal("Enabled"):Connect(onEnabled)

Selection.SelectionChanged:Connect(function() refresh("tags") end)

-- Packs and maps come and go (and maps move between their homes and
-- Workspace when opened). Redrawn only on the tabs that show them, and not
-- while you type in one of their boxes.
local function structural(inst)
	-- (The region preview's note of the place's lighting comes and goes.)
	if typeof(inst) == "Instance" and inst.Name == RegionPreview.STASH then return end
	if tab == "NPCs" then NPCs.Invalidate() end
	if tab == "Packs" or tab == "Maps" or tab == "NPCs" then refresh("all") end
end
ServerStorage.DescendantAdded:Connect(structural)
ServerStorage.DescendantRemoving:Connect(structural)
ReplicatedStorage.ChildAdded:Connect(structural)
ReplicatedStorage.ChildRemoved:Connect(structural)
workspace.ChildAdded:Connect(structural)
workspace.ChildRemoved:Connect(structural)

-- FOLDER ICONS (ReplicatedStorage.GlacierModules.FolderStyle): every folder in the place
-- gets the icon and tint for what it holds -- on load, when one is added,
-- and once you click off one you renamed. Plugins > Glacier: folder icons
-- turns it on and off (off takes ours away); Glacier: restyle folders does
-- the lot again. While a test runs, the game's own scripts do it.
if RunService:IsEdit() then
	local FOLDER_SETTING = "GlacierDevTools_folderIcons"
	local okSaved, saved = pcall(function() return plugin:GetSetting(FOLDER_SETTING) end)
	local iconsOn = not (okSaved and saved == false)
	local style = nil
	local function folderStyle()
		if style == nil then
			local m = (ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):FindFirstChild("FolderStyle")
			local ok, mod = false, nil
			if m and m:IsA("ModuleScript") then ok, mod = pcall(require, m) end
			style = (ok and type(mod) == "table") and mod or false
		end
		return style or nil
	end
	local roots = { workspace, ReplicatedStorage, ServerStorage }
	for _, name in ipairs({ "ServerScriptService", "ReplicatedFirst", "StarterPlayer", "StarterGui", "SoundService", "Lighting" }) do
		local ok, service = pcall(function() return game:GetService(name) end)
		if ok and service then roots[#roots + 1] = service end
	end
	-- One undo step for the lot; none when nothing changed.
	local function styleAll(clear)
		local fs = folderStyle()
		if not fs then return 0 end
		local token = History.Begin(clear and "Glacier: clear folder icons" or "Glacier: folder icons")
		local n = 0
		for _, root in ipairs(roots) do
			local ok, changed = pcall(fs.ApplyAll, root, clear)
			if ok then n = n + changed end
		end
		History.Finish(token, n > 0)
		return n
	end
	local function styleOne(folder)
		local fs = iconsOn and folderStyle()
		if fs and typeof(folder) == "Instance" and folder:IsA("Folder") and folder.Parent then
			pcall(fs.Apply, folder)
		end
	end
	-- Added: styled as part of whatever added it (a paste, a sync, a tool).
	for _, root in ipairs(roots) do
		root.DescendantAdded:Connect(styleOne)
	end
	-- Renamed: looked at again when you click off it (and when you click it).
	local lastPicked = {}
	Selection.SelectionChanged:Connect(function()
		if not iconsOn then return end
		local picked = Selection:Get()
		local check = {}
		for _, inst in ipairs(lastPicked) do check[#check + 1] = inst end
		for _, inst in ipairs(picked) do check[#check + 1] = inst end
		lastPicked = picked
		local fs = folderStyle()
		if not fs then return end
		local token = nil
		for _, inst in ipairs(check) do
			if typeof(inst) == "Instance" and inst:IsA("Folder") and inst.Parent then
				token = token or History.Begin("Glacier: folder icon")
				local ok, changed = pcall(fs.Apply, inst)
				if ok and changed then token.changed = true end
			end
		end
		if token then History.Finish(token, token.changed == true) end
	end)
	local toggleAction = plugin:CreatePluginAction("GlacierFolderIcons", "Glacier: folder icons",
		"Turn Glacier's folder icons and tints on or off", GLACIER_ICON, true)
	toggleAction.Triggered:Connect(function()
		iconsOn = not iconsOn
		pcall(function() plugin:SetSetting(FOLDER_SETTING, iconsOn) end)
		local n = styleAll(not iconsOn)
		print(("[Glacier Dev Tools] Folder icons %s (%d folders)."):format(iconsOn and "on" or "off", n))
	end)
	local restyleAction = plugin:CreatePluginAction("GlacierRestyleFolders", "Glacier: restyle folders",
		"Give every folder the icon and tint for what it holds", GLACIER_ICON, true)
	restyleAction.Triggered:Connect(function()
		if not iconsOn then
			iconsOn = true
			pcall(function() plugin:SetSetting(FOLDER_SETTING, true) end)
		end
		local n = styleAll(false)
		local fs = folderStyle()
		if fs and fs.Supported() == false then
			print("[Glacier Dev Tools] This Studio has no folder icons yet (ExplorerIconContent).")
		else
			print(("[Glacier Dev Tools] Restyled %d folders."):format(n))
		end
	end)
	if iconsOn then task.defer(styleAll, false) end
end

settings().Studio.ThemeChanged:Connect(function()
	if widget.Enabled then build() end
end)

plugin.Unloading:Connect(function()
	pcall(function() require(script.MuzzleTools).StopEdit() end)
	pcall(function() GunsmithTab.Leave() end)
	pcall(function() Hooks.Leave() end)
	pcall(function() require(script.GunsmithPoints).StopEdit() end)
	pcall(function() PropPlacer.Stop() end)
	pcall(function() PropPlacer.HidePreview() end)
	pcall(function() ScenePreview.Hide() end)
	pcall(function() require(script.PropEditor).Stop() end)
	pcall(function() require(script.ShotTest).Stop() end)
	Regions.StopPick()
	pcall(function() RegionPreview.Unload() end)
	Overlay.SetEnabled(false)
	SceneHud.Destroy()
end)

onEnabled()
