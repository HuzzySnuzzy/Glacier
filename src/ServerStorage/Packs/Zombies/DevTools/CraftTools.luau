-- ModuleScript: Zombies/DevTools/CraftTools
--
-- CRAFTABLES (Dev Tools, Hooks: Zombies, Craftables): things built at a
-- workbench from parts found round a map (the mode's Craft, from the pack's
-- Gamemodes/Zombies/Craftables).
--
--   New craftable   its id, its name, what it gives, and how many parts (1
--                   to 6). It is written into Craftables with its parts named
--                   for you (part1, part2, ...), and a sample is put where
--                   you look: a workbench with a box for each part standing
--                   on it where the built thing will stand. Shape the parts
--                   (keep each one's name: it is the part's id), then
--   Store looks     keeps them in the pack (Assets/Craftables/<id>): the
--                   whole as Finished, where it stands on the bench, and
--                   each part on its own -- what a part spot shows.
--   Edit looks      puts the stored looks (or boxes) back on a sample bench.
--   Part spots      an invisible marker for each part where you look
--                   (CraftPart; several for one part and the game picks one).
--   Workbench       a bench for it (CraftBench, with its CraftSpot).
--
-- Plain Lua 5.1, as the plugin is.

local ServerStorage = game:GetService("ServerStorage")
local CollectionService = game:GetService("CollectionService")
local Selection = game:GetService("Selection")

local CraftTools = {}

local COLOURS = {
	Color3.fromRGB(200, 120, 60), Color3.fromRGB(80, 150, 210), Color3.fromRGB(110, 190, 90),
	Color3.fromRGB(210, 190, 80), Color3.fromRGB(170, 100, 200), Color3.fromRGB(220, 90, 90),
}
local STAGE = "CraftableEdit_"
local SPOT_UP = 3.1   -- the CraftSpot over a bench's middle (a 3-stud bench: 1.6 over its top)

local form = { id = "", name = "", gives = "", count = 3 }

local function lit(v)
	if type(v) == "string" then return string.format("%q", v) end
	if type(v) == "boolean" then return tostring(v) end
	if type(v) == "number" then
		if v == math.floor(v) and math.abs(v) < 1e15 then return string.format("%d", v) end
		return (string.format("%.3f", v):gsub("0+$", ""):gsub("%.$", ""))
	end
	return "nil"
end

local function keyText(k)
	if type(k) == "string" and string.match(k, "^[%a_][%w_]*$") then return k end
	return "[" .. lit(k) .. "]"
end

local function findModule(pack)
	local function inPack(root)
		local modes = root and root:FindFirstChild("Gamemodes")
		local zombies = modes and modes:FindFirstChild("Zombies")
		local m = zombies and zombies:FindFirstChild("Craftables")
		if m and m:IsA("ModuleScript") then return m end
		return nil
	end
	local own = inPack(pack)
	if own then return own, pack end
	local packs = ServerStorage:FindFirstChild("Packs")
	for _, root in ipairs(packs and packs:GetChildren() or {}) do
		local m = inPack(root)
		if m then return m, root end
	end
	return nil
end

local function read(module)
	local copy = module:Clone()
	local ok, data = pcall(require, copy)
	copy:Destroy()
	if not ok or type(data) ~= "table" then return nil, tostring(data) end
	return data
end

-- The module's text: its notes kept, the table written out.
local function render(defs, old)
	local head = ""
	local at = old and string.find(old, "\nreturn {", 1, true)
	if at then head = string.sub(old, 1, at) end
	local ids = {}
	for id in pairs(defs) do table.insert(ids, id) end
	table.sort(ids)
	local out = { head .. "return {" }
	for _, id in ipairs(ids) do
		local d = defs[id]
		table.insert(out, "\t" .. keyText(id) .. " = {")
		table.insert(out, "\t\tname = " .. lit(tostring(d.name or id)) .. ",")
		table.insert(out, "\t\tparts = {")
		for _, p in ipairs(type(d.parts) == "table" and d.parts or {}) do
			table.insert(out, ("\t\t\t{ id = %s, name = %s },"):format(lit(tostring(p.id)), lit(tostring(p.name or p.id))))
		end
		table.insert(out, "\t\t},")
		table.insert(out, "\t\tgives = " .. lit(tostring(d.gives or "")) .. ",")
		table.insert(out, "\t\tbuildTime = " .. lit(tonumber(d.buildTime) or 3) .. ",")
		table.insert(out, "\t\ttakeTime = " .. lit(tonumber(d.takeTime) or 0.5) .. ",")
		table.insert(out, "\t\tcost = " .. lit(tonumber(d.cost) or 0) .. ",")
		table.insert(out, "\t},")
	end
	table.insert(out, "}")
	return table.concat(out, "\n") .. "\n"
