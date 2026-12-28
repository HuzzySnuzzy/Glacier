-- ModuleScript: Lint
--
-- MISTAKES IN GLACIER CODE that Luau cannot see, because they are names in
-- the engine rather than in the language: a facade function that does not
-- exist (Glacier.SpawnNpc), a signal nobody fires (G.On("PowerChange")), a
-- sound key that is not in SoundKeys, a cvar nobody defines, a Behavior hook
-- the engine never calls (OnUsed), a System's lowercase server. Each with
-- the nearest real name when there is one.
--
-- SOUND KEYS, SAFELY. A pack's Sounds module is checked by the install's
-- own rules (a bad name, an id that is not one, a key the engine or another
-- pack has without replaces = true) at the line it is on. A pack's code
-- playing ANOTHER pack's key is warned about: it is only there while that
-- pack is installed. A door's MoverSound* attribute naming no key is found
-- too (Lint.All).
--
-- Read from CodeIndex, so it knows what this place's engine and packs have.
-- Used by the script editor's warnings (Editor) and the Code tab's check.
-- Only your code: packs, maps, and scripts outside the engine's own folders.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local CodeIndex = require(script.Parent.CodeIndex)

local Lint = {}

-- Yours, rather than the engine's: not in ServerScriptService.Glacier1, not
-- one of ReplicatedStorage's own modules (a map under ReplicatedStorage.Maps
-- is yours).
function Lint.IsUserCode(script)
	if not (script and script:IsA("LuaSourceContainer")) then return false end
	local engine = ServerScriptService:FindFirstChild("Glacier1")
	if engine and script:IsDescendantOf(engine) then return false end
	if script.Parent == ReplicatedStorage then return false end
	local x = script
	while x and x.Parent and x.Parent ~= ReplicatedStorage do x = x.Parent end
	if x and x.Parent == ReplicatedStorage and x.Name ~= "Maps"
		and (x:IsA("LuaSourceContainer") or x.Name == "GlacierModules") then return false end
	return true
end

-- The names this script calls the facade and Config by.
local function aliasesOf(text)
	local glacier, config = {}, {}
	if text:match("[^%w_%.]Glacier%s*=") or text:match("^Glacier") or text:match("require%([^\n]-Glacier") then
		glacier.Glacier = true
	end
	for name in text:gmatch("local%s+([%a_][%w_]*)%s*=%s*ctx%.Glacier") do glacier[name] = true end
	-- (Not what it is asked for on the same line: local mode = require(...).ModeModule("X").)
	for name, after in text:gmatch("local%s+([%a_][%w_]*)%s*=%s*require%([^\n]-[\"']Glacier[\"']%)%s*%)?([^\n]?)") do
		if after ~= "." and after ~= ":" then glacier[name] = true end
	end
	for name, after in text:gmatch("local%s+([%a_][%w_]*)%s*=%s*require%([^\n]-%.Glacier%)([^\n]?)") do
		if after ~= "." and after ~= ":" then glacier[name] = true end
	end
	for name in text:gmatch("local%s+([%a_][%w_]*)%s*=%s*Glacier%s*\n") do glacier[name] = true end
	for name in text:gmatch("local%s+([%a_][%w_]*)%s*=%s*require%([^\n]-[\"']Config[\"']%)") do config[name] = true end
	for name in text:gmatch("local%s+([%a_][%w_]*)%s*=%s*require%([^\n]-%.Config%)") do config[name] = true end
	return glacier, config
end
Lint.AliasesOf = aliasesOf

