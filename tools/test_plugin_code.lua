-- tools/test_plugin_code.lua: the Dev Tools plugin's code helpers (CodeIndex,
-- Lint, Editor's autocomplete, Snippets) run against this repo's real engine
-- and packs, with Roblox's services stubbed. tools/check_place.py runs it
-- where a Lua 5.1 interpreter is installed.
--
--   lua5.1 tools/test_plugin_code.lua <repo root>
--
-- Fails (exit 1) when the plugin stops understanding the engine's source --
-- a facade written a new way, a table renamed -- or when a pack's code uses
-- a name the engine does not have.
local repo = arg[1] or "."
local function read(p) local f = io.open(p) if not f then return nil end local t = f:read("*a") f:close() return t end

-- Instances
local Inst = {}
Inst.__index = Inst
local function new(class, name, parent, source)
	local o = setmetatable({ ClassName = class, Name = name, children = {}, attrs = {}, tags = {}, Source = source }, Inst)
	if parent then o.Parent = parent table.insert(parent.children, o) end
	return o
end
function Inst:IsA(c)
	if c == "LuaSourceContainer" then return self.ClassName == "ModuleScript" or self.ClassName == "Script" or self.ClassName == "LocalScript" end
	return self.ClassName == c
end
function Inst:FindFirstChild(n) for _, c in ipairs(self.children) do if c.Name == n then return c end end return nil end
function Inst:GetChildren() return self.children end
function Inst:GetDescendants()
	local out = {}
	local function walk(o) for _, c in ipairs(o.children) do table.insert(out, c) walk(c) end end
	walk(self) return out
end
function Inst:IsDescendantOf(a) local x = self.Parent while x do if x == a then return true end x = x.Parent end return false end
function Inst:GetAttribute(k) return self.attrs[k] end
function Inst:GetFullName() local t = {} local x = self while x and x.Name ~= "game" do table.insert(t, 1, x.Name) x = x.Parent end return table.concat(t, ".") end

local gameRoot = new("DataModel", "game")
local RS = new("Folder", "ReplicatedStorage", gameRoot)
local SS = new("Folder", "ServerStorage", gameRoot)
local SSS = new("Folder", "ServerScriptService", gameRoot)
workspace = new("Workspace", "Workspace", gameRoot)
local services = { ReplicatedStorage = RS, ServerStorage = SS, ServerScriptService = SSS,
	CollectionService = { GetTagged = function() return {} end, HasTag = function(_, inst, tag) return inst.tags[tag] == true end },
	Teams = { GetTeams = function() return {} end } }
game = gameRoot
function gameRoot:GetService(n) return services[n] end

for _, name in ipairs({ "Glacier", "Config", "SoundKeys", "RegionFields", "MapTags" }) do
	new("ModuleScript", name, RS, read(repo .. "/src/ReplicatedStorage/" .. name .. ".luau"))
end
new("Folder", "Glacier1", SSS)

