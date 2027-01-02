-- ModuleScript: HubCatalog
-- Parent: Glacier1
--
-- WHAT CAN BE PLAYED, for the hub's menus and its matches: read from the
-- packs in ServerStorage.Packs, installed or not -- the hub installs none
-- of them, it only has to know them.
--
-- A pack puts a game on the main menu with `Hub` in its PackInfo, or modes in a
-- game that another pack has there:
--
--   Hub = {
--       Game = "mygame",        -- its name in here: letters, figures and _
--       Title = "MY GAME",      -- its line on the main menu, and its page's title
--       Desc = "...",           -- under that line (else: its modes)
--       Order = 30,             -- where in the list (50; Multiplayer 10, Zombies 20)
--       Look = "glacier",       -- the picture behind its page: "glacier" or "zombies"
--       Accent = Color3,        -- its colour (else the picture's own)
--       Find = "mode",          -- FIND A MATCH: "mode" picks one of its modes, "map" one
--                               -- of its maps, "now" goes straight in
--       Class = "mp",           -- it is played with the engine's classes: "mp", or
--                               -- "zombies" (a pistol to start with). Left out: none
--       Career = true,          -- the store and the barracks are on its page (false: not)
--       Cards = false,          -- it has the cards (Glacier's Cards)
--       Versus = false,         -- players against players: each death counts in a K/D
--       Packs = "addons",       -- what a custom game can have on: "any" pack there is, or
--                               -- those that add to a game rather than being one
--       FindDesc, CustomDesc, ClassDesc, PacksDesc = "...",    -- under those lines
--       Tips = { "..." },       -- on the loading screen on the way to it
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
-- PACKS a custom game can have on, with Packs = "addons": those that add to a
-- game rather than being one -- maps, guns, camos -- so one with a Hub, Systems or
-- Gamemodes of its own is not offered; AddOn in its PackInfo (true or false)
-- says otherwise.
--
-- A PACK OF GAMES (GlacierModules.PackTree: Games in it) puts each of them on the menu,
-- as if each were a pack by itself. Maps at its own top are all its games', official
-- matches' too.
--
-- With the same Game in two packs, the first (by its folder's name) that has a
-- Title says what it is; the modes of both are in it.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HubLogic = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("HubLogic"))
local OnlyFor = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("OnlyFor"))
local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Version = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Version"))
local PackTree = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("PackTree"))
local HubRole = require(script.Parent:WaitForChild("HubRole"))
local Registry = require(script.Parent:WaitForChild("Registry"))

local HubCatalog = {}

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

local function words(v, most)
	return type(v) == "string" and v ~= "" and string.sub(v, 1, most or 200) or nil
end

-- A game's name in here: what goes in the lists of servers, so nothing but plain
-- letters. Nil for one that will not do.
local function gameName(hub)
	local id = type(hub) == "table" and hub.Game or nil
	return type(id) == "string" and #id <= 24 and string.match(id, "^[%w_]+$") or nil
end

local FINDS = { mode = true, map = true, now = true }
local SETS = { mp = true, zombies = true }

-- What a pack says of its game, as the menu has it.
local function describe(id, hub)
	local tips = {}
	for _, t in ipairs(type(hub.Tips) == "table" and hub.Tips or {}) do
		if words(t) and #tips < 20 then table.insert(tips, words(t)) end
	end
	return {
		id = id, title = words(hub.Title, 40) or string.upper((string.gsub(id, "_", " "))), desc = words(hub.Desc),
		order = tonumber(hub.Order) or 50, look = hub.Look == "zombies" and "zombies" or "glacier",
		accent = typeof(hub.Accent) == "Color3" and hub.Accent or nil, find = FINDS[hub.Find] and hub.Find or "mode",
		class = SETS[hub.Class] and hub.Class or nil, career = hub.Career ~= false, cards = hub.Cards == true or nil,
		versus = hub.Versus == true or nil, any = hub.Packs == "any" or nil, tips = tips,
		findDesc = words(hub.FindDesc), customDesc = words(hub.CustomDesc), classDesc = words(hub.ClassDesc), packsDesc = words(hub.PacksDesc),
		modes = {}, maps = {}, packs = {}, named = words(hub.Title) ~= nil,
	}
end

-- EVERY PACK THERE IS: those of the place, on or off, by name; then those that came
-- from Roblox (PackList).
local function eachPack()
	local list, seen = {}, {}
	for _, root in ipairs(HubRole.Packs()) do
		local info = HubRole.PackInfo(root)
		local name = tostring(info.Name or root.Name)
		local outer = PackTree.Within(root)
		seen[string.lower(name)] = true
		table.insert(list, { root = root, info = info, name = name, several = #PackTree.Games(root) > 0,
			within = outer and tostring(HubRole.PackInfo(outer).Name or outer.Name) or nil })
	end
	table.sort(list, function(a, b) return a.name < b.name end)
	for _, p in ipairs(Registry.Packs and Registry.Packs.Installed or {}) do
		if type(p.info) == "table" and not seen[string.lower(p.name)] then
			seen[string.lower(p.name)] = true
			table.insert(list, { info = p.info, name = p.name, whole = (p.systems and #p.systems > 0) or (p.gamemodes and #p.gamemodes > 0) or false })
		end
	end
	return list
end

-- Whether there is such a game.
function HubCatalog.Has(id)
	if type(id) ~= "string" then return false end
	for _, p in ipairs(eachPack()) do
		if gameName(p.info.Hub) == id then return true end
	end
	return false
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
	local maps, packs = {}, {}
	local gamesOf = {}   -- [pack] = { [the game it is] = true }, every one of a pack of games
	for _, p in ipairs(eachPack()) do
		local root, info, name = p.root, p.info, p.name
		local hub = not p.several and info.Hub or nil
		local gameOf = gameName(hub)
		if gameOf then
			gamesOf[name] = gamesOf[name] or {}
			gamesOf[name][gameOf] = true
			if p.within then
				gamesOf[p.within] = gamesOf[p.within] or {}
				gamesOf[p.within][gameOf] = true
			end
		end
		-- (One that needs another Glacier: on the menu, saying so, and nothing of it to play.)
		local suits, short = Version.Suits(info.Glacier)
		if gameOf then
			local was = out[gameOf]
			if not was or (not was.named and words(hub.Title)) then
				out[gameOf] = describe(gameOf, hub)
				if was then out[gameOf].modes = was.modes end
			end
			if not suits then out[gameOf].blocked = name .. ": " .. short end
			for _, raw in ipairs(suits and type(hub.Modes) == "table" and hub.Modes or {}) do
				local mode = cleanMode(raw, name)
				if mode then table.insert(out[gameOf].modes, mode) end
			end
		end
		local mapsIn = suits and root and root:FindFirstChild("Maps")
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
			if root then
				addOn = not gameOf and root:FindFirstChild("Systems") == nil and root:FindFirstChild("Gamemodes") == nil
			else
				addOn = not gameOf and not p.whole
			end
		end
		if suits and not p.several then table.insert(packs, {
			name = name, desc = tostring(info.Desc or ""), version = info.Version and tostring(info.Version) or nil,
			author = info.Author and tostring(info.Author) or nil, maps = count,
			on = installed[string.lower(name)] == true or nil, addOn = addOn, game = gameOf,
		}) end
	end
	local mapsFolder = ReplicatedStorage:FindFirstChild("Maps")
	for _, map in ipairs(mapsFolder and mapsFolder:GetChildren() or {}) do
		if isMap(map) then table.insert(maps, { inst = map, pack = mapPack[map.Name], here = true }) end
	end

	for id, game_ in pairs(out) do
		game_.named = nil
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
					official = (m.pack == nil or (gamesOf[m.pack] or {})[id] == true) and m.inst:GetAttribute("HubOfficial") ~= false
						and OnlyFor.Ids(OnlyFor.Of(m.inst)) == nil or nil,
					only = OnlyFor.Of(m.inst),
				})
			end
		end
		table.sort(game_.maps, function(a, b) return a.label < b.label end)
		for _, p in ipairs(packs) do
			-- Not the game itself, nor what is on anyway.
			if p.game ~= id and (game_.any or p.addOn) then table.insert(game_.packs, p) end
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
