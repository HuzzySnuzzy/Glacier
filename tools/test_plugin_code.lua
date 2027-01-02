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
local packAt = dofile((arg[1] or ".") .. "/tools/pack_there.lua")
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

new("ModuleScript", "Glacier", RS, read(repo .. "/src/ReplicatedStorage/Glacier.luau"))
local RSModules = new("Folder", "GlacierModules", RS)
for _, name in ipairs({ "Config", "SoundKeys", "RegionFields", "MapTags" }) do
	new("ModuleScript", name, RSModules, read(repo .. "/src/ReplicatedStorage/GlacierModules/" .. name .. ".luau"))
end
new("Folder", "Glacier1", SSS)

-- Packs: every .luau file under src/ServerStorage/Packs as a ModuleScript tree.
local packs = new("Folder", "Packs", SS)
local p = io.popen('cd "' .. repo .. '/src/ServerStorage/Packs" 2>/dev/null && find . -name "*.luau"')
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
local PackTree = dofile(repo .. "/plugin/PackTree.luau")
local Registry = {
	PacksFolder = function() return packs end,
	Packs = function() return PackTree.Roots(packs) end,
	PackOf = function(inst) return PackTree.Of(packs, inst) end,
	Definitions = function()
		-- MapTags is Luau but a plain table: load it as Lua.
		local src = read(repo .. "/src/ReplicatedStorage/GlacierModules/MapTags.luau")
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
check(count(index.items) > 0 or not packAt("Zombies"), "no items found in the packs")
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
local Config = require(game.ReplicatedStorage.GlacierModules.Config)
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

-- A PACK'S SOUNDS: read, checked by the install's rules, warned across packs
local testPack = new("Folder", "TestPack", packs)
local testSounds = new("ModuleScript", "Sounds", testPack, [==[
-- Sounds: a test pack's.
return {
	vault_open = { ids = { "rbxassetid://123" }, volume = 0.7, range = 60 },
	door_open = { ids = { 456 }, volume = 0.5 },
	door_shut = { ids = { 789 }, replaces = true },
	bad_id = { ids = { "abc" } },
	["2bad"] = { ids = { 1 } },
	multi = {
		ids = { 5 },
		volume = 0.3,
	},
}
]==])
CodeIndex.Invalidate()
index = CodeIndex.Get()
check(index.sounds.vault_open and index.sounds.vault_open.from == "TestPack", "a pack's sound key was not indexed as the pack's")
check(index.sounds.multi and index.sounds.multi.from == "TestPack", "a pack's key written over several lines was not indexed")
check(index.sounds.door_open and index.sounds.door_open.from == "engine", "a pack took the engine's door_open without replaces")
check(index.sounds.door_shut and index.sounds.door_shut.from == "TestPack", "replaces = true did not take door_shut over")
local said = {}
for _, p in ipairs(index.soundProblems) do said[tostring(p.key)] = (said[tostring(p.key)] or "") .. " | " .. p.text end
check(said.door_open and said.door_open:find("replaces = true", 1, true), "taking the engine's key without replaces was not reported")
check(said.bad_id and said.bad_id:find("not a sound id", 1, true), "an id that is not one was not reported")
check(said["2bad"] and said["2bad"]:find("not a usable key", 1, true), "a bad key name was not reported")
check(not said.vault_open and not said.multi, "a good key was reported as a problem")
local soundFindings = Lint.Text(testSounds.Source, testSounds, index)
check(#soundFindings >= 4, "the pack's Sounds module did not get its problems as findings (" .. #soundFindings .. ")")
local otherPack = packs:FindFirstChild("Entropy_Station")
local useOther = new("ModuleScript", "UsesTestSound", otherPack, 'local G = ctx.Glacier\nG.SoundKeyAt("vault_open", pos)\n')
local useOwn = new("ModuleScript", "UsesOwnSound", testPack, 'local G = ctx.Glacier\nG.SoundKeyAt("vault_open", pos)\n')
local crossed = Lint.Text(useOther.Source, useOther, index)
check(crossed[1] and crossed[1].message:find("only there while TestPack is installed", 1, true),
	"another pack's key was not warned about")
check(#Lint.Text(useOwn.Source, useOwn, index) == 0, "a pack's own key was warned about")
check(labels({ 'G.SoundKeyAt("vault' }).vault_open, "autocomplete did not offer a pack's key")

-- ADDING ONE SAFELY
local SoundWriter = require("SoundWriter")
local r = SoundWriter.Check({ key = "2nd", ids = "123" }, "TestPack", index)
check(not r.ok, "a bad key name was accepted")
r = SoundWriter.Check({ key = "door_open", ids = "123" }, "TestPack", index)
check(not r.ok and r.errors[1]:find("Tick Replace", 1, true), "taking the engine's key without Replace was accepted")
r = SoundWriter.Check({ key = "door_open", ids = "123", replaces = true }, "TestPack", index)
check(r.ok and r.line:find("replaces = true", 1, true), "Replace did not write replaces = true")
r = SoundWriter.Check({ key = "zap", ids = "abc, 12" }, "TestPack", index)
check(not r.ok, "an id that is not one was accepted")
r = SoundWriter.Check({ key = "zap", ids = "12", volume = "9" }, "TestPack", index)
check(not r.ok, "a volume of 9 was accepted")
r = SoundWriter.Check({ key = "zap", ids = "12, rbxassetid://34", volume = "0.4", range = "80", loop = true }, "TestPack", index)
check(r.ok and r.line == 'zap = { ids = { "rbxassetid://12", "rbxassetid://34" }, volume = 0.4, range = 80, loop = true },',
	"the line written for a good key is wrong: " .. tostring(r.line))

local text1 = SoundWriter.Upsert("", "zap", r.line)
check(text1 and text1:find("\tzap = {", 1, true), "a key was not put into a new module")
local text2 = SoundWriter.Upsert(text1, "zap", 'zap = { ids = { "rbxassetid://99" }, volume = 0.5, range = 60 },')
local _, occurrences = text2:gsub("zap = ", "")
check(occurrences == 1 and text2:find("rbxassetid://99", 1, true), "changing a key did not replace its line")
local text3 = SoundWriter.Upsert(text2, "hum", 'hum = { ids = { "rbxassetid://7" }, volume = 0.5, range = 60 },')
local fn = loadstring(text3)
local ok, tbl = pcall(fn or error)
check(fn and ok and type(tbl) == "table" and tbl.zap and tbl.hum, "the written module does not load as a table")
local noComma = SoundWriter.Upsert('return {\n\ta = { ids = { 1 } }\n}\n', "b", 'b = { ids = { "rbxassetid://2" }, volume = 0.5, range = 60 },')
check(noComma and loadstring(noComma), "a key after an entry without a comma broke the module")
check(SoundWriter.Upsert('return makeSounds()\n', "c", "c = {},") == nil, "a module not in the table shape was written to")
check(SoundWriter.Upsert(testSounds.Source, "multi", "multi = {},") == nil, "a key over several lines was overwritten")
local keepComments = SoundWriter.Upsert(testSounds.Source, "new_one", 'new_one = { ids = { "rbxassetid://3" }, volume = 0.5, range = 60 },')
check(keepComments and keepComments:find("-- Sounds: a test pack's.", 1, true) and keepComments:find("multi = {", 1, true),
	"adding a key lost the module's comments or other keys")

-- THE ENGINE'S MERGE (ReplicatedStorage.GlacierModules.SoundKeys, PACKS' SOUNDS), run for
-- real: SoundKeys is plain Lua, so it loads here with Roblox stubbed.
do
	local saved = { Instance = Instance, Enum = Enum, task = task, clamp = math.clamp, clear = table.clear, game = game, require = require }
	math.clamp = math.clamp or function(v, a, b) if v < a then return a elseif v > b then return b end return v end
	table.clear = table.clear or function(t) for k in pairs(t) do t[k] = nil end end
	Instance = { new = function()
		local e = { handlers = {} }
		e.Event = { Connect = function(_, f) table.insert(e.handlers, f) end }
		function e:Fire(...) for _, f in ipairs(self.handlers) do f(...) end end
		return e
	end }
	Enum = { Material = setmetatable({}, { __index = function(_, k) return "Material." .. k end }) }
	task = { spawn = function() end, defer = function(f) f() end }
	local folder = { children = {} }
	function folder:GetChildren() return self.children end
	local function pack(name, order, defs)
		local m = { Name = name, attrs = { Pack = name, Order = order }, defs = defs }
		function m:IsA(c) return c == "ModuleScript" end
		function m:GetAttribute(k) return self.attrs[k] end
		table.insert(folder.children, m)
	end
	game = { GetService = function(_, n)
		if n == "ReplicatedStorage" then return { FindFirstChild = function(_, x) if x == "PackSounds" then return folder end end } end
		return { IsServer = function() return true end }
	end }
	local realRequire = saved.require
	require = function(m) if type(m) == "table" and m.defs then return m.defs end return realRequire(m) end
	local chunk, err = loadfile(repo .. "/src/ReplicatedStorage/GlacierModules/SoundKeys.luau")
	check(chunk ~= nil, "SoundKeys did not load as plain Lua: " .. tostring(err))
	if chunk then
		local SK = chunk()
		-- PackB is added first but installed second: install order, not arrival, decides.
		pack("PackB", 2, { vault = { ids = { 111 } }, door_open = { ids = { 999 } } })
		pack("PackA", 1, { vault = { ids = { "rbxassetid://123", "nope" }, volume = 9 }, door_shut = { id = 456, replaces = true },
			echo = { ids = { 7 }, fallback = "nothing_here" } })
		SK.Refresh()
		check(SK.Owner.vault == "PackA", "the earlier-installed pack did not keep its key")
		check(SK.Defs.vault and SK.Defs.vault.volume == 4 and #SK.Defs.vault.ids == 1, "a pack's entry was not made safe (volume clamped, bad id dropped)")
		check(SK.Owner.door_open == "engine", "a pack took an engine key without replaces")
		check(SK.Owner.door_shut == "PackA" and SK.Defs.door_shut.fallback == "door_shut__engine"
			and SK.Owner.door_shut__engine == "engine", "replaces did not keep the engine's sound as the fallback")
		check(SK.Defs.echo and SK.Defs.echo.fallback == nil, "a fallback to no key was kept")
		local refused = 0
		for _, p in ipairs(SK.Problems) do if p.text:find("left out", 1, true) then refused = refused + 1 end end
		check(refused >= 2, "taken keys were not reported as left out")
		local before = #SK.Problems
		SK.Refresh()
		check(#SK.Problems == before and SK.Owner.door_shut == "PackA", "merging again did not give the same result")
	end
	Instance, Enum, task, game, require = saved.Instance, saved.Enum, saved.task, saved.game, saved.require
end

-- THE WEAPONS TAB: reading and rewriting a weapon module as text.
do
	-- What a pasted id is: an animation among the sounds is caught.
	do
		local AK = require("AssetKind")
		local asked = 0
		local infos = { [130364057923377] = { AssetTypeId = 24, Name = "ak47_ads" }, [111122223333] = { AssetTypeId = 3, Name = "click" }, [444455556666] = { AssetTypeId = 13, Name = "pic" }, [777788889999] = { AssetTypeId = 999, Name = "new" }, [555566667777] = { AssetTypeId = 61, Name = "wave" } }
		local savedService, savedEnum = game.GetService, Enum
		Enum = { InfoType = { Asset = 0 } }
		function game:GetService(n)
			if n ~= "MarketplaceService" then return savedService(self, n) end
			return { GetProductInfo = function(_, id) asked = asked + 1 return infos[id] or error("HTTP 404") end }
		end
		local slots = { viewmodelAnims = { "Fire", "Reload", "Aim" }, sounds = { "Fire", "Reload", "AimIn" } }
		local function refuse(id, field, slot) local kind, name = AK.Of(id) return AK.Refuse(kind, name, field, slot, slots) end
		local why, field, slot = refuse("rbxassetid://130364057923377", "sounds", "AimIn")
		check(why == 'That id is an animation ("ak47_ads"), not a sound. It goes under Animations, as Aim.' and field == "viewmodelAnims" and slot == "Aim", "AssetKind: an animation among the sounds: " .. tostring(why))
		check(refuse(130364057923377, "viewmodelAnims", "Aim") == nil and refuse(111122223333, "sounds", "AimIn") == nil, "AssetKind: each where it belongs is let by")
		check(asked == 2, "AssetKind: asked once for each, " .. asked)
		why, field, slot = refuse("111122223333", "viewmodelAnims", "Reload")
		check(why and field == "sounds" and slot == "Reload", "AssetKind: a sound among the animations goes by the same name")
		why, field, slot = refuse("130364057923377", "sounds", "Mine")
		check(why and field == "viewmodelAnims" and slot == nil, "AssetKind: a slot of their own has no other half")
		why, field = refuse("444455556666", "sounds", "Fire")
		check(why == 'That id is a decal ("pic"), not a sound.' and field == nil, "AssetKind: a picture goes nowhere: " .. tostring(why))
		why, field = refuse("555566667777", "viewmodelAnims", "Inspect")
		check(why == 'That id is an emote ("wave"), not an animation. It is made for R15: the Anims tab makes an R6 animation from it.' and field == nil, "AssetKind: an emote is sent to the Anims tab: " .. tostring(why))
		check(refuse("777788889999", "viewmodelAnims", "Fire") == nil and refuse("999900001111", "sounds", "Fire") == nil and AK.Of("junk") == nil, "AssetKind: what is not known is let by")
		game.GetService, Enum = savedService, savedEnum
	end
	local WS = require("WeaponSource")
	local compiles = function(text) return loadstring(text) ~= nil end
	for _, name in ipairs({ "ak47", "M4A1", "USP", "glock", "negev", "flintlock", "hellock", "Knife" }) do
		local text = read(repo .. "/docs/examples/Base/Weapons/" .. name .. ".luau")
		local p, why = WS.Parse(text or "")
		check(p ~= nil, name .. " did not parse: " .. tostring(why))
		if p then
			check(p.fields.magSize and p.fields.damage, name .. ": magSize or damage not found")
			check(p.fields.name, name .. ": name not found")
			local changed = WS.Set(text, "damage", "77")
			check(changed and WS.Get(changed, "damage") == "77", name .. ": damage was not rewritten")
			check(changed and compiles(changed), name .. ": the rewritten module does not compile")
			local added = WS.Set(text, "viewmodelOffset", WS.Literal({ 0.1, -0.2, 0, 0, 5, 0 }))
			check(added and WS.Get(added, "viewmodelOffset") == "CFrame.new(0.1, -0.2, 0) * CFrame.Angles(math.rad(0), math.rad(5), math.rad(0))",
				name .. ": a missing field was not added")
			check(added and compiles(added), name .. ": the module with a field added does not compile")
		end
	end
	local ak = read(repo .. "/docs/examples/Base/Weapons/ak47.luau")
	local p = WS.Parse(ak)
	check(p and p.fields["accuracy.base"] and WS.Get(ak, "accuracy.base") == "0.0025", "a nested field was not read")
	check(p and p.fields["recoil.scale"], "recoil.scale was not found")
	check(p and not p.fields["recoil.pattern.1"], "the scanner went deeper than one table")
	local eq = WS.Set(ak, "equipTime", "0.8")
	check(eq and eq:find("equipTime = 0.8,      -- seconds before you can fire after drawing", 1, true), "a comment after a value was not kept")
	local nested = WS.Set(ak, "accuracy.sway", "0.5")
	local np = nested and WS.Parse(nested)
	check(np and np.fields["accuracy.sway"] and WS.Get(nested, "accuracy.sway") == "0.5", "a field was not added inside its table")
	local tricky = 'local t = { "}" }\nreturn {\n\tname = "a}b", -- } a brace in a comment\n\tOnX = function(s) local a, b = 1, 2 return { a = a } end,\n\tdamage = 1\n}\n'
	local tp = WS.Parse(tricky)
	check(tp and tp.fields.damage and tp.fields.OnX and not tp.fields.a and not tp.fields.b, "strings, comments or a function body confused the reader")
	local t2 = WS.Set(tricky, "range", "50")
	check(t2 and t2:find("damage = 1,\n\trange = 50,\n}", 1, true), "a field was not added after one with no comma")
	check(t2 and compiles(t2), "the tricky module no longer compiles")
	local o = WS.ReadOffset(WS.Literal({ 1, 2, 3, 10, 20, 30 }))
	check(o and o[1] == 1 and o[5] == 20, "an offset did not read back")
	check(WS.Literal({ 0, 0, 0, 0, 0, 0 }) == "CFrame.identity" and WS.Literal({ 1, 0, 0, 0, 0, 0 }) == "CFrame.new(1, 0, 0)", "offsets are not written simply")
	for _, k in ipairs(WS.KINDS) do
		local src = WS.Template({ name = "Test_" .. k.key, kind = k.key, fireId = "rbxassetid://123" })
		local tp2 = WS.Parse(src)
		check(compiles(src), "the " .. k.key .. " template does not compile")
		check(tp2 and tp2.fields.damage and tp2.fields.viewmodelOffset and tp2.fields["sounds.Fire"], "the " .. k.key .. " template is missing fields")
		if k.melee then
			check(WS.Get(src, "magSize") == "math.huge" and not tp2.fields.ammoType, "a melee template has ammo")
		else
			check(WS.Get(src, "ammoType") == '"' .. k.ammoType .. '"', "the " .. k.key .. " template has the wrong ammo class")
		end
	end
	check(not WS.Parse(WS.Template({ name = "NoAmmo", kind = "rifle", ammoType = "none" })).fields.ammoType, "ammo none still wrote an ammoType")
	-- A pack's Ammo module.
	local owners = { ar = "engine", plasma = "OtherPack" }
	local c = WS.CheckAmmo({ key = "Plasma!", name = "", carry = "x", box = "5" }, owners, "TestPack")
	check(#c.errors >= 3, "a bad ammo class was not refused")
	c = WS.CheckAmmo({ key = "plasma", name = "Plasma", carry = "60", box = "20" }, owners, "TestPack")
	check(#c.errors == 1, "another pack's class was taken without Replace")
	c = WS.CheckAmmo({ key = "plasma", name = "Plasma", carry = "60", box = "20", replaces = true }, owners, "TestPack")
	check(#c.errors == 0 and c.def.replaces == true, "Replace did not allow taking it over")
	c = WS.CheckAmmo({ key = "slug", name = "Slugs", carry = "24", box = "40" }, owners, "TestPack")
	check(#c.errors == 1, "a box bigger than carry was allowed")
	c = WS.CheckAmmo({ key = "slug", name = "Slugs", carry = "24", box = "6" }, owners, "TestPack")
	local a1 = WS.Upsert("", "slug", WS.AmmoEntry(c.def), WS.AMMO_TEMPLATE)
	check(a1 and compiles(a1) and WS.Get(a1, "slug"), "an ammo class was not written into a new Ammo module")
	local a2 = WS.Upsert(a1, "slug", WS.AmmoEntry({ name = "Slugs", short = "SL", carry = 30, box = 6 }), WS.AMMO_TEMPLATE)
	check(a2 and select(2, a2:gsub("slug =", "")) == 1 and WS.Get(a2, "slug"):find("carry = 30", 1, true), "an ammo class was not changed in place")
	-- An animation's or sound's id set inside its entry (the rest kept),
	-- one added, one taken out; the module still loads.
	local media = "local Name = \"x\"\nreturn {\n\tviewmodelAnims = {\n\t\tIdle = { id = \"rbxassetid://111\", looped = true },\n\t\tFire = { id = \"rbxassetid://222\", priority = Enum.AnimationPriority.Action3 },\n\t},\n\tsounds = {\n\t\tFire = { id = \"rbxassetid://333\", volume = 0.7, netKey = \"fire_\"..Name },\n\t},\n}\n"
	local mk = function(lit) return "{ id = " .. lit .. ", looped = false }" end
	local m1 = WS.SetEntryId(media, "viewmodelAnims.Fire", "rbxassetid://999", mk)
	check(m1 and m1:find('Fire = { id = "rbxassetid://999", priority', 1, true), "WeaponSource.SetEntryId: an id is set and the rest kept")
	local m2 = m1 and WS.SetEntryId(m1, "viewmodelAnims.Charge", "rbxassetid://555", mk)
	check(m2 and m2:find('Charge = { id = "rbxassetid://555", looped = false },', 1, true), "WeaponSource.SetEntryId: a missing entry is added")
	local m3 = m2 and WS.SetEntryId(m2, "sounds.Fire", "rbxassetid://888", mk)
	check(m3 and m3:find('id = "rbxassetid://888", volume = 0.7, netKey = "fire_"..Name', 1, true), "WeaponSource.SetEntryId: a sound's id is set")
	local m4 = m3 and WS.Remove(m3, "viewmodelAnims.Idle")
	-- Alt fire's button (BulletScopeTools): nothing, aim, scope, never, nothing.
	do
		local gun = 'return {\n\tdamage = 15,\n\tfireRate = 70,\n}\n'
		local a1 = WS.Set(gun, "ads", "{ zoom = 60, time = 0.2, sensitivity = 0.8 }")
		local t1 = a1 and loadstring(a1)()
		check(t1 and t1.ads.zoom == 60 and t1.damage == 15, "ads is added to a gun")
		local a2 = WS.Set(a1, "ads.distance", "1.1")
		check(a2 and loadstring(a2)().ads.distance == 1.1, "and a number put in it")
		local a3 = WS.Remove(WS.Set(a2, "scope", "{ zoom = { 40 } }"), "ads")
		local t3 = a3 and loadstring(a3)()
		check(t3 and t3.ads == nil and t3.scope.zoom[1] == 40, "a scope in its place")
		local a4 = WS.Set(WS.Remove(a3, "scope"), "ads", "false")
		check(a4 and loadstring(a4)().ads == false and WS.Get(a4, "ads") == "false", "never")
		check(loadstring(WS.Set(a4, "ads", "{ zoom = 60 }"))().ads.zoom == 60 and loadstring(WS.Remove(a4, "ads"))().ads == nil, "and back")
	end
	check(m4 and not m4:find("Idle", 1, true), "WeaponSource.Remove: the entry's line is gone")
	local loadedMedia = m4 and loadstring((m4:gsub("Enum%.AnimationPriority%.Action3", "3")))
	check(loadedMedia and type(loadedMedia()) == "table", "WeaponSource: the module still loads after the media edits")
	-- Three deep (a rocket's blast): changed, and made with its tables.
	local rocket = "return {\n\tdamage = 30,\n\tprojectile = {\n\t\tspeed = 170,\n\t\texplode = { grade = \"large\", damage = 140 },\n\t},\n}\n"
	local r1 = WS.Set(rocket, "projectile.explode.damage", "900")
	r1 = r1 and WS.Set(r1, "projectile.explode.radius", "24")
	local r1t = r1 and loadstring(r1)()
	check(r1t and r1t.projectile.explode.damage == 900 and r1t.projectile.explode.radius == 24
		and r1t.projectile.explode.grade == "large" and r1t.projectile.speed == 170 and r1t.damage == 30,
		"WeaponSource.Set: a field three deep is changed, and one added beside it")
	local r2 = WS.Set("return {\n\tdamage = 30,\n}\n", "projectile.explode.damage", "50")
	local r2t = r2 and loadstring(r2)()
	check(r2t and r2t.projectile.explode.damage == 50 and r2t.damage == 30, "WeaponSource.Set: its tables are made when missing")
	check(WS.Set("return {\n\tprojectile = { explode = true },\n}\n", "projectile.explode.damage", "50") == nil,
		"WeaponSource.Set: a plain value is not turned into a table")
	-- A recoil pattern written back, at the field's indent, and still read.
	local akText = read(repo .. "/docs/examples/Base/Weapons/ak47.luau")
	local indent = WS.IndentOf(akText, "recoil.pattern")
	check(indent == "\t\t", "WeaponSource.IndentOf: recoil.pattern's indent")
	local withPattern = WS.Set(akText, "recoil.pattern", WS.PatternLiteral({ { 0, 0 }, { 0, 1.25 }, { 0.333, 2.5 }, { -0.5, 3 } }, indent))
	check(withPattern and compiles(withPattern) and WS.Get(withPattern, "recoil.pattern"):find("Vector2.new(0.33, 2.5),", 1, true),
		"WeaponSource.PatternLiteral: a pattern is written and compiles")
	local sniper = WS.Template({ name = "Sniper", kind = "sniper" })
	check(WS.Get(sniper, "recoil.firstShotKick") == "3", "WeaponSource.Template: a sniper kicks on its first shot")
	-- Every item kind writes a module that compiles, with and without the
	-- survival block.
	for _, k in ipairs(WS.ITEM_KINDS) do
		for _, surv in ipairs({ false, true }) do
			local src = WS.ItemTemplate({ name = "Test_" .. k.key, kind = k.key, survival = surv, heal = 30, class = "rogue", gearSlot = "head" })
			check(compiles(src), ("the %s item template does not compile (survival %s)"):format(k.key, tostring(surv)))
		end
	end
	check(WS.Get(WS.ItemTemplate({ name = "Hood", kind = "gear", class = "healer", gearSlot = "head" }), "gear.slot") == '"head"',
		"WeaponSource.ItemTemplate: gear is worn where it says")
	-- The charge kind writes a charge weapon.
	local railgun = WS.Template({ name = "Railgun", kind = "charge" })
	check(WS.Get(railgun, "fireMode") == "\"charge\"" and WS.Get(railgun, "charge.time") ~= nil,
		"WeaponSource.Template: the charge kind sets fireMode and charge")

	-- BULLETS AND SCOPES in new weapons.
	local sniperSrc = WS.Template({ name = "Longshot", kind = "sniper" })
	check(compiles(sniperSrc) and WS.Get(sniperSrc, "bullet.speed") == "3200" and WS.Get(sniperSrc, "scope.overlay") == "true",
		"WeaponSource.Template: a sniper flies fast and has a scope with an overlay")
	local rifleSrc = WS.Template({ name = "Carbine", kind = "rifle" })
	check(WS.Get(rifleSrc, "bullet.speed") == "2400" and WS.Get(rifleSrc, "scope") == nil,
		"WeaponSource.Template: a rifle flies and has no scope")
	check(WS.Get(WS.Template({ name = "Shiv", kind = "melee" }), "bullet") == nil, "WeaponSource.Template: a blade has no bullet")
	local scoped = WS.Set(rifleSrc, "scope.zoom", "{ 55 }")
	check(scoped and compiles(scoped) and WS.Get(scoped, "scope.zoom") == "{ 55 }", "a scope added to a weapon with none")

	-- ARMOUR, SETS, RECIPES.
	local rows = { { "rogue", "damage", 0.1 }, { "all", "speed", 0.05 }, { "rogue", "stealth", 100 }, { "healer", "heal", "x" } }
	local bonus = WS.BonusLiteral(rows)
	check(bonus == "{ all = { speed = 0.05 }, rogue = { damage = 0.1, stealth = 100 } }",
		"WeaponSource.BonusLiteral: grouped by class, `all` first, junk left out (got " .. tostring(bonus) .. ")")
	local back = WS.ParseBonuses(bonus)
	check(#back == 3, "WeaponSource.ParseBonuses: reads its own output back")
	local ids = WS.AssetIds("123, rbxassetid://456  https://www.roblox.com/catalog/789/Cool-Hat")
	check(#ids == 3 and ids[1] == 123 and ids[2] == 456 and ids[3] == 789, "WeaponSource.AssetIds: numbers, rbxassetid and catalog links")
	local look = WS.LookLiteral({ shirt = 11, accessories = { 22, 33 } })
	check(look == "{ shirt = { 11 }, accessories = { 22, 33 } }", "WeaponSource.LookLiteral: " .. tostring(look))
	check(WS.LookLiteral({ accessories = {} }) == nil, "WeaponSource.LookLiteral: nothing for an empty look")
	local parsedLook = WS.ParseLook(look)
	check(parsedLook.shirt == 11 and #parsedLook.accessories == 2, "WeaponSource.ParseLook: reads a look back")
	local armour = WS.ArmourTemplate({ name = "Test_Helm", slot = "head", set = "Tester", bonuses = rows,
		look = { pants = 5, accessories = { 6 } }, survival = true, description = "A \"test\" helm" })
	check(compiles(armour), "WeaponSource.ArmourTemplate does not compile")
	check(WS.Get(armour, "gear.slot") == '"head"' and WS.Get(armour, "gear.set") == '"Tester"',
		"WeaponSource.ArmourTemplate: slot and set")
	check(compiles(WS.ArmourTemplate({ name = "Bare", slot = "legs", bonuses = {} })), "an armour piece with no bonuses or look compiles")
	-- A recipe into an item that has a survival block, and into one that has none.
	local recipe = WS.RecipeLiteral({ station = "Workbench", count = 2, inputs = { { "ScrapMetal", 3 }, { "Tape", 1 }, { "", 2 } } })
	check(recipe == '{ station = "Workbench", inputs = { { "ScrapMetal", 3 }, { "Tape", 1 } }, count = 2 }',
		"WeaponSource.RecipeLiteral: " .. recipe)
	local r = WS.ParseRecipe(recipe)
	check(r.station == "Workbench" and r.count == 2 and #r.inputs == 2 and r.inputs[1][2] == 3, "WeaponSource.ParseRecipe: reads it back")
	local withSurvival = WS.Set(armour, "survival.recipe", recipe)
	check(withSurvival and compiles(withSurvival) and WS.Get(withSurvival, "survival.recipe") == recipe,
		"a recipe goes into an existing survival block")
	local bare = WS.ArmourTemplate({ name = "Bare", slot = "legs", bonuses = {} })
	local withNew = WS.Set(bare, "survival.recipe", recipe)
	check(withNew and compiles(withNew) and WS.Get(withNew, "survival.recipe") == recipe,
		"a recipe into an item with no survival block makes one")
	-- Sets: written, read back, and Entropy's own module reads.
	local sets = WS.Upsert("", "Tester", WS.SetEntry({ id = "Tester", name = "The Tester", pieces = { "Test_Helm", "Bare" },
		bonuses = { { "melee", "damage", 0.2 } }, description = "Twenty \"percent\"" }), WS.SETS_TEMPLATE)
	check(sets and compiles(sets), "WeaponSource.SetEntry into an empty ArmorSets module compiles")
	local readBack = sets and WS.ReadSets(sets) or {}
	check(#readBack == 1 and readBack[1].name == "The Tester" and #readBack[1].pieces == 2 and #readBack[1].bonuses == 1
		and readBack[1].description == 'Twenty "percent"', "WeaponSource.ReadSets: reads a set back")
	local entropySets = read(repo .. "/" .. (packAt("Entropy_Station") or "src/ServerStorage/Packs/Entropy_Station") .. "/ArmorSets.luau")
	local esets = entropySets and WS.ReadSets(entropySets) or {}
	check(#esets == 5 or not packAt("Entropy_Station"), "WeaponSource.ReadSets: Entropy Station's five sets (got " .. #esets .. ")")
	-- The plugin's class keys are the engine's (ReplicatedStorage.GlacierModules.Classes.KEYS).
	local classesSrc = read(repo .. "/src/ReplicatedStorage/GlacierModules/Classes.luau") or ""
	local keysBlock = classesSrc:match("Classes%.KEYS = (%b{})") or ""
	for class, list in pairs(WS.CLASS_KEYS) do
		for _, key in ipairs(list) do
			local block = keysBlock:match(class .. "%s*=%s*(%b{})") or ""
			check(block:find("%f[%w]" .. key .. "%s*="), ("WeaponSource.CLASS_KEYS: %s.%s is not in Classes.KEYS"):format(class, key))
		end
	end
end

for _, f in ipairs(failures) do print("FAIL: " .. f) end
print(("plugin code helpers: %d facade members, %d signals, %d cvars, %d sound keys, %d snippets -- %d failures"):format(
	count(index.members), count(index.signals), count(index.cvars), count(index.sounds), #Snippets.LIST, #failures))
os.exit(#failures == 0 and 0 or 1)
