-- ModuleScript: NPCs
--
-- THE NPC DRESSER: every kind of NPC there is, and its settings -- how it
-- looks, who it fights, its health, speeds, accuracy and strength. Settings
-- are attributes on a Configuration named after the kind; the engine's
-- ReplicatedStorage.GlacierModules.NPCKindFields lists them (read from a copy, so a field
-- added there shows up here) and NPCServer lays them over the kind's
-- definition every time one spawns.
--
-- WHERE KINDS ARE FOUND: the code that defines them (DefineNPC("soldier",
-- ...) in any script or module in ServerStorage, ReplicatedStorage or
-- ServerScriptService -- so a pack inserted with the pack loader shows its
-- kinds), settings already made, and the Kind of every NPCSpawner.
--
-- WHERE A KIND'S SETTINGS GO: in the pack that defines it (its NPCs folder:
-- they travel with the pack), or, for a kind no pack here defines, in
-- ServerStorage.NPCKinds (the place's own). Where both exist, the place's
-- wins (PackServer keeps it).
--
-- Lua 5.1 subset (see init.server).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local Selection = game:GetService("Selection")

local History = require(script.Parent.History)
local Packs = require(script.Parent.Packs)

local NPCs = {}

local plugin

function NPCs.Init(p)
	plugin = p
end

--=====================================================================
-- THE FIELDS (from the engine)
--=====================================================================

local FALLBACK = { FOLDER = "NPCKinds", PACK_FOLDER = "NPCs", groups = {}, fields = {} }
local CACHE_SECONDS = 3
local cache, cachedLive, cachedAt = nil, false, 0

local function requireCopy(name)
	local module = ReplicatedStorage:FindFirstChild(name)
	if not (module and module:IsA("ModuleScript")) then return nil end
	local copy = module:Clone()
	local ok, value = pcall(require, copy)
	copy:Destroy()
	if not ok then
		warn("[Glacier Dev Tools] " .. name .. " did not load: " .. tostring(value))
		return nil
	end
	return value
end

-- The field list, and whether it is the engine's (false: none found).
function NPCs.Fields()
	if cache and os.clock() - cachedAt < CACHE_SECONDS then return cache, cachedLive end
	local list = requireCopy("NPCKindFields")
	if type(list) == "table" and type(list.fields) == "table" then
		cache, cachedLive = list, true
	else
		cache, cachedLive = FALLBACK, false
	end
	cachedAt = os.clock()
	return cache, cachedLive
end

--=====================================================================
-- FINDING KINDS
--=====================================================================

local function packOf(inst)
	local packs = Packs.Folder()
	if not packs then return nil end
	local node = inst
	while node and node.Parent do
		if node.Parent == packs then return node end
		node = node.Parent
	end
	return nil
end

-- Comments out, so a DefineNPC in one is not a kind.
local function stripComments(src)
	src = string.gsub(src, "%-%-%[(=*)%[.-%]%1%]", "")
	src = string.gsub(src, "%-%-[^\n]*", "")
	return src
end

-- The simple values a definition writes out (`health = 100`), for showing
-- what a field is when it is not set. Reads the table after `DefineNPC(...,`
-- to its closing brace, at its own depth only.
local function readDefaults(src, from)
	local out = {}
	local depth = 1
	local i = from
	local len = string.len(src)
	local lineStart = from
	while i <= len and depth > 0 do
		local c = string.sub(src, i, i)
		if c == '"' or c == "'" then
			local close = string.find(src, c, i + 1, true)
			i = close or len
		elseif c == "{" then
			depth = depth + 1
		elseif c == "}" then
			depth = depth - 1
		elseif c == "\n" then
			lineStart = i + 1
		end
		if depth == 1 and c == "," then
			local piece = string.sub(src, lineStart, i - 1)
			local key, value = string.match(piece, "^%s*([%a_][%w_]*)%s*=%s*(.-)%s*$")
			if key and value then
				if string.match(value, "^%-?[%d%.]+$") or value == "true" or value == "false" then
					out[key] = value
				elseif string.match(value, '^"[^"]*"$') then
					out[key] = string.sub(value, 2, -2)
				end
			end
			lineStart = i + 1
		end
		-- `melee = { damage = 34, ... }`: its damage, for Strength (melee).
		if depth == 2 and c == "{" then
			local before = string.sub(src, lineStart, i)
			-- `look = { shirt = { 123 }, pants = { 456 } }`: each as "look.shirt".
			if string.match(before, "look%s*=%s*{$") then
				local body = string.match(src, "^(%b{})", i)
				if body then
					for key, ids in string.gmatch(body, "([%a_][%w_]*)%s*=%s*{([^{}]*)}") do
						local found = {}
						if key == "skin" then
							for hex in string.gmatch(ids, "#%x%x%x%x%x%x") do table.insert(found, string.lower(hex)) end
							if #found > 0 then out["look.skin"] = table.concat(found, "; ") end
						else
							for id in string.gmatch(ids, "%d%d%d+") do table.insert(found, id) end
							if #found > 0 then out["look." .. key] = table.concat(found, ", ") end
						end
					end
				end
			end
			if string.match(before, "melee%s*=%s*{$") then
				local inner = string.match(src, "^{(.-)}", i)
				local dmg = inner and string.match(inner, "damage%s*=%s*([%d%.]+)")
				if dmg then out.melee = dmg end
			end
			-- `hunts = { "zombie" }` and the like, as a list.
			local listKey = string.match(before, "([%a_][%w_]*)%s*=%s*{$")
			if listKey then
				local inner = string.match(src, "^{([^{}]*)}", i)
				if inner then
					local names = {}
					for name in string.gmatch(inner, '"([^"]+)"') do table.insert(names, name) end
					if #names > 0 then out[listKey] = table.concat(names, ", ") end
				end
			end
		end
		i = i + 1
	end
	return out
end

local ROOTS = { ServerStorage, ReplicatedStorage, ServerScriptService }
local scanCache, scannedAt = nil, 0

-- Every kind there is: { key, name, script, pack, defaults, spawners }, by name.
function NPCs.Kinds()
	if scanCache and os.clock() - scannedAt < CACHE_SECONDS then return scanCache end
	local byKey = {}
	local list = {}
	local function kind(name)
		local key = string.lower(name)
		local k = byKey[key]
		if not k then
			k = { key = key, name = name, defaults = {}, spawners = {} }
			byKey[key] = k
			table.insert(list, k)
		end
		return k
	end

	for _, root in ipairs(ROOTS) do
		for _, d in ipairs(root:GetDescendants()) do
			if d:IsA("LuaSourceContainer") then
				local ok, src = pcall(function() return d.Source end)
				if ok and type(src) == "string" and string.find(src, "DefineNPC", 1, true) then
					src = stripComments(src)
					for name, after in string.gmatch(src, "DefineNPC[%s%(,]*[\"']([%w_%-]+)[\"']%s*,%s*{()") do
						local k = kind(name)
						if not k.script then
							k.script = d
							k.pack = packOf(d)
							k.defaults = readDefaults(src, after)
						end
					end
					-- Made through a helper (DefineNPC("zombie", def(6, ...))):
					-- listed too, its defaults unread -- but the one behaviour
					-- the script names, if it names just one, is taken as its.
					local named, count = nil, 0
					for b in string.gmatch(src, "behavior%s*=%s*[\"']([%w_%-]+)[\"']") do
						named, count = b, count + 1
					end
					for name in string.gmatch(src, "DefineNPC[%s%(,]*[\"']([%w_%-]+)[\"']%s*,") do
						local k = kind(name)
						if not k.script then
							k.script = d
							k.pack = packOf(d)
							if count == 1 then k.defaults.behavior = named end
						end
					end
				end
			end
		end
	end

	local F = NPCs.Fields()
	local placeFolder = ServerStorage:FindFirstChild(F.FOLDER)
	if placeFolder then
		for _, cfg in ipairs(placeFolder:GetChildren()) do
			if cfg:IsA("Configuration") then kind(cfg.Name) end
		end
	end
	for _, pack in ipairs(Packs.List()) do
		local folder = pack:FindFirstChild(F.PACK_FOLDER)
		if folder then
			for _, cfg in ipairs(folder:GetChildren()) do
				if cfg:IsA("Configuration") then
					local k = kind(cfg.Name)
					if not k.pack then k.pack = pack end
				end
			end
		end
	end
	for _, spawner in ipairs(CollectionService:GetTagged("NPCSpawner")) do
		local name = spawner:GetAttribute("Kind")
		if type(name) == "string" and string.match(name, "%S") then
			-- A spawner's Kind can be typed short ("sold"): the kind it means.
			local key = string.lower(name)
			local match = byKey[key]
			if not match then
				for _, k in ipairs(list) do
					if string.sub(k.key, 1, string.len(key)) == key then match = k break end
				end
			end
			table.insert((match or kind(name)).spawners, spawner)
		end
	end

	table.sort(list, function(a, b) return a.key < b.key end)
	scanCache, scannedAt = list, os.clock()
	return list
end

function NPCs.Invalidate()
	scanCache = nil
	cache = nil
end

--=====================================================================
-- SETTINGS
--=====================================================================

local function findIn(folder, key)
	if not folder then return nil end
	for _, child in ipairs(folder:GetChildren()) do
		if child:IsA("Configuration") and string.lower(child.Name) == key then return child end
	end
	return nil
end

-- The kind's settings, where they are ("this place" or the pack's name),
-- and a pack's that the place's own overrides.
function NPCs.Settings(k)
	local F = NPCs.Fields()
	local own = findIn(ServerStorage:FindFirstChild(F.FOLDER), k.key)
	local packCfg = nil
	if k.pack then packCfg = findIn(k.pack:FindFirstChild(F.PACK_FOLDER), k.key) end
	if own then return own, "this place (ServerStorage." .. F.FOLDER .. ")", packCfg end
	if packCfg then return packCfg, k.pack.Name .. "." .. F.PACK_FOLDER, nil end
	return nil, nil, nil