-- A line with its comment and its strings' insides blanked (kept the same
-- length, so columns still point at the right place): "x" -> "_".
local function codeOf(line)
	local out = line:gsub("%-%-.*$", function(c) return string.rep(" ", #c) end)
	out = out:gsub("(\")([^\"]*)(\")", function(a, body, b) return a .. string.rep("_", #body) .. b end)
	out = out:gsub("(')([^']*)(')", function(a, body, b) return a .. string.rep("_", #body) .. b end)
	return out
end

-- Every `a.b` in a line, overlapping: "ctx.Glacier.Tell" is ctx.Glacier and
-- then Glacier.Tell.
local function dotted(code)
	local out = {}
	local init = 1
	while true do
		local s, _, recv, member = string.find(code, "([%a_][%w_]*)%.([%a_][%w_]*)", init)
		if not s then break end
		table.insert(out, { at = s, recv = recv, member = member })
		init = s + #recv + 1
	end
	return out
end

local function suggestText(word, map)
	local near = CodeIndex.Suggest(word, map)
	return near and (" -- did you mean %s?"):format(near) or ""
end

local function hookNames(kind)
	local set, list = {}, {}
	local h = CodeIndex.HOOKS[kind]
	if not h then return set, list end
	for _, side in pairs(h) do
		for _, entry in ipairs(side) do
			if not set[entry[1]] then
				set[entry[1]] = true
				table.insert(list, entry[1])
			end
		end
	end
	table.sort(list)
	return set, list
end

-- Findings for one script: { line, col, endCol, message }.
function Lint.Text(text, script, index)
	index = index or CodeIndex.Get()
	local out = {}
	if not index.engine or type(text) ~= "string" then return out end
	local glacier, config = aliasesOf(text)
	local kind = CodeIndex.KindOf(script)
	local packRoot = script and CodeIndex.PackRootOf(script)
	local packName = packRoot and CodeIndex.PackName(packRoot)

	-- A pack's own Sounds module: what the install would refuse, where.
	if script and packRoot and script.Name == "Sounds" and script.Parent == packRoot then
		for _, p in ipairs(index.soundProblems or {}) do
			if p.module == script then
				table.insert(out, { line = p.line or 1, col = 1, endCol = 2, message = p.text })
			end
		end
	end

	-- Cvars this script defines for itself.
	local own = {}
	for name in text:gmatch("Define%(%s*[\"']([%w_]+)[\"']") do own[name] = true end
	local function knownCvar(name) return index.cvars[name] ~= nil or own[name] end

	local function add(n, col, len, message)
		table.insert(out, { line = n, col = col, endCol = col + math.max(len, 1), message = message })
	end

	local hooks, hookList = {}, {}
	if kind then hooks, hookList = hookNames(kind) end
	local otherHooks = {}
	if kind == "trigger" then otherHooks = hookNames("behavior") end
	if kind == "behavior" then otherHooks = hookNames("trigger") end

	for n, raw in ipairs(CodeIndex.Lines(text)) do
		local code = codeOf(raw)

		local pairsHere = dotted(code)

		-- Facade members: Glacier.X, G.X, ctx.Glacier.X.
		for _, d in ipairs(pairsHere) do
			local at, alias, member = d.at, d.recv, d.member
			local before = at > 1 and code:sub(at - 1, at - 1) or ""
			local onFacade = (glacier[alias] and not before:match("[%w_%.:]"))
				or (alias == "Glacier" and code:sub(math.max(at - 4, 1), at - 1) == "ctx.")
			if onFacade and not index.members[member] then
				local col = at + #alias + 1
				add(n, col, #member, ("Glacier has no %s%s"):format(member, suggestText(member, index.members)))
			end
		end

		-- Signals: G.On("Name", ...).
		for at, alias, name in raw:gmatch("()([%a_][%w_%.]*)%.On%(%s*[\"']([%w_]+)[\"']") do
			local root = alias:match("([%a_][%w_]*)$")
			if (glacier[alias] or glacier[root] or alias == "ctx.Glacier") and not index.signals[name] then
				local col = raw:find(name, at, true) or at
				add(n, col, #name, ("no signal called %s%s (Glacier.ListSignals())"):format(name, suggestText(name, index.signals)))
			end
		end

		-- Sound keys: there, and there whenever this code runs.
		for at, key in raw:gmatch("SoundKeyAt%(%s*[\"']()([%w_]+)[\"']") do
			local sound = index.sounds[key]
			if not sound then
				add(n, at, #key, ("%s is not a sound key -- not the engine's, not a pack's%s"):format(key, suggestText(key, index.sounds)))
			elseif sound.from ~= "engine" and sound.from ~= packName then
				add(n, at, #key, ("%s is %s's sound: it is only there while %s is installed"):format(key, tostring(sound.from), tostring(sound.from)))
			end
		end

		-- Cvars by name: Config.Set("x"), G.Get("x"), Config.OnChange("x").
		for at, recv, fn, name in raw:gmatch("()([%a_][%w_]*)%.(%a+)%(%s*[\"']([%w_]+)[\"']") do
			local isConfig = config[recv] or recv == "Config"
			local isGlacier = glacier[recv]
			local cvarFn = (fn == "Set" or fn == "Get" or fn == "GetDefault" or fn == "OnChange")
			if cvarFn and (isConfig or isGlacier) and not knownCvar(name) then
				local col = raw:find(name, at, true) or at
				add(n, col, #name, ("no cvar called %s%s"):format(name, suggestText(name, index.cvars)))
			end
		end

		-- Config.x: a cvar, or one of Config's own functions.
		for _, d in ipairs(pairsHere) do
			local at, recv, member = d.at, d.recv, d.member
			local before = at > 1 and code:sub(at - 1, at - 1) or ""
			if (config[recv] or recv == "Config") and not before:match("[%w_%.:]")
				and not index.configMembers[member] and not knownCvar(member) then
				add(n, at + #recv + 1, #member, ("Config has no %s%s"):format(member, suggestText(member, index.cvars)))
			end
		end

		-- Hooks in a Behavior or a System.
		if kind == "behavior" or kind == "trigger" then
			local at, name = raw:match("^%s*()([%a_][%w_]*)%s*=%s*function")
			if name and (name:match("^On") or name == "Init") and not hooks[name] then
				local message
				if otherHooks[name] then
					message = kind == "trigger"
						and ("a Trigger's Behavior is called with OnEnter, OnStay and OnLeave, not %s"):format(name)
						or ("%s is a Trigger's hook; this is a %s"):format(name, "Destructible or Usable's Behavior")
				else
					message = ("the engine never calls %s%s (it calls %s)"):format(name,
						suggestText(name, hooks), table.concat(hookList, ", "))
				end
				add(n, at, #name, message)
			end
		elseif kind == "system" then
			local at, name = raw:match("^%s*()(server)%s*=%s*function")
			if not name then at, name = raw:match("^%s*()(client)%s*=%s*function") end
			if name then
				add(n, at, #name, ("a System is started by Server and Client, with capitals -- %s is never called"):format(name))
			end
		end
	end
	return out
end

-- Doors and buttons whose MoverSound* names a key nobody has: { inst, message }.
local SOUND_ATTRS = { "MoverSoundOpen", "MoverSoundClose", "MoverSoundShut", "MoverSoundLocked",
	"MoverSoundUnlock", "MoverSoundLock", "MoverSoundStop" }

function Lint.SoundAttributes(index)
	index = index or CodeIndex.Get()
	local CollectionService = game:GetService("CollectionService")
	local out, seen = {}, {}
	for _, tag in ipairs({ "Mover", "GlacierUse" }) do
		for _, inst in ipairs(CollectionService:GetTagged(tag)) do
			if not seen[inst] then
				seen[inst] = true
				for _, attr in ipairs(SOUND_ATTRS) do
					local key = inst:GetAttribute(attr)
					if type(key) == "string" and key ~= "" and key ~= "none" and not index.sounds[key] then
						table.insert(out, { inst = inst, message = ("%s's %s is %s, which is no sound key%s -- it plays nothing")
							:format(inst:GetFullName(), attr, key, suggestText(key, index.sounds)) })
					end
				end
			end
		end
	end
	return out
end

-- Findings for every script of yours in the place:
-- { script, line, col, endCol, message }, packs first, then maps; then
-- { inst, message } for attributes that name a sound nobody has.
function Lint.All()
	local index = CodeIndex.Get()
	local out = {}
	local seen = {}
	local roots = {}
	local packs = game:GetService("ServerStorage"):FindFirstChild("Packs")
	if packs then table.insert(roots, packs) end
	table.insert(roots, workspace)
	local maps = ReplicatedStorage:FindFirstChild("Maps")
	if maps then table.insert(roots, maps) end
	for _, root in ipairs(roots) do
		for _, inst in ipairs(root:GetDescendants()) do
			if inst:IsA("LuaSourceContainer") and not seen[inst] and Lint.IsUserCode(inst) then
				seen[inst] = true
				local text = CodeIndex.SourceOf(inst)
				if text then
					for _, f in ipairs(Lint.Text(text, inst, index)) do
						f.script = inst
						table.insert(out, f)
					end
				end
			end
		end
	end
	for _, f in ipairs(Lint.SoundAttributes(index)) do table.insert(out, f) end
	return out
end

return Lint
