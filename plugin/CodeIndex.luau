-- ModuleScript: CodeIndex
--
-- WHAT THE ENGINE IN THIS PLACE OFFERS CODE, read from its own source rather
-- than kept as a list here -- so the Code tab, the script editor's
-- autocomplete and the code check are right about whichever version of
-- Glacier is in the place, and about every pack in it:
--
--   Glacier.*   the facade's functions and values (ReplicatedStorage.Glacier),
--               each with the comment above it, and whether it is server or
--               client only; its modules (Glacier.Power, Glacier.GameClock)
--   signals     what Glacier.On can listen to, and what each passes
--   cvars       ReplicatedStorage.GlacierModules.Config's, and every pack's Config.Define
--   sounds      ReplicatedStorage.GlacierModules.SoundKeys' keys (and each floor's steps),
--               and every pack's Sounds module -- whose they are, and what
--               the install would refuse (soundProblems)
--   tags        the engine's MapTags and every pack's, with attributes
--   regions     RegionFields' attributes
--   hooks       what a Behavior, a Trigger's Behavior and a pack System can
--               define, and what ctx carries into each
--   items       every item and weapon module in the packs; NPC kinds; the
--               power grids the map names
--
-- Read as text: nothing here is required. An engine module required from a
-- plugin would start running in edit mode.
--
-- Lua 5.1 subset, as the rest of the plugin (luac -p checks it).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local CollectionService = game:GetService("CollectionService")

local Registry = require(script.Parent.Registry)

local CodeIndex = {}

local CACHE_SECONDS = 5
local cache, cachedAt = nil, 0

--=====================================================================
-- TEXT
--=====================================================================

local function sourceOf(inst)
	if not (inst and inst:IsA("LuaSourceContainer")) then return nil end
	local ok, text = pcall(function() return inst.Source end)
	if ok and type(text) == "string" then return text end
	return nil
end
CodeIndex.SourceOf = sourceOf

local function splitLines(text)
	local out = {}
	for line in (text .. "\n"):gmatch("(.-)\r?\n") do table.insert(out, line) end
	return out
end
CodeIndex.Lines = splitLines

local function trim(s)
	s = s:gsub("^%s+", "")
	s = s:gsub("%s+$", "")
	return s
end

-- The comment a definition sits under: up past blank lines, one-line
-- functions beside it, and a helper's `local function` block; then the
-- comment's first paragraph.
local function docAbove(ls, i)
	local j = i - 1
	local guard = 0
	while j >= 1 and guard < 120 do
		guard = guard + 1
		local l = ls[j]
		if l:match("^%s*$") or l:match("^function [%w_%.:]+%(.-%).-end%s*$") then
			j = j - 1
		elseif l:match("^end") then
			-- A block above: a helper, or another facade function in the
			-- same group. A function with a comment of its own above it is
			-- not in this one's group, and that comment is not this one's.
			local k = j - 1
			while k >= 1 and not ls[k]:match("^local function") and not ls[k]:match("^function") do k = k - 1 end
			if k < 1 then return "" end
			if ls[k]:match("^function") then
				local above = k - 1
				while above >= 1 and ls[above]:match("^%s*$") do above = above - 1 end
				if above >= 1 and ls[above]:match("^%s*%-%-") then return "" end
			end
			j = k - 1
		else
			break
		end
	end
	local doc = {}
	while j >= 1 and ls[j]:match("^%s*%-%-") and not ls[j]:match("^%s*%-%-%-%-") do
		table.insert(doc, 1, (ls[j]:gsub("^%s*%-%-%s?", "")))
		j = j - 1
	end
	local para = {}
	for _, d in ipairs(doc) do
		if d:match("^%s*$") then
			if #para > 0 then break end
		else
			table.insert(para, trim(d))
		end
	end
	return table.concat(para, " ")
end

--=====================================================================
-- THE FACADE
--=====================================================================