end

local function write(module, text)
	local ok = pcall(function()
		game:GetService("ScriptEditorService"):UpdateSourceAsync(module, function() return text end)
	end)
	if not ok then ok = pcall(function() module.Source = text end) end
	return ok
end

local function sourceOf(module)
	local ok, text = pcall(function()
		return game:GetService("ScriptEditorService"):GetEditorSource(module)
	end)
	if ok and type(text) == "string" then return text end
	return module.Source
end

-- The pack's Assets/Craftables/<id> (made when `make`).
local function assetsOf(pack, id, make)
	if not pack then return nil end
	local assets = pack:FindFirstChild("Assets")
	if not assets and make then
		assets = Instance.new("Folder")
		assets.Name = "Assets"
		assets.Parent = pack
	end
	local all = assets and assets:FindFirstChild("Craftables")
	if not all and make and assets then
		all = Instance.new("Folder")
		all.Name = "Craftables"
		all.Parent = assets
	end
	local mine = all and all:FindFirstChild(id)
	if not mine and make and all then
		mine = Instance.new("Folder")
		mine.Name = id
		mine.Parent = all
	end
	return mine
end

local function lookPoint()
	local cam = workspace.CurrentCamera
	if not cam then return Vector3.new(0, 0, 0) end
	local hit = workspace:Raycast(cam.CFrame.Position, cam.CFrame.LookVector * 300)
	if hit then return hit.Position end
	return cam.CFrame.Position + cam.CFrame.LookVector * 30
end

-- Facing the camera, flat.
local function facingCamera(at)
	local cam = workspace.CurrentCamera
	local look = cam and (cam.CFrame.Position - at) or Vector3.new(0, 0, 1)
	look = Vector3.new(look.X, 0, look.Z)
	if look.Magnitude < 1e-3 then look = Vector3.new(0, 0, 1) end
	return CFrame.lookAt(at, at + look.Unit)
end

local function box(name, size, colour, cf, parent)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.Color = colour
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.CFrame = cf
	p.Parent = parent
	return p
end

local function bench(name, cf, parent, only)
	local b = box(name, Vector3.new(6, 3, 3), Color3.fromRGB(98, 73, 51), cf * CFrame.new(0, 1.5, 0), parent)
	b.Material = Enum.Material.WoodPlanks
	local spot = Instance.new("Attachment")
	spot.Name = "CraftSpot"
	spot.Position = Vector3.new(0, SPOT_UP, 0)
	spot.Parent = b
	if only then b:SetAttribute("Craftable", only) end
	return b, spot
end

