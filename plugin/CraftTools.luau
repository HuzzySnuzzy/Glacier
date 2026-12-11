-- ModuleScript: CraftTools
-- Three sections of the Items (and Weapons) tab, for what a survival pack
-- builds with:
--
--   ARMOUR        a piece of worn gear: its slot, its class bonuses, the set
--                 it belongs to, and how it looks on the body -- clothing
--                 and accessory ids, as an NPC's look.
--   ARMOUR SETS   a pack's ArmorSets module: which pieces make a set and the
--                 bonus they give, only when every piece is on.
--   RECIPE        what the picked item or weapon is made from: inputs and
--                 counts, the station it is made at, how many it makes.
--
-- All three write module source (WeaponSource) the way the rest of the tab
-- does, with undo (writeModule).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = require(script.Parent.UI)
local CodeIndex = require(script.Parent.CodeIndex)
local Editor = require(script.Parent.Editor)
local WeaponSource = require(script.Parent.WeaponSource)

local CraftTools = {}

local CLASS_LIST = { "all", "melee", "ranged", "rogue", "healer", "engineer" }
local SLOT_LIST = { "head", "body", "legs", "accessory" }

local state = {
	armour = {
		name = "", pack = nil, slot = "head", set = "", newSet = "",
		bonuses = { { "melee", "damage", "0.05" } },
		shirt = "", pants = "", tshirt = "", accessories = "", description = "",
	},
	sets = { pack = nil, editing = nil },
	recipe = { module = nil, station = "", count = "1", inputs = {}, search = "" },
}

local function trim(s) return (tostring(s or ""):match("^%s*(.-)%s*$")) end

local function sourceOf(module)
	return (module and CodeIndex.SourceOf(module)) or ""
end

--=====================================================================
-- FINDING THINGS
--=====================================================================

-- A pack's gear: { { class, slot, set, module } }.
local function gearIn(pack)
	local out = {}
	local items = pack and pack:FindFirstChild("Items")
	if not items then return out end
	for _, d in ipairs(items:GetDescendants()) do
		if d:IsA("ModuleScript") and not d:FindFirstAncestorWhichIsA("ModuleScript") then
			local src = sourceOf(d)
			if string.find(src, "gear%s*=%s*{") then
				table.insert(out, {
					class = d.Name,
					slot = WeaponSource.Unquote(WeaponSource.Get(src, "gear.slot")) or "body",
					set = WeaponSource.Unquote(WeaponSource.Get(src, "gear.set")),
					module = d,
				})
			end
		end
	end
	table.sort(out, function(a, b) return a.class < b.class end)
	return out
end

-- Every item and weapon a recipe could take or make: { name, ... }.
local function everything(packRoots)
	local out, seen = {}, {}
	local function from(folder)
		if not folder then return end
		for _, d in ipairs(folder:GetDescendants()) do
			if d:IsA("ModuleScript") and not d:FindFirstAncestorWhichIsA("ModuleScript") and not seen[d.Name] then
				seen[d.Name] = true
				table.insert(out, d.Name)
			end
		end
	end
	for _, root in ipairs(packRoots()) do
		from(root:FindFirstChild("Items"))
		from(root:FindFirstChild("Weapons"))
	end
	from(ReplicatedStorage:FindFirstChild("Items"))
	from(ReplicatedStorage:FindFirstChild("Weapons"))
	table.sort(out, function(a, b) return a:lower() < b:lower() end)
	return out
end

-- The stations recipes and builds already name ("Workbench", "Stove"...).
local function stationsIn(packRoots)
	local out, seen = {}, {}
	for _, root in ipairs(packRoots()) do
		local items = root:FindFirstChild("Items")
		if items then
			for _, d in ipairs(items:GetDescendants()) do
				if d:IsA("ModuleScript") then
					for name in string.gmatch(sourceOf(d), "station%s*=%s*\"([^\"]+)\"") do
						if not seen[name] then
							seen[name] = true
							table.insert(out, name)
						end
					end
				end
			end
		end
	end
	table.sort(out)
	return out
end

local function setsModuleOf(pack)
	local m = pack and pack:FindFirstChild("ArmorSets")
	return (m and m:IsA("ModuleScript")) and m or nil