local function readFacade(index)
	local text = sourceOf(ReplicatedStorage:FindFirstChild("Glacier"))
	if not text then return end
	index.engine = true
	local ls = splitLines(text)

	-- Local helpers that refuse the wrong side: a facade function calling
	-- one is that side's only.
	local helperSide = {}
	local i = 1
	while i <= #ls do
		local name = ls[i]:match("^local function ([%w_]+)%(")
		if name then
			local j = i
			local side = nil
			while j <= #ls do
				if ls[j]:match("requireServer%(") and name ~= "requireServer" then side = "server" end
				if ls[j]:match("requireClient%(") and name ~= "requireClient" then side = "client" end
				if j > i and ls[j]:match("^end") then break end
				j = j + 1
			end
			helperSide[name] = side
			i = j + 1
		else
			i = i + 1
		end
	end

	local function sideOf(body)
		if body:match("requireServer%(") then return "server" end
		if body:match("requireClient%(") then return "client" end
		for helper, side in pairs(helperSide) do
			if side and body:match("[^%w_%.]" .. helper .. "%(") then return side end
		end
		return nil
	end

	for n, l in ipairs(ls) do
		local name, params = l:match("^function Glacier%.([%w_]+)%(([^)]*)%)")
		if name then
			local body = { l }
			if not l:match("end%s*$") then
				local j = n + 1
				while j <= #ls and not ls[j]:match("^end") do
					table.insert(body, ls[j])
					j = j + 1
				end
			end
			index.members[name] = {
				name = name, kind = "function", params = trim(params),
				doc = docAbove(ls, n), side = sideOf(" " .. table.concat(body, "\n")), line = n,
			}
		else
			local value = l:match("^Glacier%.([%w_]+)%s*=")
			if value and not index.members[value] then
				index.members[value] = { name = value, kind = "value", doc = docAbove(ls, n), line = n }
			end
		end
	end

	-- MODULES and SIGNALS: the entries of two tables.
	local inTable = nil
	local pending = {}
	for n, l in ipairs(ls) do
		if l:match("^local MODULES%s*=%s*{") then
			inTable = "modules"
			pending = {}
		elseif l:match("^local SIGNALS%s*=%s*{") then
			inTable = "signals"
			pending = {}
		elseif inTable and l:match("^}") then
			inTable = nil
		elseif inTable then
			local comment = l:match("^\t%-%-%s?(.*)$")
			local name, vm = l:match("^\t([%w_]+)%s*=%s*{%s*vm%s*=%s*\"(%w+)\"")
			if comment then
				table.insert(pending, trim(comment))
			elseif name then
				local tail = l:match("%-%-%s*(.-)%s*$")
				local doc = table.concat(pending, " ")
				if doc == "" and tail then doc = tail end
				if inTable == "modules" then
					if not index.members[name] then
						index.members[name] = { name = name, kind = "module", doc = doc, side = vm ~= "both" and vm or nil, line = n }
					end
				else
					index.signals[name] = { name = name, doc = doc, side = vm, line = n }
				end
				pending = {}
			elseif not l:match("^\t\t") and not l:match("^\tend") then
				pending = {}
			end
		end
	end
	-- What PlayerKilled passes is not commented in the table.
	if index.signals.PlayerKilled and index.signals.PlayerKilled.doc == "" then
		index.signals.PlayerKilled.doc = "(victim, attacker, hitGroup, isBot): a player, NPC or dummy died."
	end
	if index.signals.PlayerSpawned and index.signals.PlayerSpawned.doc == "" then
		index.signals.PlayerSpawned.doc = "(player): a player spawned."
	end
	if index.signals.PlayerJoined and index.signals.PlayerJoined.doc == "" then
		index.signals.PlayerJoined.doc = "(player): a player joined."
	end
end

--=====================================================================
-- CONFIG, SOUNDS, REGIONS
--=====================================================================

local function readConfig(index)
	local text = sourceOf((ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):FindFirstChild("Config"))
	if not text then return end
	local ls = splitLines(text)
	for n, l in ipairs(ls) do
		local name = l:match("^Define%(\"([%w_]+)\"")
		if name then
			local flags = l:match("FCVAR%.([%u_%s%+%.FCVAR]+)%)") or "CLIENT"
			flags = trim((flags:gsub("FCVAR%.", "")))
			local default = l:match("^Define%(\"[%w_]+\",%s*(.-),%s*FCVAR") or l:match("^Define%(\"[%w_]+\",%s*(.-)%)") or ""
			local comment = l:match("%)%s*%-%-%s*(.-)%s*$") or ""
			if comment == "" then comment = docAbove(ls, n) end
			index.cvars[name] = { name = name, default = trim(default), flags = flags, doc = comment, line = n }
		end
	end
	-- Config's own functions and tables, from its source.
	for _, l in ipairs(ls) do
		local member = l:match("^function Config%.([%w_]+)") or l:match("^Config%.([%w_]+)%s*=")
		if member then index.configMembers[member] = true end
	end
	for _, member in ipairs({ "Values", "Defaults", "Flags", "FCVAR" }) do
		index.configMembers[member] = true
	end
