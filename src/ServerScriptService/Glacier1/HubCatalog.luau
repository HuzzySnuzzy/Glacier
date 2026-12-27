-- ModuleScript: HubCatalog
-- Parent: Glacier1
--
-- WHAT CAN BE PLAYED, for the hub's menus and its matches: read from the
-- packs in ServerStorage.Packs, installed or not -- the hub installs none
-- of them, it only has to know them.
--
-- A pack puts game modes on the menu with `Hub` in its PackInfo:
--
--   Hub = {
--       Game = "mp",            -- "mp" (MULTIPLAYER) or "zm" (ZOMBIES)
--       Modes = {
--           { Mode = "TeamDeathmatch",   -- its module in Gamemodes
--             Name = "Team Deathmatch", Desc = "...",
--             Max = 12, Min = 2,          -- players
--             Needs = { "spawn_CT", "spawn_T" },  -- tags a map must have;
--                                       -- a list inside it: any of those
--             Official = true,          -- official servers play it
--             Alone = true,             -- everyone for themselves: a party is not
--                                       -- sent to it by QUICK PLAY
--             Rules = { { Key = "sv_mp_score", Label = "Score limit",
--                 Desc = "...", Choices = { 50, 75 }, Names = nil } } },
--                 (Names: a name for every choice, in their order; or for some
--                 of them, by the choice itself: { [0] = "None" })
--       },
--   }
--
-- MAPS: every pack's, and those already in ReplicatedStorage.Maps. One
-- suits a mode when it has the tags the mode needs. Its attributes:
-- MapImage and MapTopDown (pictures), DisplayName, and HubOfficial = false
-- to keep it out of official matches (custom games still list it).
--
-- PACKS a custom game can have on: MULTIPLAYER, any there is. ZOMBIES only
-- those that add to a game rather than being one -- maps, guns, camos --
-- so one with Systems or Gamemodes of its own is not offered there; AddOn
-- in its PackInfo (true or false) says otherwise.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local HubLogic = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("HubLogic"))
local OnlyFor = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("OnlyFor"))
local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local HubRole = require(script.Parent:WaitForChild("HubRole"))
local Registry = require(script.Parent:WaitForChild("Registry"))

local HubCatalog = {}

HubCatalog.GAMES = { "mp", "zm" }

local function isMap(inst)
	return inst:IsA("Folder") or inst:IsA("Model")
end

-- Every tag on a map or anything in it: { [tag] = true }. Once a map.
local tagsOf = setmetatable({}, { __mode = "k" })
local function mapTags(map)
	local out = tagsOf[map]
	if out then return out end
	out = {}
	for _, tag in ipairs(CollectionService:GetTags(map)) do out[tag] = true end
	for _, d in ipairs(map:GetDescendants()) do
		for _, tag in ipairs(CollectionService:GetTags(d)) do out[tag] = true end
	end
	tagsOf[map] = out
	return out
end

local function picture(map, attribute)
	local id = map:GetAttribute(attribute)
	if id == nil or id == "" or id == 0 then return nil end
	id = tostring(id)
	return string.match(id, "^%d+$") and "rbxassetid://" .. id or id
end

-- "MP_Harbor" -> "Harbor", unless it has a DisplayName.
local function mapLabel(map)
	local name = map:GetAttribute("DisplayName")
	if type(name) == "string" and name ~= "" then return name end
	return (string.gsub(string.gsub(map.Name, "^%u%u_", ""), "^Zombies_", ""):gsub("_", " "))
end
HubCatalog.MapLabel = mapLabel

-- A rule's names as a list in its choices' order ("" for one without), which
-- is what gets to a client in one piece.
local function namesOf(r)
	if type(r.Names) ~= "table" then return nil end
	local whole, out = #r.Names >= #r.Choices, {}
	for i, choice in ipairs(r.Choices) do
		local name = r.Names[whole and i or choice]
		out[i] = name ~= nil and tostring(name) or ""
	end
	return out
end

local function cleanMode(raw, packName)
	if type(raw) ~= "table" or type(raw.Mode) ~= "string" then return nil end
	local rules = {}
	for _, r in ipairs(type(raw.Rules) == "table" and raw.Rules or {}) do
		if type(r) == "table" and type(r.Key) == "string" and type(r.Choices) == "table" then
			table.insert(rules, {
				key = r.Key, label = tostring(r.Label or r.Key), desc = tostring(r.Desc or ""),
				choices = r.Choices, names = namesOf(r), fmt = r.Fmt,
				default = r.Default == nil and Config.GetDefault(r.Key) or r.Default,
			})
		end
	end
	return {
		name = raw.Mode, label = tostring(raw.Name or raw.Mode), desc = tostring(raw.Desc or ""), pack = packName,
		max = math.clamp(math.floor(tonumber(raw.Max) or 12), 1, 100), min = math.clamp(math.floor(tonumber(raw.Min) or 1), 1, 100),
		needs = type(raw.Needs) == "table" and raw.Needs or {}, official = raw.Official ~= false, alone = raw.Alone == true or nil, rules = rules,
	}