end

--=====================================================================
-- BONUS ROWS: class, key, value -- shared by armour and sets
--=====================================================================

local function bonusRows(sec, rows, ctx, cycle)
	for i, row in ipairs(rows) do
		local r = UI.Row(sec)
		UI.Button(r, row[1], function()
			row[1] = cycle(CLASS_LIST, row[1])
			local keys = WeaponSource.KeysFor(row[1])
			if not table.find(keys, row[2]) then row[2] = keys[1] end
			ctx.rebuild()
		end, { width = 74 })
		UI.Button(r, row[2], function()
			row[2] = cycle(WeaponSource.KeysFor(row[1]), row[2])
			ctx.rebuild()
		end, { width = 96 })
		local box = UI.TextBox(r, "0.1", UDim.new(0, 52))
		box.Text = tostring(row[3] or "")
		box.FocusLost:Connect(function() row[3] = trim(box.Text) end)
		UI.Button(r, "x", function()
			table.remove(rows, i)
			ctx.rebuild()
		end, { width = 22 })
	end
	local add = UI.Row(sec)
	UI.Button(add, "+ bonus", function()
		table.insert(rows, { "all", "damage", "0.05" })
		ctx.rebuild()
	end, { width = 80 })
	UI.Label(add, "damage, speed, heal: shares (0.1 = +10%); stealth, drones, turrets: counts",
		{ dim = true, small = true, width = UDim.new(1, -86) })
end

--=====================================================================
-- ARMOUR
--=====================================================================