end

local function readSounds(index)
	local text = sourceOf((ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):FindFirstChild("SoundKeys"))
	if not text then return end
	local ls = splitLines(text)
	local inSteps = false
	for _, l in ipairs(ls) do
		if l:match("MaterialSteps%s*=%s*{") then inSteps = true end
		if inSteps and l:match("^}") then inSteps = false end
		local key = l:match("^%s+([%w_]+)%s*=%s*{%s*ids")
		if key then
			index.sounds[key] = { name = key, doc = l:match("%-%-%s*(.-)%s*$") or "", from = "engine" }
		end
		local mat = inSteps and l:match("^%s+([%w_]+)%s*=%s*{%s*id")
		if mat then
			index.sounds["step_" .. mat] = { name = "step_" .. mat, doc = "Walking on " .. mat .. ".", from = "engine" }
			index.sounds["step_" .. mat .. "_sprint"] = { name = "step_" .. mat .. "_sprint", doc = "Sprinting on " .. mat .. ".", from = "engine" }
		end
	end
end

local function readRegions(index)
	local text = sourceOf((ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):FindFirstChild("RegionFields"))
	if not text then return end
	for _, l in ipairs(splitLines(text)) do
		local attr = l:match("attr%s*=%s*\"([%w_]+)\"")
		if attr then
			index.attributes[attr] = index.attributes[attr]
				or { name = attr, doc = (l:match("help%s*=%s*\"(.-)\"%s*}") or ""):gsub("\\\"", "\""), from = "a region" }
		end
	end
	for _, name in ipairs({ "DisplayName", "Min", "Max", "Priority", "IsDefault" }) do
		index.attributes[name] = index.attributes[name] or { name = name, doc = "A region's own setting.", from = "a region" }
	end
end

--=====================================================================
-- TAGS AND ATTRIBUTES
--=====================================================================

-- Set by the engine on things, rather than read from the map.
local ENGINE_ATTRIBUTES = {
	UseVerb = "What a Usable's prompt says it will do (\"Open\").",
	Health = "A puppet's or a Destructible's health.",
	Dead = "true on a dead puppet.",
	Broken = "true on a broken Destructible.",
	MoverAt = "A toggle mover: the end it is going to (0 home, 1 the far end).",
	MoverHome = "A mover's CFrame where it was placed.",
	MoverHeldAt = "Set while a mover is held for want of power.",
}

local function readTags(index)
	local ok, defs = pcall(Registry.Definitions)
	if not ok or type(defs) ~= "table" then return end
	for _, def in ipairs(defs) do
		index.tags[def.name] = { name = def.name, doc = def.help or "", from = def.group, label = def.label }
		for _, attr in ipairs(def.attributes or {}) do
			if not index.attributes[attr.name] then
				index.attributes[attr.name] = { name = attr.name, doc = attr.help or "", type = attr.type, from = def.name }
			end
		end
	end
	for name, doc in pairs(ENGINE_ATTRIBUTES) do
		index.attributes[name] = index.attributes[name] or { name = name, doc = doc, from = "the engine" }
	end
end

--=====================================================================
-- HOOKS AND CTX
--=====================================================================

-- What the engine calls in a module it runs, and what ctx carries. Written
-- here: these are the engine's contract with your code, which its source
-- states in prose (PropBehavior, Triggers, docs/PACKS.md).
CodeIndex.HOOKS = {
	behavior = {
		server = {
			{ "Init", "Once, when its map loads." },
			{ "OnUse", "+use pressed on it, in reach (Usable). ctx.player is who." },
			{ "OnDamaged", "Hit (Destructible): ctx.amount, ctx.health (before), ctx.kind, ctx.point. Return a number to change the damage." },
			{ "OnBreak", "Health at 0 (Destructible): ctx.point, ctx.direction, ctx.kind. Return false to skip the built-in break." },
			{ "OnRepair", "Whole again after RespawnTime, or ctx.Repair()." },
			{ "OnRestore", "Its saved attributes were put back (SaveState): ctx.restored. Make it look the part." },
		},
		client = {
			{ "OnUse", "On the presser's own screen: a UI, a sound." },
		},
	},
	trigger = {
		server = {
			{ "OnEnter", "Someone came in: ctx.who (a Player or an NPC's model), ctx.player, ctx.npc." },
			{ "OnStay", "Each step they are in: ctx.dt seconds of it." },
			{ "OnLeave", "They left, or died." },
		},
		client = {
			{ "OnEnter", "You came in, on your own screen: a tint, a sound." },
			{ "OnStay", "Each frame you are in: ctx.dt." },
			{ "OnLeave", "You left." },
		},
	},
	system = {
		top = {
			{ "Server", "Started on the server once its pack is installed." },
			{ "Client", "Started on every client." },
		},
	},
}