-- Packs: every .luau file under src/ServerStorage/Packs as a ModuleScript tree.
local packs = new("Folder", "Packs", SS)
local p = io.popen('cd "' .. repo .. '/src/ServerStorage/Packs" && find . -name "*.luau"')
for path in p:lines() do
	local parts = {}
	for seg in path:gmatch("[^/]+") do if seg ~= "." then table.insert(parts, seg) end end
	local parent = packs
	for i = 1, #parts - 1 do
		parent = parent:FindFirstChild(parts[i]) or new("Folder", parts[i], parent)
	end
	local file = parts[#parts]
	local name = file:gsub("%.server%.luau$", ""):gsub("%.client%.luau$", ""):gsub("%.luau$", "")
	if name == "init" then
		parent.ClassName = "ModuleScript"
		parent.Source = read(repo .. "/src/ServerStorage/Packs/" .. path:sub(3))
	else
		new("ModuleScript", name, parent, read(repo .. "/src/ServerStorage/Packs/" .. path:sub(3)))
	end
end
p:close()

-- Plugin modules.
local Registry = {
	PacksFolder = function() return packs end,
	Definitions = function()
		-- MapTags is Luau but a plain table: load it as Lua.
		local src = read(repo .. "/src/ReplicatedStorage/MapTags.luau")
		local fn = loadstring(src)
		local ok, list = pcall(fn)
		local out = {}
		if ok and type(list) == "table" then
			for _, e in ipairs(list) do
				local attrs = {}
				for _, a in ipairs(e.attributes or {}) do table.insert(attrs, { name = a.name, help = a.help, type = a.type }) end
				table.insert(out, { name = e.name, help = e.help, group = "Engine", attributes = attrs })
			end
		else
			print("MapTags did not load as Lua:", list)
		end
		return out
	end,
}
local loaded = { Registry = Registry }
script = { Parent = setmetatable({}, { __index = function(_, k) return k end }) }
local realRequire = require
function require(x)
	if type(x) == "string" and loaded[x] then return loaded[x] end
	if type(x) == "string" then
		local src = read(repo .. "/plugin/" .. x .. ".luau")
		local chunk = assert(loadstring(src, x))
		local mod = chunk()
		loaded[x] = mod
		return mod
	end
	return realRequire(x)
end
Vector3 = { new = function() return {} end }
os.clock = os.clock


local failures = {}
local function fail(msg) table.insert(failures, msg) end
local function check(cond, msg) if not cond then fail(msg) end end

local CodeIndex = require("CodeIndex")
local Lint = require("Lint")
local Snippets = require("Snippets")
local index = CodeIndex.Get()
local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end

-- THE INDEX READS THE ENGINE
check(index.engine, "ReplicatedStorage.Glacier was not read")
for _, n in ipairs({ "SpawnNPC", "SetPower", "Tell", "On", "MoverSet", "SoundKeyAt", "PlayerSave" }) do
	check(index.members[n] and index.members[n].kind == "function", "facade function " .. n .. " not found")
end
check(index.members.GameClock and index.members.GameClock.kind == "module", "facade module GameClock not found")
check(index.members.SetPower and index.members.SetPower.side == "server", "SetPower not seen as server-only")
check(index.members.SetPower and index.members.SetPower.params == "grid, on", "SetPower's parameters not read")
for _, n in ipairs({ "PowerChanged", "Used", "SaveLoaded", "PlayerKilled" }) do
	check(index.signals[n], "signal " .. n .. " not found")
end
check(index.cvars.sensitivity and index.cvars.sensitivity.default == "0.2", "cvar sensitivity (default 0.2) not read")
check(index.configMembers.Set and index.configMembers.OnChange, "Config's own functions not read")
check(index.sounds.door_open and index.sounds.step_Marble, "sound keys (door_open, step_Marble) not read")
check(index.tags.Mover and index.tags.PowerBreaker, "tags not read from MapTags")
check(index.attributes.MoverLocked and index.attributes.Power_Grid, "attributes not read")
check(count(index.items) > 0, "no items found in the packs")
local documented, functions = 0, 0
for _, m in pairs(index.members) do
	if m.kind == "function" then
		functions = functions + 1
		if (m.doc or "") ~= "" then documented = documented + 1 end
	end
end
check(functions > 60 and documented / functions > 0.5,
	("only %d of %d facade functions got a description from the engine's comments"):format(documented, functions))

-- THE CHECK CATCHES MISTAKES, WITH THE RIGHT SUGGESTION
local planted = [[
local G = ctx.Glacier
local Config = require(game.ReplicatedStorage.Config)
G.SpawnNpc("soldier", cf)
ctx.Glacier.Tel(plr, "hi")
G.On("PowerChange", function() end)
G.SoundKeyAt("door_opn", pos)
Config.Set("sensitivty", 1)
local x = Config.cl_hud
local y = Config.cl_hudd
G.Tell(plr, "Glacier.Nope is fine in a string")
return {
	server = {
		OnUsed = function(ctx) end,
		OnUse = function(ctx) end,
		OnEnter = function(ctx) end,
	},
}
]]
local prop = new("ModuleScript", "Behavior", new("Part", "Door", nil), planted)
local got = {}
for _, f in ipairs(Lint.Text(planted, prop, index)) do got[f.line] = f.message end
local want = {
	[3] = "did you mean SpawnNPC", [4] = "did you mean Tell", [5] = "did you mean PowerChanged",
	[6] = "did you mean door_open", [7] = "did you mean sensitivity", [9] = "did you mean cl_hud",
	[13] = "did you mean OnUse", [15] = "Trigger's hook",
}
for line, text in pairs(want) do
	check(got[line] and got[line]:find(text, 1, true), ("planted mistake on line %d not reported as '%s' (got %s)"):format(line, text, tostring(got[line])))
end
for _, line in ipairs({ 1, 2, 8, 10, 14 }) do
	check(not got[line], ("line %d of the planted script is fine but was reported: %s"):format(line, tostring(got[line])))
end

-- YOUR PACKS' CODE IS CLEAN
for _, f in ipairs(Lint.All()) do
	fail(("%s:%d: %s"):format(f.script:GetFullName(), f.line, f.message))
end

-- EVERY SNIPPET COMPILES AND USES ONLY REAL NAMES
for _, s in ipairs(Snippets.LIST) do
	local wrapped
	if s.kind == "hook" then wrapped = "local _ = {\n" .. s.code .. "\n}"
	elseif s.kind == "module" then wrapped = "local function _m()\n" .. s.code .. "\nend"
	else wrapped = "local G, ctx, part, plr, breaker, generator\nlocal function _f()\n" .. s.code .. "\nend" end
	local fn, err = loadstring(wrapped, s.title)
	check(fn ~= nil, "snippet '" .. s.title .. "' does not compile: " .. tostring(err))
	local owner = nil
	if s.kind == "module" and s.code:match("OnEnter") then
		owner = new("ModuleScript", "Behavior", (function() local t = new("Part", "Zone", nil) t.tags.Trigger = true return t end)(), s.code)
	elseif s.kind == "module" and not s.code:match("^%-%- System") then
		owner = new("ModuleScript", "Behavior", new("Part", "Prop", nil), s.code)
	end
	for _, f in ipairs(Lint.Text("local G = ctx.Glacier\n" .. s.code, owner, index)) do
		fail(("snippet '%s' line %d: %s"):format(s.title, f.line - 1, f.message))
	end
end

-- AUTOCOMPLETE OFFERS THE RIGHT NAMES
Enum = setmetatable({}, { __index = function(_, k) return setmetatable({}, { __index = function(_, n) return k .. "." .. n end }) end })
local registered = nil
local fakeSES = {
	RegisterAutocompleteCallback = function(_, _, _, cb) registered = cb end,
	RegisterScriptAnalysisCallback = function() end,
}
local getService = game.GetService
function game:GetService(n) if n == "ScriptEditorService" then return fakeSES end return getService(self, n) end
local Editor = require("Editor")
Editor.Init({ GetSetting = function() return nil end, SetSetting = function() end, Unloading = { Connect = function() end } })
check(registered ~= nil, "autocomplete was not registered")
local function labels(lines, owner)
	local last = lines[#lines]
	local doc = { GetLine = function(_, l) return lines[l] end, GetText = function() return table.concat(lines, "\n") end }
	local r = registered({ position = { line = #lines, character = #last + 1 }, textDocument = { document = doc, script = owner } }, { items = {} })
	local set = {}
	for _, it in ipairs(r.items) do set[it.label] = it end
	return set
end
check(labels({ "local G = ctx.Glacier", "G.SetP" }).SetPower, "G.SetP did not offer SetPower")
check(labels({ "ctx.Glacier.Spaw" }).SpawnNPC, "ctx.Glacier.Spaw did not offer SpawnNPC")
check(labels({ 'G.On("Pow' }).PowerChanged, "On(\"Pow did not offer PowerChanged")
check(labels({ 'G.SoundKeyAt("door_' }).door_open, "SoundKeyAt(\"door_ did not offer door_open")
check(labels({ 'x:GetAttribute("MoverL' }).MoverLocked, "GetAttribute(\"MoverL did not offer MoverLocked")
check(labels({ 'CollectionService:HasTag(x, "Power' }).PowerBreaker, "HasTag did not offer PowerBreaker")
check(labels({ 'Config.Set("sensit' }).sensitivity, "Config.Set(\"sensit did not offer sensitivity")
check(next(labels({ 'x:GetPropertyChangedSignal("Pos' })) == nil, "GetPropertyChangedSignal offered something")
local zone = new("Part", "Zone2", nil)
zone.tags.Trigger = true
local hookItems = labels({ "return {", "\tserver = {", "\t\tOnE" }, new("ModuleScript", "Behavior", zone, ""))
check(hookItems.OnEnter and hookItems.OnEnter.textEdit.newText:find("OnEnter = function%(ctx%)"), "a Trigger's Behavior did not offer OnEnter")

for _, f in ipairs(failures) do print("FAIL: " .. f) end
print(("plugin code helpers: %d facade members, %d signals, %d cvars, %d sound keys, %d snippets -- %d failures"):format(
	count(index.members), count(index.signals), count(index.cvars), count(index.sounds), #Snippets.LIST, #failures))
os.exit(#failures == 0 and 0 or 1)