function CraftTools.ArmourSection(body, ctx, deps)
	local f = state.armour
	local roots = deps.packRoots()
	if not f.pack or not f.pack.Parent then f.pack = roots[1] end
	local sec = UI.Section(body, "New armour", true)
	UI.Label(sec, "Worn gear with class bonuses, a set, and a look on the body. The pack decides how it goes on "
		.. "(Entropy Station: Wear in the bag).", { dim = true, small = true })

	local r1 = UI.Row(sec)
	UI.Label(r1, "Name", { width = UDim.new(0, 70) })
	local name = UI.TextBox(r1, "e.g. RiotHelmet", UDim.new(1, -76))
	name.Text = f.name
	name.FocusLost:Connect(function() f.name = trim(name.Text) end)

	local r2 = UI.Row(sec)
	UI.Label(r2, "Pack", { width = UDim.new(0, 70) })
	UI.Button(r2, f.pack and f.pack.Name or "(no packs)", function()
		if #roots > 0 then f.pack = deps.cycle(roots, f.pack) ctx.rebuild() end
	end, { width = 160 })
	UI.Label(r2, "Worn on", { width = UDim.new(0, 56) })
	UI.Button(r2, f.slot, function()
		f.slot = deps.cycle(SLOT_LIST, f.slot)
		ctx.rebuild()
	end, { width = 84 })

	UI.Label(sec, "Bonuses while worn:", { small = true, dim = true })
	bonusRows(sec, f.bonuses, ctx, deps.cycle)

	-- The set it is in: one the pack has, or a new name.
	local sets = {}
	local setsModule = setsModuleOf(f.pack)
	for _, set in ipairs(setsModule and WeaponSource.ReadSets(sourceOf(setsModule)) or {}) do
		table.insert(sets, set.id)
	end
	for _, g in ipairs(gearIn(f.pack)) do
		if g.set and not table.find(sets, g.set) then table.insert(sets, g.set) end
	end
	table.sort(sets)
	table.insert(sets, 1, "")
	local r3 = UI.Row(sec)
	UI.Label(r3, "Set", { width = UDim.new(0, 70) })
	UI.Button(r3, f.set ~= "" and f.set or "(none)", function()
		f.set = deps.cycle(sets, f.set)
		ctx.rebuild()
	end, { width = 130 })
	local newSet = UI.TextBox(r3, "or a new set's name", UDim.new(1, -212))
	newSet.Text = f.newSet
	newSet.FocusLost:Connect(function() f.newSet = trim(newSet.Text) end)

	UI.Label(sec, "Look on the body -- catalog ids (the number in the item's link; links paste fine):",
		{ small = true, dim = true })
	local function idRow(label, field, placeholder)
		local r = UI.Row(sec)
		UI.Label(r, label, { width = UDim.new(0, 84) })
		local box = UI.TextBox(r, placeholder, UDim.new(1, -90))
		box.Text = f[field]
		box.FocusLost:Connect(function() f[field] = trim(box.Text) end)
	end
	idRow("Shirt", "shirt", "a Shirt's catalog id")
	idRow("Pants", "pants", "a Pants' catalog id")
	idRow("T-shirt", "tshirt", "a T-Shirt's catalog id")
	idRow("Accessories", "accessories", "hats, armour pieces... ids, comma between")

	local r4 = UI.Row(sec)
	UI.Label(r4, "Description", { width = UDim.new(0, 84) })
	local desc = UI.TextBox(r4, "what the bag says about it", UDim.new(1, -90))
	desc.Text = f.description
	desc.FocusLost:Connect(function() f.description = trim(desc.Text) end)

	UI.Label(sec, "Its model: one box beside the module, for you to replace with real art of the same name.",
		{ dim = true, small = true })

	UI.Button(sec, "Create armour", function()
		f.name = trim(name.Text)
		if not string.match(f.name, "^[%a][%w_]*$") then
			ctx.setStatus("A name is letters, digits and _, starting with a letter (it is the item's class)", true)
			return
		end
		if not f.pack then
			ctx.setStatus("There is no pack to put it in: make ServerStorage.Packs/<YourPack> first", true)
			return
		end
		local items = f.pack:FindFirstChild("Items")
		if items and items:FindFirstChild(f.name, true) then
			ctx.setStatus(f.pack.Name .. " already has an item called " .. f.name, true)
			return
		end
		local setName = f.newSet ~= "" and f.newSet or f.set
		if setName ~= "" and not string.match(setName, "^[%a_][%w_]*$") then
			ctx.setStatus("A set's name is letters, digits and _ (it is its id)", true)
			return
		end
		local one = function(text) return WeaponSource.AssetIds(text)[1] end
		local source = WeaponSource.ArmourTemplate({
			name = f.name, slot = f.slot, set = setName, bonuses = f.bonuses,
			look = { shirt = one(f.shirt), pants = one(f.pants), tshirt = one(f.tshirt),
				accessories = WeaponSource.AssetIds(f.accessories) },
			survival = deps.packUsesSurvival(f.pack), description = f.description,
		})
		if not items then
			items = Instance.new("Folder")
			items.Name = "Items"
			items.Parent = f.pack
		end
		local gearFolder = items:FindFirstChild("Gear")
		if not gearFolder then
			gearFolder = Instance.new("Folder")
			gearFolder.Name = "Gear"
			gearFolder.Parent = items
		end
		local ok, module = deps.writeModule(nil, gearFolder, f.name, source, "new armour " .. f.name)
		if not ok then
			ctx.setStatus(module, true)
			return
		end
		-- One box, to be designed later.
		local model = Instance.new("Model")
		model.Name = f.name
		local part = Instance.new("Part")
		part.Name = "Box"
		part.Size = f.slot == "head" and Vector3.new(1.3, 0.9, 1.3) or f.slot == "legs" and Vector3.new(1.2, 1.6, 0.6)
			or f.slot == "accessory" and Vector3.new(0.6, 0.4, 0.6) or Vector3.new(1.6, 1.6, 0.8)
		part.Color = Color3.fromRGB(120, 120, 128)
		part.Material = Enum.Material.Fabric
		part.Anchored = true
		part.Parent = model
		model.PrimaryPart = part
		model.Parent = gearFolder
		f.name, f.newSet = "", ""
		if setName ~= "" then f.set = setName end
		deps.select(module)
		ctx.setStatus(("Made %s%s"):format(module:GetFullName(),
			setName ~= "" and (" (in the " .. setName .. " set: give the set its bonus under Armour sets)") or ""))
		Editor.Open(module)
		ctx.rebuild()
	end, { active = true })
end

--=====================================================================
-- ARMOUR SETS
--=====================================================================