CodeIndex.CTX = {
	behavior = {
		{ "instance", "This Part or Model." },
		{ "Glacier", "The engine's facade." },
		{ "player", "The player who did it (nil for an NPC or a script)." },
		{ "attacker", "Who did it: a Player, or an NPC's model." },
		{ "amount", "OnDamaged: the damage." },
		{ "health", "OnDamaged: health before the hit." },
		{ "kind", "OnDamaged / OnBreak: \"bullet\", \"explosion\" or \"script\"." },
		{ "point", "Where it was hit." },
		{ "direction", "Which way the hit was going." },
		{ "restored", "OnRestore: the saved attributes put back." },
		{ "Damage", "ctx.Damage(n): hurt this prop." },
		{ "Break", "ctx.Break(): break it now." },
		{ "Repair", "ctx.Repair(): make it whole." },
		{ "Health", "ctx.Health(): its health now." },
		{ "SetHealth", "ctx.SetHealth(n)." },
	},
	trigger = {
		{ "instance", "The trigger part." },
		{ "Glacier", "The engine's facade." },
		{ "who", "A Player or an NPC's model." },
		{ "player", "The Player (nil for an NPC)." },
		{ "npc", "The NPC's model (nil for a player)." },
		{ "dt", "OnStay: seconds since the last step." },
	},
	system = {
		{ "Glacier", "The engine's facade." },
		{ "pack", "The pack's folder." },
		{ "name", "The pack's name." },
	},
}

-- Which kind of module a script is: "behavior", "trigger", "system" or nil.
function CodeIndex.KindOf(script)
	if not script then return nil end
	if script.Name == "Behavior" and script:IsA("ModuleScript") then
		local parent = script.Parent
		if parent and CollectionService:HasTag(parent, "Trigger") then return "trigger" end
		return "behavior"
	end
	local x = script.Parent
	while x and x ~= game do
		if x.Name == "Systems" and x.Parent and x.Parent.Parent == Registry.PacksFolder() then return "system" end
		x = x.Parent
	end
	return nil
end

--=====================================================================
-- WHAT THE PACKS AND THE MAP NAME
--=====================================================================

--=====================================================================
-- PACKS' SOUNDS
--=====================================================================
-- A pack's Sounds module (SoundKeys, PACKS' SOUNDS), read as text: the keys
-- at the top of the table it returns, each with its line and what it says.
-- The same rules the install applies, so what it would refuse is said here
-- first.

-- The pack a thing is in (its folder under ServerStorage.Packs), or nil.
function CodeIndex.PackRootOf(inst)
	local packs = Registry.PacksFolder()
	if not packs then return nil end
	local x = inst
	while x and x.Parent do
		if x.Parent == packs then return x end
		x = x.Parent
	end
	return nil
end

-- A pack's name as it installs: PackInfo's Name, else its folder's.
function CodeIndex.PackName(root)
	if not root then return nil end
	local text = sourceOf(root:FindFirstChild("PackInfo"))
	local name = text and text:match("Name%s*=%s*\"([^\"]+)\"")
	return name or root.Name
end

-- An id as SoundKeys takes it, or nil: a number, "rbxassetid://<n>",
-- "rbxasset://...".
function CodeIndex.CleanSoundId(v)
	if type(v) == "number" then
		if v > 0 and v == math.floor(v) then return "rbxassetid://" .. string.format("%d", v) end
		return nil
	end
	if type(v) ~= "string" then return nil end
	v = trim(v)
	if v:match("^%d+$") then return "rbxassetid://" .. v end
	if v:match("^rbxassetid://%d+$") then return v end
	if v:match("^rbxasset://[%w_%./%- ]+$") then return v end
	return nil