end

-- Where new settings for it go: its pack's NPCs folder, else the place's.
local function homeFor(k)
	local F = NPCs.Fields()
	local parent, name
	if k.pack then
		parent, name = k.pack, F.PACK_FOLDER
	else
		parent, name = ServerStorage, F.FOLDER
	end
	local folder = parent:FindFirstChild(name)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = parent
	end
	return folder
end

-- One setting: value nil clears it. Makes the Configuration the first time.
function NPCs.Set(k, attr, value)
	return History.Record(("NPC %s %s"):format(k.name, attr), function()
		local cfg = NPCs.Settings(k)
		if not cfg then
			if value == nil then return end
			cfg = Instance.new("Configuration")
			cfg.Name = k.name
			cfg.Parent = homeFor(k)
		end
		cfg:SetAttribute(attr, value)
	end)
end

-- Every setting cleared: the kind as its pack made it.
function NPCs.Reset(k)
	local cfg = NPCs.Settings(k)
	if not cfg then return true end
	return History.Record("Reset NPC " .. k.name, function()
		for attr in pairs(cfg:GetAttributes()) do cfg:SetAttribute(attr, nil) end
	end)
end

--=====================================================================
-- ITS OWN MIND (a behaviour module: docs/NPC.md, Behaviours)
--=====================================================================