-- A sample bench in the workspace with the parts standing on it: stored
-- looks when there are some, else a box each.
local function stage(pack, id, def)
	local old = workspace:FindFirstChild(STAGE .. id)
	if old then old:Destroy() end
	local root = Instance.new("Model")
	root.Name = STAGE .. id
	local base = facingCamera(lookPoint())
	local b, spot = bench("Bench", base, root, nil)
	local finished = nil
	local stored = assetsOf(pack, id, false)
	local storedWhole = stored and stored:FindFirstChild("Finished")
	if storedWhole then
		finished = storedWhole:Clone()
		finished:PivotTo(spot.WorldCFrame)
	else
		finished = Instance.new("Model")
		finished.Name = "Finished"
		local parts = type(def.parts) == "table" and def.parts or {}
		local n = math.max(#parts, 1)
		for i, p in ipairs(parts) do
			-- Side by side across the bench, standing on it.
			local x = (i - (n + 1) / 2) * 1.4
			box(tostring(p.id), Vector3.new(1.2, 1.2, 1.2), COLOURS[((i - 1) % #COLOURS) + 1],
				spot.WorldCFrame * CFrame.new(x, -SPOT_UP + 1.5 + 0.6, 0), finished)
		end
		finished.WorldPivot = spot.WorldCFrame
	end
	finished.Parent = root
	root.PrimaryPart = b
	root.Parent = workspace
	return root
end

local function store(pack, id, def)
	local root = workspace:FindFirstChild(STAGE .. id)
	local finished = root and root:FindFirstChild("Finished")
	local b = root and root:FindFirstChild("Bench")
	local spot = b and b:FindFirstChild("CraftSpot")
	if not (finished and spot) then return false, "no sample for " .. id .. " -- press Edit looks first" end
	local mine = assetsOf(pack, id, true)
	if not mine then return false, "no pack to keep it in" end
	for _, child in ipairs(mine:GetChildren()) do child:Destroy() end
	local whole = finished:Clone()
	whole.Name = "Finished"
	whole.WorldPivot = spot.WorldCFrame
	whole.Parent = mine
	local parts = Instance.new("Folder")
	parts.Name = "Parts"
	parts.Parent = mine
	local missing = {}
	for _, p in ipairs(type(def.parts) == "table" and def.parts or {}) do
		local piece = finished:FindFirstChild(tostring(p.id))
		if piece then
			local copy = piece:Clone()
			if copy:IsA("Model") then
				local cf = copy:GetBoundingBox()
				copy.WorldPivot = cf
			end
			copy.Parent = parts
		else
			table.insert(missing, tostring(p.id))
		end
	end
	return true, missing
end

-- The craftables section. kit: { UI, History, parentFor }.
function CraftTools.Render(body, ctx, kit)
	local UI, History = kit.UI, kit.History
	local sec = UI.Section(body, "Craftables", true)
	local module, pack = findModule(ctx.pack)
	if not module then
		UI.Label(sec, "No Gamemodes/Zombies/Craftables module in the pack.", { small = true, dim = true })
		return
	end
	local defs, why = read(module)
	if not defs then
		UI.Label(sec, "Craftables does not load: " .. tostring(why), { small = true })
		return
	end
	UI.Label(sec, "Things built at a workbench from parts found round the map. A part's look is its piece of the finished model (the shield's: its weapon model's Body, Top and Bottom).", { small = true, dim = true })

	local function saveDefs(label)
		local text = render(defs, sourceOf(module))
		local ok = History.Record("Glacier: " .. label, function()
			if not write(module, text) then error("Studio would not let Craftables be written") end
		end)
		return ok
	end

	local ids = {}
	for id in pairs(defs) do table.insert(ids, id) end
	table.sort(ids)
	for _, id in ipairs(ids) do
		local def = defs[id]
		local parts = type(def.parts) == "table" and def.parts or {}
		local names = {}
		for _, p in ipairs(parts) do table.insert(names, tostring(p.name or p.id) .. " (" .. tostring(p.id) .. ")") end
		local spots = 0
		for _, inst in ipairs(CollectionService:GetTagged("CraftPart")) do
			if inst:GetAttribute("Craftable") == id and inst:IsDescendantOf(workspace) then spots = spots + 1 end
		end
		UI.Label(sec, ("%s  --  %s  (gives %s)"):format(tostring(def.name or id), id, tostring(def.gives ~= "" and def.gives or "nothing yet")), { bold = true, small = true })
		UI.Label(sec, table.concat(names, ", ") .. ("  --  %d spot%s on the map"):format(spots, spots == 1 and "" or "s"), { small = true, dim = true })
		local r1 = UI.Row(sec)
		UI.Button(r1, "Edit looks", function()
			local root = nil
			local ok = History.Record("Glacier: craftable sample", function() root = stage(pack, id, def) end)
			if ok and root then
				Selection:Set({ root:FindFirstChild("Finished") or root })
				ctx.setStatus("Shape the parts on the bench (keep each one's name), then Store looks")
			else
				ctx.setStatus("Could not put the sample down", true)
			end
		end, { width = 90 })
		UI.Button(r1, "Store looks", function()
			local ok, res = false, nil
			History.Record("Glacier: store craftable looks", function() ok, res = store(pack, id, def) end)
			if ok then
				local missing = type(res) == "table" and res or {}
				ctx.setStatus(#missing == 0 and ("Kept " .. id .. "'s looks in the pack (Assets/Craftables/" .. id .. ")")
					or ("Kept -- but no piece named " .. table.concat(missing, ", ") .. " in it: those parts show nothing"), #missing > 0)
			else
				ctx.setStatus(tostring(res), true)
			end
		end, { width = 90 })
		UI.Button(r1, "Part spots", function()
			local made = {}
			local ok = History.Record("Glacier: craftable part spots", function()
				local at = facingCamera(lookPoint())
				local parent = kit.parentFor()
				for i, p in ipairs(parts) do
					local m = box("CraftPart_" .. id .. "_" .. tostring(p.id), Vector3.new(1, 1, 1), COLOURS[((i - 1) % #COLOURS) + 1],
						at * CFrame.new((i - (#parts + 1) / 2) * 3, 1.5, 0), parent)
					m.Transparency = 1
					m.CanCollide = false
					m.CanTouch = false
					m:SetAttribute("Craftable", id)
					m:SetAttribute("Part", tostring(p.id))
					CollectionService:AddTag(m, "CraftPart")
					table.insert(made, m)
				end
			end)
			if ok then
				Selection:Set(made)
				ctx.setStatus("A spot for each part (invisible; selected) -- move each where it is found")
			end
		end, { width = 90 })
		UI.Button(r1, "Workbench", function()
			local made = nil
			local ok = History.Record("Glacier: workbench", function()
				made = bench("Workbench_" .. id, facingCamera(lookPoint()), kit.parentFor(), id)
				CollectionService:AddTag(made, "CraftBench")
			end)
			if ok and made then
				Selection:Set({ made })
				ctx.setStatus("A workbench for " .. id .. " -- clear its Craftable for one that builds anything")
			end
		end, { width = 90 })
		local r2 = UI.Row(sec)
		UI.Button(r2, "Select spots", function()
			local list = {}
			for _, inst in ipairs(CollectionService:GetTagged("CraftPart")) do
				if inst:GetAttribute("Craftable") == id and inst:IsDescendantOf(workspace) then table.insert(list, inst) end
			end
			Selection:Set(list)
			ctx.setStatus(("%d selected"):format(#list))
		end, { width = 90 })
		UI.Label(r2, "Gives", { width = UDim.new(0, 40), small = true })
		local gives = UI.TextBox(r2, "shield, or a weapon's name", UDim.new(0, 160))
		gives.Text = tostring(def.gives or "")
		gives.FocusLost:Connect(function(enter)
			if not enter then return end
			def.gives = string.match(gives.Text, "^%s*(.-)%s*$")
			if saveDefs("craftable gives") then
				ctx.setStatus(id .. " gives " .. (def.gives ~= "" and def.gives or "nothing"))
			end
		end)
	end

	-- ---- a new one ----
	UI.Label(sec, "New craftable", { bold = true, small = true })
	local r = UI.Row(sec)
	UI.Label(r, "Id", { width = UDim.new(0, 20), small = true })
	local idBox = UI.TextBox(r, "turret", UDim.new(0, 90))
	idBox.Text = form.id
	idBox.FocusLost:Connect(function() form.id = string.match(idBox.Text, "^%s*(.-)%s*$") end)
	UI.Label(r, "Name", { width = UDim.new(0, 36), small = true })
	local nameBox = UI.TextBox(r, "Sentry Turret", UDim.new(0, 130))
	nameBox.Text = form.name
	nameBox.FocusLost:Connect(function() form.name = string.match(nameBox.Text, "^%s*(.-)%s*$") end)
	local r2 = UI.Row(sec)
	UI.Label(r2, "Gives", { width = UDim.new(0, 40), small = true })
	local givesBox = UI.TextBox(r2, "a weapon's name", UDim.new(0, 130))
	givesBox.Text = form.gives
	givesBox.FocusLost:Connect(function() form.gives = string.match(givesBox.Text, "^%s*(.-)%s*$") end)
	local r3 = UI.Row(sec)
	UI.Label(r3, "Parts", { width = UDim.new(0, 40), small = true })
	for n = 1, 6 do
		UI.Button(r3, tostring(n), function()
			form.count = n
			ctx.rebuild()
		end, { width = 28, active = form.count == n })
	end
	UI.Button(r3, "Make it", function()
		form.id = string.match(idBox.Text, "^%s*(.-)%s*$")
		form.name = string.match(nameBox.Text, "^%s*(.-)%s*$")
		form.gives = string.match(givesBox.Text, "^%s*(.-)%s*$")
		local id = form.id
		if not string.match(id, "^[%a_][%w_]*$") then
			ctx.setStatus("An id is letters, digits and _, starting with a letter", true)
			return
		end
		if defs[id] then
			ctx.setStatus(id .. " is already one", true)
			return
		end
		local name = form.name ~= "" and form.name or id
		local short = string.match(name, "(%S+)%s*$") or name
		local parts = {}
		for i = 1, form.count do
			table.insert(parts, { id = "part" .. i, name = short .. " part " .. i })
		end
		defs[id] = { name = name, parts = parts, gives = form.gives, buildTime = 3, takeTime = 0.5, cost = 0 }
		if not saveDefs("new craftable " .. id) then
			ctx.setStatus("Could not write Craftables", true)
			return
		end
		local root = nil
		History.Record("Glacier: craftable sample", function() root = stage(pack, id, defs[id]) end)
		if root then Selection:Set({ root:FindFirstChild("Finished") or root }) end
		form.id, form.name, form.gives = "", "", ""
		ctx.setStatus(("Made %s with %d parts: shape them on the sample bench, then Store looks"):format(id, #parts))
		ctx.rebuild()
	end, { width = 70, active = true })
end

return CraftTools