end

function CodeIndex.ValidSoundKey(key)
	return type(key) == "string" and #key <= 64 and key:match("^[%a][%w_]*$") ~= nil
end

-- { { key, line, lastLine, text, replaces, ids = { written }, single } }
function CodeIndex.ReadPackSounds(text)
	local out = {}
	local depth = 0
	local current = nil
	for n, raw in ipairs(splitLines(text or "")) do
		local code = raw:gsub("%-%-.*$", "")
		code = code:gsub("\"[^\"]*\"", "\"\"")
		code = code:gsub("'[^']*'", "''")
		if depth == 1 and not current then
			local key = code:match("^%s*([%a_][%w_]*)%s*=%s*{")
			if not key then key = raw:match("^%s*%[%s*[\"']([^\"']*)[\"']%s*%]%s*=%s*{") end
			if key then
				current = { key = key, line = n, lines = {} }
				table.insert(out, current)
			end
		end
		if current then table.insert(current.lines, raw) end
		for c in code:gmatch("[{}]") do
			if c == "{" then depth = depth + 1 else depth = depth - 1 end
		end
		if current and depth <= 1 then
			current.lastLine = n
			current.single = current.lastLine == current.line
			current.text = table.concat(current.lines, "\n")
			current.lines = nil
			current = nil
		end
	end
	for _, e in ipairs(out) do
		local t = e.text or ""
		e.replaces = t:match("replaces%s*=%s*true") ~= nil
		e.ids = {}
		local list = t:match("ids%s*=%s*{(.-)}")
		if not list then list = t:match("[^%w_]id%s*=%s*([^,}]+)") end
		if list then
			for piece in (list .. ","):gmatch("([^,]*),") do
				local p = trim(piece)
				if p ~= "" then table.insert(e.ids, p) end
			end
		end
	end
	return out
end

-- Is one id, as written in a Sounds module, usable? A literal is checked;
-- anything else (a variable, a call) cannot be known from here.
function CodeIndex.SoundIdProblem(written)
	local str = written:match("^\"(.*)\"$") or written:match("^'(.*)'$")
	if str then
		if CodeIndex.CleanSoundId(str) then return nil end
		return ("%s is not a sound id (a number, or rbxassetid://number)"):format(written)
	end
	if written:match("^%d+$") then return nil end
	if written:match("^[%d%.]+$") then return ("%s is not a whole number"):format(written) end
	return nil
end

local function readPackSounds(index)
	local packs = Registry.PacksFolder()
	if not packs then return end
	local roots = packs:GetChildren()
	table.sort(roots, function(a, b) return a.Name < b.Name end)
	for _, root in ipairs(roots) do
		local module = root:FindFirstChild("Sounds")
		local text = sourceOf(module)
		if text then
			local pack = CodeIndex.PackName(root)
			local function problem(e, message)
				table.insert(index.soundProblems, { pack = pack, root = root, module = module,
					key = e and e.key, line = e and e.line or 1, text = message })
			end
			for _, e in ipairs(CodeIndex.ReadPackSounds(text)) do
				local refused = false
				if not CodeIndex.ValidSoundKey(e.key) then
					problem(e, ("%s is not a usable key: letters, digits and _, starting with a letter, up to 64 -- the install leaves it out"):format(e.key))
					refused = true
				end
				local usable = 0
				for _, w in ipairs(e.ids) do
					local why = CodeIndex.SoundIdProblem(w)
					if why then problem(e, why) else usable = usable + 1 end
				end
				if #e.ids == 0 or usable == 0 then
					problem(e, ("%s has no id it can use -- the install leaves it out"):format(e.key))
					refused = true
				end
				local had = index.sounds[e.key]
				if not refused and had and had.from ~= pack and not e.replaces then
					problem(e, ("%s is already %s -- the install refuses it; add replaces = true to take it over (theirs stays as its fallback)")
						:format(e.key, had.from == "engine" and "the engine's" or (tostring(had.from) .. "'s")))
					refused = true
				end
				if not refused then
					local doc = "From " .. pack .. "'s Sounds"
					if had and had.from ~= pack then
						doc = doc .. (", replacing %s's"):format(had.from == "engine" and "the engine" or tostring(had.from))
					end
					index.sounds[e.key] = { name = e.key, doc = doc .. ".", from = pack, line = e.line,
						module = module, replaces = e.replaces }
				end
			end
		end
	end