end

-- Everything, worked out again each time (packs come in, maps are added);
-- the slow part, each map's tags, once.
function HubCatalog.Read()
	local installed, mapPack = {}, {}
	for _, p in ipairs(Registry.Packs and Registry.Packs.Installed or {}) do
		installed[string.lower(p.name)] = true
		for _, name in ipairs(p.maps or {}) do
			mapPack[typeof(name) == "Instance" and name.Name or tostring(name)] = p.name
		end
	end

	local out = {}
	for _, id in ipairs(HubCatalog.GAMES) do out[id] = { modes = {}, maps = {}, packs = {} } end
	local maps, packs = {}, {}
	local gameOfPack = {}   -- [pack] = "mp", "zm", or false
	local packsFolder = ServerStorage:FindFirstChild("Packs")
	for _, root in ipairs(packsFolder and packsFolder:GetChildren() or {}) do
		if root:IsA("Folder") or root:IsA("Model") then
			local info = HubRole.PackInfo(root)
			local name = tostring(info.Name or root.Name)
			local hub = type(info.Hub) == "table" and info.Hub or nil
			local gameOf = hub and out[hub.Game] and hub.Game or nil
			gameOfPack[name] = gameOf or false
			if gameOf then
				for _, raw in ipairs(type(hub.Modes) == "table" and hub.Modes or {}) do
					local mode = cleanMode(raw, name)
					if mode then table.insert(out[gameOf].modes, mode) end
				end
			end
			local mapsIn = root:FindFirstChild("Maps")
			local count = 0
			for _, map in ipairs(mapsIn and mapsIn:GetChildren() or {}) do
				if isMap(map) then
					count += 1
					table.insert(maps, { inst = map, pack = name })
				end
			end
			for _, n in pairs(mapPack) do
				if n == name then count += 1 end
			end
			local addOn = info.AddOn
			if type(addOn) ~= "boolean" then
				addOn = root:FindFirstChild("Systems") == nil and root:FindFirstChild("Gamemodes") == nil
			end
			table.insert(packs, {
				name = name, desc = tostring(info.Desc or ""), version = info.Version and tostring(info.Version) or nil,
				author = info.Author and tostring(info.Author) or nil, maps = count,
				on = installed[string.lower(name)] == true or nil, addOn = addOn, game = gameOf,
			})
		end
	end
	local mapsFolder = ReplicatedStorage:FindFirstChild("Maps")
	for _, map in ipairs(mapsFolder and mapsFolder:GetChildren() or {}) do
		if isMap(map) then table.insert(maps, { inst = map, pack = mapPack[map.Name], here = true }) end
	end

	for _, id in ipairs(HubCatalog.GAMES) do
		local game_ = out[id]
		local seen = {}
		for _, m in ipairs(maps) do
			local fits, any = {}, false
			local tags = mapTags(m.inst)
			for _, mode in ipairs(game_.modes) do
				if HubLogic.Fits(mode.needs, tags) then fits[mode.name], any = true, true end
			end
			if any and not seen[m.inst.Name] then
				seen[m.inst.Name] = true
				table.insert(game_.maps, {
					name = m.inst.Name, label = mapLabel(m.inst), pack = m.pack, fits = fits,
					image = picture(m.inst, "MapImage"), top = picture(m.inst, "MapTopDown"),
					-- Official matches keep to this game's own maps and the
					-- place's, not some other pack's, and to those for everyone.
					official = (m.pack == nil or gameOfPack[m.pack] == id) and m.inst:GetAttribute("HubOfficial") ~= false
						and OnlyFor.Ids(OnlyFor.Of(m.inst)) == nil or nil,
					only = OnlyFor.Of(m.inst),
				})
			end
		end
		table.sort(game_.maps, function(a, b) return a.label < b.label end)
		for _, p in ipairs(packs) do
			-- Not the game itself, nor what is on anyway.
			if p.game ~= id and (id == "mp" or p.addOn) then table.insert(game_.packs, p) end
		end
		table.sort(game_.packs, function(a, b) return a.name < b.name end)
	end
	return out
end

-- The same, as `plr` may see it.
function HubCatalog.For(plr)
	local out = HubCatalog.Read()
	for _, game_ in pairs(out) do
		for i = #game_.maps, 1, -1 do
			local map = game_.maps[i]
			if not OnlyFor.Allows(plr, { onlyFor = map.only }) then
				table.remove(game_.maps, i)
			else
				map.only = nil
			end
		end
	end
	return out
end

-- The maps an official match of `mode` can be on.
function HubCatalog.OfficialMaps(catalog, gameId)
	local out = {}
	for _, map in ipairs(catalog[gameId] and catalog[gameId].maps or {}) do
		if map.official then table.insert(out, map) end
	end
	return out
end

return HubCatalog
