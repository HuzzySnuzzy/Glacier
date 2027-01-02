-- tools/test_mapclean.lua: the map cleaned between two rounds
-- (Glacier.CleanMap): that everything MapServer and Player/MapClean ask to be
-- cleared is there to be asked, that one that fails does not keep the rest from
-- it, and that no body stands up, nobody alive is swept away, as it is done.
--   lua5.1 tools/test_mapclean.lua .

local root = arg[1] or "."
local packAt = dofile((arg[1] or ".") .. "/tools/pack_there.lua")
local fails = 0
local function check(ok, what) if not ok then fails = fails + 1 print("FAIL: " .. what) end end
local function read(path)
	local f = assert(io.open(root .. "/src/" .. path, "r"), path)
	local s = f:read("*a") f:close()
	return s
end
local G1 = "ServerScriptService/Glacier1/"

-- A function out of a script, run on its own.
local function lift(source, head, env)
	local from = assert(source:find(head, 1, true), "no " .. head)
	local to = assert(source:find("\nend\n", from, true), "no end of " .. head)
	local text = source:sub(from, to + 3):gsub("(%w+) %+= ", "%1 = %1 + ")
	local fn = assert(loadstring(text))
	setfenv(fn, setmetatable(env, { __index = _G }))
	fn()
end

-- ---- the server's: every one it asks for is there --------------------------
local map = read(G1 .. "MapServer.server.luau")
local OWNERS = {
	WeaponServer = "WeaponServer", Grenades = "GrenadeServer", Drops = "WeaponDropServer", NPC = "NPCServer",
	Props = "PropServer", Movers = "MoverServer", Ammo = "AmmoServer", Triggers = "TriggerServer",
}
local asked = 0
for owner, verb in map:gmatch('\ttidy%("(%w+)", "(%w+)"%)') do
	asked = asked + 1
	local s = OWNERS[owner] and read(G1 .. OWNERS[owner] .. ".server.luau")
	check(s ~= nil, "nobody is known to keep Registry." .. owner)
	if s then
		check(s:find("Registry." .. owner .. " = ", 1, true) ~= nil, owner .. " is not in the Registry")
		check(s:find("\n\t" .. verb .. " = function", 1, true) or s:find("function API." .. verb .. "()", 1, true)
			or s:find("function " .. owner .. "." .. verb .. "()", 1, true), owner .. " has no " .. verb)
	end
end
check(asked == 8, "eight things to put right on the server: " .. asked)
check(map:find("if removed then\n\t\tsweep()", 1, true) ~= nil, "another map is swept too")
if packAt("Multiplayer") then
local core = read(packAt("Multiplayer"):sub(5) .. "/Gamemodes/TeamDeathmatch/Core/init.luau")
local kick = core:match("function Match:kickoff%(seconds%)(.-)\nend\n")
check(kick and kick:find("G.CleanMap", 1, true) and kick:find("G.CleanMap", 1, true) < kick:find("self:spawn(", 1, true),
	"every round and match starts on a clean map, cleaned before anyone is back in")
end

-- ---- the dead, and only them ------------------------------------------------
local function body(attrs, kids)
	local b = { attrs = attrs or {}, kids = kids or {} }
	function b:GetAttribute(k) return self.attrs[k] end
	function b:GetChildren() return self.kids end
	function b:FindFirstChild(n) return self[n] end
	function b:Destroy() self.gone = true self.Parent = nil end
	return b
end
do
	local function hull(npc, dead) return setmetatable({ Puppet = body({ NPC = npc, Dead = dead }) }, { __index = body() }) end
	local corpse, alive, dying, prop = hull("bot", true), hull("bot", false), hull("bot", true), body()
	local API = {}
	lift(read(G1 .. "NPCServer.server.luau"), "function API.ClearDead()",
		{ API = API, folder = body(nil, { corpse, alive, dying, prop }), live = { [alive.Puppet] = {}, [dying.Puppet] = {} } })
	check(API.ClearDead() == 1 and corpse.gone and not alive.gone and not dying.gone and not prop.gone, "the dead one's body, no other")
end

-- ---- each screen's -----------------------------------------------------------
local calls, warned = {}, {}
local modules = {}
local env = {
	game = { GetService = function() return { FindFirstChild = function() return nil end } end },
	script = { Parent = { WaitForChild = function(_, n) return n end } },
	warn = function(s) table.insert(warned, s) end,
	require = function(n) return modules[n] end,
}
local source = read(G1 .. "Player/MapClean.luau")
local n = 0
for name, fn in source:gmatch('{ "(%w+)", "(%w+)" }') do
	n = n + 1
	check(read(G1 .. "Player/" .. name .. ".luau"):find("\nfunction " .. name .. "." .. fn .. "()", 1, true) ~= nil,
		name .. " has no " .. fn)
	modules[name] = { [fn] = function() table.insert(calls, name) if name == "Gore" then error("no") end end }
end
check(n == 6, "six things to clear on a screen: " .. n)
local chunk = assert(loadstring(source))
setfenv(chunk, setmetatable(env, { __index = _G }))
local MapClean = chunk()
MapClean.Now()
check(#calls == n and #warned == 1 and warned[1]:find("Gore", 1, true), "one that fails says so and stops nothing")
local client = read(G1 .. "Player/init.client.luau")
check(client:find("require(script.MapClean).Init", 1, true) ~= nil, "nothing listens for it")
check(map:find('EnsureRemote("MapCleanFX"', 1, true) and source:find('WaitForChild("MapCleanFX"', 1, true), "both mean the same remote")

-- Ragdolls: the body one stood for stays hidden while it is dead.
do
	local records, order, shown = {}, {}, {}
	local function rag(name, dead, limp)
		local original = body({ Dead = dead })
		function original:GetAttributeChangedSignal() return { Once = function(_, f) original.onAlive = f end } end
		local model = body() model.Parent = true
		local rec = { original = original, model = model, limp = limp, name = name }
		table.insert(order, rec)
		return rec
	end
	local killed, revived, stunned = rag("killed", true, false), rag("revived", false, false), rag("stunned", false, true)
	local gib, other = body(), body()
	gib.Name, other.Name = "Gib", "Model"
	local Ragdoll = { Folder = function() return body(nil, { gib, other }) end }
	lift(read(G1 .. "Player/Ragdoll.luau"), "function Ragdoll.Clear()", {
		Ragdoll = Ragdoll, order = order, queue = {},
		forget = function(rec) for i, r in ipairs(order) do if r == rec then table.remove(order, i) break end end end,
		unhide = function(rec) shown[rec.name] = true end,
	})
	Ragdoll.Clear()
	check(killed.model.gone and revived.model.gone and not stunned.model.gone, "every body on the ground, not one alive and only limp")
	check(#order == 1 and order[1] == stunned, "and only that one is still kept")
	check(not shown.killed and shown.revived, "a dead body does not stand up as its ragdoll goes")
	killed.original.onAlive()
	check(shown.killed, "but shows again if it is ever brought back")
	check(gib.gone and not other.gone, "what came off them too")
end

if fails == 0 then print("ok") end
os.exit(fails == 0 and 0 or 1)