end

local function readPacks(index)
	local packs = Registry.PacksFolder()
	if not packs then return end
	for _, pack in ipairs(packs:GetChildren()) do
		for _, folderName in ipairs({ "Items", "Weapons" }) do
			local folder = pack:FindFirstChild(folderName)
			if folder then
				for _, m in ipairs(folder:GetDescendants()) do
					if m:IsA("ModuleScript") and not m.Parent:IsA("ModuleScript") then
						index.items[m.Name] = { name = m.Name, doc = ("%s, in %s"):format(folderName == "Items" and "An item" or "A weapon", pack.Name) }
					end
				end
			end
		end
		local npcs = pack:FindFirstChild("NPCs")
		if npcs then
			for _, k in ipairs(npcs:GetChildren()) do
				index.npcs[k.Name] = { name = k.Name, doc = "An NPC kind, in " .. pack.Name }
			end
		end
		for _, s in ipairs(pack:GetDescendants()) do
			local text = sourceOf(s)
			if text then
				for name in text:gmatch("Config%.Define%(%s*\"([%w_]+)\"") do
					index.cvars[name] = index.cvars[name] or { name = name, doc = "Defined by " .. pack.Name .. ".", flags = "", default = "" }
				end
				for name in text:gmatch("DefineNPC%(%s*\"([%w_]+)\"") do
					index.npcs[name] = index.npcs[name] or { name = name, doc = "An NPC kind, in " .. pack.Name }
				end
			end
		end
	end
end

local function readGrids(index)
	for _, region in ipairs(CollectionService:GetTagged("GlacierRegion")) do
		local g = region:GetAttribute("Power_Grid")
		if type(g) == "string" and trim(g) ~= "" then
			index.grids[trim(g)] = { name = trim(g), doc = "A power grid: region " .. region.Name .. "." }
		end
	end
	for _, tag in ipairs({ "PowerBreaker", "PowerSource" }) do
		for _, inst in ipairs(CollectionService:GetTagged(tag)) do
			local g = inst:GetAttribute("PowerGrid")
			if type(g) == "string" and trim(g) ~= "" and not index.grids[trim(g)] then
				index.grids[trim(g)] = { name = trim(g), doc = "A power grid: " .. inst.Name .. "." }
			end
		end
	end
end

--=====================================================================
-- THE INDEX
--=====================================================================

function CodeIndex.Get()
	if cache and os.clock() - cachedAt < CACHE_SECONDS then return cache end
	local index = {
		engine = false,
		members = {}, signals = {}, cvars = {}, configMembers = {}, sounds = {},
		tags = {}, attributes = {}, items = {}, npcs = {}, grids = {}, soundProblems = {},
	}
	readFacade(index)
	readConfig(index)
	readSounds(index)
	readPackSounds(index)
	readRegions(index)
	readTags(index)
	readPacks(index)
	readGrids(index)
	cache, cachedAt = index, os.clock()
	return index
end

function CodeIndex.Invalidate()
	cache = nil
end

-- Sorted names of one table of the index.
function CodeIndex.Names(map)
	local out = {}
	for name in pairs(map) do table.insert(out, name) end
	table.sort(out)
	return out
end

-- The nearest known name to a misspelt one (edit distance up to 2, or 3 for
-- a long name), or nil.
function CodeIndex.Suggest(word, map)
	local best, bestD = nil, math.huge
	local lw = string.lower(word)
	local limit = #word > 8 and 3 or 2
	for name in pairs(map) do
		local ln = string.lower(name)
		if math.abs(#ln - #lw) <= limit then
			-- Levenshtein, two rows.
			local prev = {}
			for j = 0, #ln do prev[j] = j end
			for i = 1, #lw do
				local cur = { [0] = i }
				local ci = string.byte(lw, i)
				for j = 1, #ln do
					local cost = (ci == string.byte(ln, j)) and 0 or 1
					cur[j] = math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost)
				end
				prev = cur
			end
			local d = prev[#ln]
			if d < bestD then best, bestD = name, d end
		end
	end
	if bestD <= limit then return best end
	return nil
end

-- "SetPower(grid, on)  -- server"
function CodeIndex.Signature(entry)
	if entry.kind == "function" then
		return ("%s(%s)"):format(entry.name, entry.params or "")
	end
	return entry.name
end

return CodeIndex