local BEHAVIORS = "Behaviors"          -- a pack's folder of them
local PLACE_BEHAVIORS = "NPCBehaviors" -- ServerStorage.<this>: the place's own

local function moduleIn(folder, lower)
	if not folder then return nil end
	for _, child in ipairs(folder:GetChildren()) do
		if child:IsA("ModuleScript") and string.lower(child.Name) == lower then return child end
	end
	return nil
end

-- The behaviour the kind runs: the one its settings or code name, else its
-- namesake -- in its pack, any pack, or the place's own. nil: the engine's
-- own mind. The name it looks for, as a second value.
function NPCs.BehaviorOf(k)
	local cfg = NPCs.Settings(k)
	local named = cfg and cfg:GetAttribute("Behavior")
	if not (type(named) == "string" and string.match(named, "%S")) then named = k.defaults.behavior end
	if not (type(named) == "string" and string.match(named, "%S")) then named = k.name end
	local lower = string.lower(named)
	local found = k.pack and moduleIn(k.pack:FindFirstChild(BEHAVIORS), lower)
	if not found then
		for _, pack in ipairs(Packs.List()) do
			found = moduleIn(pack:FindFirstChild(BEHAVIORS), lower)
			if found then break end
		end
	end
	found = found or moduleIn(ServerStorage:FindFirstChild(PLACE_BEHAVIORS), lower)
	return found, named