-- Gear's own gear.set kept in step with a set's pieces: on for the ones in
-- it, off for ones that left it.
local function syncPieces(pack, id, pieces, deps)
	local inSet = {}
	for _, p in ipairs(pieces) do inSet[p] = true end
	for _, g in ipairs(gearIn(pack)) do
		local text = sourceOf(g.module)
		local new = nil
		if inSet[g.class] and g.set ~= id then
			new = WeaponSource.Set(text, "gear.set", string.format("%q", id))
		elseif not inSet[g.class] and g.set == id then
			new = WeaponSource.Remove(text, "gear.set")
		end
		if new and new ~= text then deps.writeModule(g.module, nil, nil, new, g.class .. ".gear.set") end
	end
end

function CraftTools.SetsSection(body, ctx, deps)
	local s = state.sets
	local roots = deps.packRoots()
	if not s.pack or not s.pack.Parent then s.pack = state.armour.pack or roots[1] end
	local sec = UI.Section(body, "Armour sets", true)
	UI.Label(sec, "A set's bonus counts only with EVERY piece on. Kept in the pack's ArmorSets module.",
		{ dim = true, small = true })

	local r1 = UI.Row(sec)
	UI.Label(r1, "Pack", { width = UDim.new(0, 70) })
	UI.Button(r1, s.pack and s.pack.Name or "(no packs)", function()
		if #roots > 0 then
			s.pack = deps.cycle(roots, s.pack)
			s.editing = nil
			ctx.rebuild()
		end
	end, { width = 160 })
	local module = setsModuleOf(s.pack)
	local text = module and sourceOf(module) or ""
	local sets = WeaponSource.ReadSets(text)
	local gear = gearIn(s.pack)

	if not s.editing then
		if #sets == 0 then
			UI.Label(sec, "No sets yet.", { dim = true, small = true })
		end
		for _, set in ipairs(sets) do
			local r = UI.Row(sec)
			UI.Label(r, ("%s  (%d pieces)"):format(set.name, #set.pieces), { width = UDim.new(1, -132) })
			UI.Button(r, "Edit", function()
				s.editing = { id = set.id, name = set.name, pieces = table.clone(set.pieces),
					bonuses = {}, description = set.description, isNew = false }
				for _, b in ipairs(set.bonuses) do table.insert(s.editing.bonuses, { b[1], b[2], tostring(b[3]) }) end
				ctx.rebuild()
			end, { width = 56 })
			UI.Button(r, "Delete", function()
				local new = WeaponSource.Remove(text, set.id)
				if not new then return end
				local ok, why = deps.writeModule(module, nil, nil, new, "delete set " .. set.id)
				if not ok then ctx.setStatus(why, true) return end
				syncPieces(s.pack, set.id, {}, deps)
				ctx.setStatus("Deleted the " .. set.name .. " set")
				ctx.rebuild()
			end, { width = 64 })
		end
		UI.Button(sec, "New set", function()
			s.editing = { id = "", name = "", pieces = {}, bonuses = { { "all", "damage", "0.1" } }, description = "", isNew = true }
			ctx.rebuild()
		end, { width = 90 })
		return
	end

	-- EDITING one.
	local e = s.editing
	local r2 = UI.Row(sec)
	UI.Label(r2, "Id", { width = UDim.new(0, 70) })
	if e.isNew then
		local id = UI.TextBox(r2, "e.g. Riot (letters, digits, _)", UDim.new(1, -76))
		id.Text = e.id
		id.FocusLost:Connect(function() e.id = trim(id.Text) end)
	else
		UI.Label(r2, e.id, { width = UDim.new(1, -76) })
	end
	local r3 = UI.Row(sec)
	UI.Label(r3, "Name", { width = UDim.new(0, 70) })
	local nm = UI.TextBox(r3, "shown to players", UDim.new(1, -76))
	nm.Text = e.name
	nm.FocusLost:Connect(function() e.name = trim(nm.Text) end)

	UI.Label(sec, "Pieces (the pack's gear; click to add or take out):", { small = true, dim = true })
	local grid = UI.Grid(sec, 150, 22)
	local bySlot = {}
	for _, g in ipairs(gear) do
		local on = table.find(e.pieces, g.class) ~= nil
		if on then bySlot[g.slot] = (bySlot[g.slot] or 0) + 1 end
		UI.Button(grid, ("%s (%s)"):format(g.class, g.slot), function()
			local i = table.find(e.pieces, g.class)
			if i then table.remove(e.pieces, i) else table.insert(e.pieces, g.class) end
			ctx.rebuild()
		end, { active = on })
	end
	if #gear == 0 then UI.Label(sec, "This pack has no gear yet: make some under New armour.", { dim = true, small = true }) end
	for slot, n in pairs(bySlot) do
		if n > 1 then
			UI.Label(sec, ("Two pieces are worn on the %s: only one can be on at a time, so this set could never be full."):format(slot),
				{ color = "WarningText", small = true })
		end
	end
	-- Pieces it names that are not in this pack (another pack's, or gone).
	for _, p in ipairs(e.pieces) do
		local here = false
		for _, g in ipairs(gear) do if g.class == p then here = true end end
		if not here then UI.Label(sec, p .. ": not gear in this pack (kept as written)", { dim = true, small = true }) end
	end

	UI.Label(sec, "Set bonus (with every piece on):", { small = true, dim = true })
	bonusRows(sec, e.bonuses, ctx, deps.cycle)
	local r4 = UI.Row(sec)
	UI.Label(r4, "Description", { width = UDim.new(0, 84) })
	local desc = UI.TextBox(r4, "what the set does, for players", UDim.new(1, -90))
	desc.Text = e.description
	desc.FocusLost:Connect(function() e.description = trim(desc.Text) end)

	local r5 = UI.Row(sec)
	UI.Button(r5, "Save set", function()
		if not string.match(e.id, "^[%a_][%w_]*$") then
			ctx.setStatus("A set's id is letters, digits and _, starting with a letter", true)
			return
		end
		if e.isNew then
			for _, set in ipairs(sets) do
				if set.id == e.id then
					ctx.setStatus(s.pack.Name .. " already has a set called " .. e.id, true)
					return
				end
			end
		end
		if #e.pieces < 2 then
			ctx.setStatus("A set needs two pieces or more", true)
			return
		end
		local entry = WeaponSource.SetEntry({ id = e.id, name = e.name ~= "" and e.name or e.id, pieces = e.pieces,
			bonuses = e.bonuses, description = e.description })
		local new, why = WeaponSource.Upsert(text, e.id, entry, WeaponSource.SETS_TEMPLATE)
		if not new then
			ctx.setStatus(why, true)
			return
		end
		local ok, result = deps.writeModule(module, s.pack, "ArmorSets", new, "set " .. e.id)
		if not ok then
			ctx.setStatus(result, true)
			return
		end
		syncPieces(s.pack, e.id, e.pieces, deps)
		ctx.setStatus(("Saved the %s set (%d pieces)"):format(e.name ~= "" and e.name or e.id, #e.pieces))
		s.editing = nil
		ctx.rebuild()
	end, { width = 90, active = true })
	UI.Button(r5, "Cancel", function()
		s.editing = nil
		ctx.rebuild()
	end, { width = 70 })
end

--=====================================================================
-- RECIPE
--=====================================================================

function CraftTools.RecipeSection(body, ctx, deps, module)
	local r = state.recipe
	local sec = UI.Section(body, "Recipe", true)
	if not module then
		UI.Label(sec, "Pick an item or weapon above to say what it is made from.", { dim = true, small = true })
		return
	end
	local text = sourceOf(module)
	if r.module ~= module then
		local now = WeaponSource.ParseRecipe(WeaponSource.Get(text, "survival.recipe"))
		r.module = module
		r.station = now.station or ""
		r.count = tostring(now.count or 1)
		r.inputs = {}
		for _, pair in ipairs(now.inputs) do table.insert(r.inputs, { pair[1], tostring(pair[2]) }) end
		r.search = ""
	end
	local has = WeaponSource.Get(text, "survival.recipe") ~= nil
	UI.Label(sec, ("What %s is made from (survival packs: made at the station's crafting list, shown once a player "
		.. "has picked up one of its inputs). %s"):format(module.Name, has and "It has one now." or "It has none yet."),
		{ dim = true, small = true })

	local stations = stationsIn(deps.packRoots)
	table.insert(stations, 1, "")
	local r1 = UI.Row(sec)
	UI.Label(r1, "Made at", { width = UDim.new(0, 70) })
	UI.Button(r1, r.station ~= "" and r.station or "(by hand)", function()
		r.station = deps.cycle(stations, r.station) or ""
		ctx.rebuild()
	end, { width = 120 })
	local typed = UI.TextBox(r1, "or another station", UDim.new(1, -260))
	typed.FocusLost:Connect(function()
		local v = trim(typed.Text)
		if v ~= "" then
			r.station = v
			ctx.rebuild()
		end
	end)
	UI.Label(r1, "Makes", { width = UDim.new(0, 40) })
	local count = UI.TextBox(r1, "1", UDim.new(0, 26))
	count.Text = r.count
	count.FocusLost:Connect(function() r.count = trim(count.Text) end)

	UI.Label(sec, "Takes:", { small = true, dim = true })
	for i, pair in ipairs(r.inputs) do
		local row = UI.Row(sec)
		UI.Label(row, pair[1], { width = UDim.new(1, -110) })
		local n = UI.TextBox(row, "1", UDim.new(0, 40))
		n.Text = pair[2]
		n.FocusLost:Connect(function() pair[2] = trim(n.Text) end)
		UI.Button(row, "x", function()
			table.remove(r.inputs, i)
			ctx.rebuild()
		end, { width = 22 })
	end
	if #r.inputs == 0 then UI.Label(sec, "Nothing yet: add what it takes below.", { dim = true, small = true }) end

	local r2 = UI.Row(sec)
	UI.Label(r2, "Add", { width = UDim.new(0, 70) })
	local search = UI.TextBox(r2, "search items and weapons", UDim.new(1, -76))
	search.Text = r.search
	search.FocusLost:Connect(function()
		r.search = trim(search.Text)
		ctx.rebuild()
	end)
	local q = r.search:lower()
	local grid = UI.Grid(sec, 130, 22)
	local shown = 0
	for _, name in ipairs(everything(deps.packRoots)) do
		if shown < 12 and name ~= module.Name and (q == "" or string.find(name:lower(), q, 1, true)) then
			local already = false
			for _, pair in ipairs(r.inputs) do if pair[1] == name then already = true end end
			if not already then
				shown = shown + 1
				UI.Button(grid, name, function()
					table.insert(r.inputs, { name, "1" })
					ctx.rebuild()
				end)
			end
		end
	end

	local r3 = UI.Row(sec)
	UI.Button(r3, "Save recipe", function()
		local inputs = {}
		for _, pair in ipairs(r.inputs) do
			local n = tonumber(pair[2])
			if not (n and n >= 1) then
				ctx.setStatus(pair[1] .. " needs a count of 1 or more", true)
				return
			end
			table.insert(inputs, { pair[1], math.floor(n) })
		end
		if #inputs == 0 then
			ctx.setStatus("A recipe takes at least one thing", true)
			return
		end
		local literal = WeaponSource.RecipeLiteral({ station = r.station, count = tonumber(r.count) or 1, inputs = inputs })
		local new, why = WeaponSource.Set(sourceOf(module), "survival.recipe", literal)
		if not new then
			ctx.setStatus(why, true)
			return
		end
		local ok, err = deps.writeModule(module, nil, nil, new, module.Name .. " recipe")
		if not ok then
			ctx.setStatus(err, true)
			return
		end
		ctx.setStatus(("Saved %s's recipe: %d input%s%s"):format(module.Name, #inputs, #inputs == 1 and "" or "s",
			r.station ~= "" and (" at a " .. r.station) or ", by hand"))
		ctx.rebuild()
	end, { width = 100, active = true })
	if has then
		UI.Button(r3, "Remove recipe", function()
			local new = WeaponSource.Remove(sourceOf(module), "survival.recipe")
			if not new then return end
			local ok, err = deps.writeModule(module, nil, nil, new, module.Name .. " recipe removed")
			if not ok then ctx.setStatus(err, true) return end
			r.module = nil
			ctx.setStatus(module.Name .. " has no recipe now")
			ctx.rebuild()
		end, { width = 110 })
	end
end

-- Forget what the sections were holding for a module that is gone.
function CraftTools.Reset()
	state.recipe.module = nil
end

return CraftTools