end

-- A new behaviour for it, from the template, named after it: in its pack's
-- Behaviors folder (it travels with the pack), else the place's own.
-- Returns the module.
function NPCs.AddBehavior(k)
	local existing = NPCs.BehaviorOf(k)
	if existing then return existing end
	local Templates = require(script.Parent.Templates)
	local made = nil
	local ok, err = History.Record("Add behaviour for " .. k.name, function()
		local parent, name = ServerStorage, PLACE_BEHAVIORS
		if k.pack then parent, name = k.pack, BEHAVIORS end
		local folder = parent:FindFirstChild(name)
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = name
			folder.Parent = parent
		end
		made = Instance.new("ModuleScript")
		made.Name = k.name
		made.Source = Templates.NPCBehavior(k.name, k.name)
		made.Parent = folder
	end)
	if not ok then return nil, err end
	return made
end

-- Its settings to a file: for a pack in the repo, saved into the pack's
-- NPCs folder (src/ServerStorage/Packs/<Pack>/NPCs/<kind>.rbxmx).
function NPCs.Export(k)
	local cfg = NPCs.Settings(k)
	if not cfg then return false, "nothing set yet" end
	if not plugin then return false, "the plugin is not ready" end
	local before = Selection:Get()
	Selection:Set({ cfg })
	local ok, saved = pcall(function() return plugin:PromptSaveSelection(k.name) end)
	Selection:Set(before)
	if not ok then return false, tostring(saved) end
	if not saved then return false, "export cancelled" end
	return true
end

--=====================================================================
-- LOOKS
--=====================================================================

local PREVIEW_ATTR = "GlacierNPCPreview"

local function previewsOf(key)
	local out = {}
	for _, child in ipairs(workspace:GetChildren()) do
		local of = child:GetAttribute(PREVIEW_ATTR)
		if of ~= nil and (key == nil or of == key) then table.insert(out, child) end
	end
	return out
end

function NPCs.ClearPreviews()
	for _, model in ipairs(previewsOf(nil)) do model:Destroy() end
end

function NPCs.HasPreviews()
	return #previewsOf(nil) > 0
end

-- A body in front of the camera wearing the kind's look, as an NPC would
-- (ReplicatedStorage.GlacierModules.NPCLook): one of each list at random, so Preview again
-- for another. Not saved with the place. Yields on the web.
function NPCs.Preview(k)
	local Look = requireCopy("NPCLook")
	if type(Look) ~= "table" then return false, "ReplicatedStorage.GlacierModules.NPCLook is missing" end
	local cfg = NPCs.Settings(k)
	local look = Look.FromAttributes(cfg and cfg:GetAttributes() or {}, nil) or {}

	local desc = nil
	local userId = tonumber(Look.Pick(look.avatar))
	if userId then
		local ok, d = pcall(function() return Players:GetHumanoidDescriptionFromUserId(userId) end)
		if not ok then return false, ("no avatar for user %d: %s"):format(userId, tostring(d)) end
		desc = d
	end
	desc = desc or Instance.new("HumanoidDescription")
	local okApply, why = pcall(Look.Apply, look, desc)
	if not okApply then return false, tostring(why) end

	local ok, rig = pcall(function()
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R6)
	end)
	if not ok or not rig then return false, "could not build it: " .. tostring(rig) end

	for _, old in ipairs(previewsOf(k.key)) do old:Destroy() end
	rig.Name = "Preview: " .. k.name
	rig:SetAttribute(PREVIEW_ATTR, k.key)
	rig.Archivable = false
	local animate = rig:FindFirstChild("Animate")
	if animate then animate:Destroy() end
	local root = rig:FindFirstChild("HumanoidRootPart")
	if root then root.Anchored = true end
	local hum = rig:FindFirstChildOfClass("Humanoid")
	if hum then
		local name = cfg and cfg:GetAttribute("DisplayName")
		if type(name) ~= "string" or name == "" then name = k.defaults.displayName or k.name end
		hum.DisplayName = name
	end
	-- Ten studs ahead of the camera, standing on whatever is under that spot,
	-- facing you.
	local cam = workspace.CurrentCamera
	local at = cam and cam.CFrame or CFrame.new()
	local ahead = Vector3.new(at.LookVector.X, 0, at.LookVector.Z)
	if ahead.Magnitude < 0.01 then ahead = Vector3.new(0, 0, -1) end
	local spot = at.Position + ahead.Unit * 10
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = previewsOf(nil)
	local ground = workspace:Raycast(spot, Vector3.new(0, -500, 0), params)
	local feet = spot
	if ground then feet = ground.Position end
	local hipToRoot = 3   -- an R6 body: its root this far over its feet
	local base = Vector3.new(feet.X, feet.Y + hipToRoot, feet.Z)
	rig:PivotTo(CFrame.lookAt(base, Vector3.new(at.Position.X, base.Y, at.Position.Z)))
	rig.Parent = workspace
	return true
end

local function idOf(value)
	local n = tonumber(value)
	if n and n > 0 then return tostring(n) end
	return nil
end

local function hexOf(c)
	return string.format("#%02x%02x%02x", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end

-- The look of a character in the selection (a rig you dressed, or one
-- loaded from the catalog) into the kind's settings: what it wears from the
-- catalog, and its skin. Clothes put on by hand (a Shirt with a template
-- image, not a catalog id) cannot be read back -- said so.
function NPCs.TakeLook(k, selected)
	local model = nil
	for _, inst in ipairs(selected or {}) do
		local m = inst
		if not m:IsA("Model") then m = inst:FindFirstAncestorOfClass("Model") end
		while m and not m:FindFirstChildOfClass("Humanoid") do m = m:FindFirstAncestorOfClass("Model") end
		if m then
			model = m
			break
		end
	end
	if not model then return false, "select a character (a Model with a Humanoid)" end
	local hum = model:FindFirstChildOfClass("Humanoid")
	local ok, desc = pcall(function() return hum:GetAppliedDescription() end)
	if not ok or not desc then return false, "could not read what it wears: " .. tostring(desc) end

	local values = {}
	values.Shirt = idOf(desc.Shirt)
	values.Pants = idOf(desc.Pants)
	values.TShirt = idOf(desc.GraphicTShirt)
	values.Face = idOf(desc.Face)
	local hair = {}
	for id in string.gmatch(desc.HairAccessory or "", "%d+") do table.insert(hair, id) end
	if #hair > 0 then values.Hair = hair[1] end
	local accessories = {}
	for _, field in ipairs({ "HatAccessory", "FaceAccessory", "NeckAccessory", "ShouldersAccessory",
		"FrontAccessory", "BackAccessory", "WaistAccessory" }) do
		for id in string.gmatch(desc[field] or "", "%d+") do table.insert(accessories, id) end
	end
	for i = 2, #hair do table.insert(accessories, hair[i]) end
	if #accessories > 0 then values.Accessories = table.concat(accessories, ", ") end
	local colors = model:FindFirstChildOfClass("BodyColors")
	if colors then
		values.SkinColor = hexOf(colors.HeadColor3)
	else
		values.SkinColor = hexOf(desc.HeadColor)
	end

	local notes = {}
	if not values.Shirt and model:FindFirstChildOfClass("Shirt") then table.insert(notes, "shirt") end
	if not values.Pants and model:FindFirstChildOfClass("Pants") then table.insert(notes, "pants") end

	local okSet, err = History.Record("NPC " .. k.name .. " look from selection", function()
		local cfg = NPCs.Settings(k)
		if not cfg then
			cfg = Instance.new("Configuration")
			cfg.Name = k.name
			cfg.Parent = homeFor(k)
		end
		for _, attr in ipairs({ "Shirt", "Pants", "TShirt", "Face", "Hair", "Accessories", "SkinColor" }) do
			cfg:SetAttribute(attr, values[attr])
		end
	end)
	if not okSet then return false, err end
	if #notes > 0 then
		return true, nil, ("Took its look -- but its %s were put on by hand, not from the catalog: paste their catalog ids")
			:format(table.concat(notes, " and "))
	end
	return true, nil, "Took the look of " .. model.Name
end

return NPCs
