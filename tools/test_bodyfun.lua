-- tools/test_bodyfun.lua: the dead, for fun (GlacierModules/BodyFun): what
-- may be set, and whose bodies it is for. Run by tools/check_place.py.
--   lua5.1 tools/test_bodyfun.lua <repo root>
local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
math.clamp = function(v, a, b) return math.max(a, math.min(b, v)) end
local attrs = {}
workspace = { GetAttribute = function(_, k) return attrs[k] end }
local Fun = dofile(root .. "/src/ReplicatedStorage/GlacierModules/BodyFun.luau")
check(Fun.Clean("knockback", 10) == 10 and Fun.Clean("knockback", 999) == 25, "within reason")
check(Fun.Clean("knockback", 1) == nil and Fun.Clean("knockback", "x") == nil and Fun.Clean("voices", 0 / 0) == nil, "nothing, for nothing")
check(Fun.Clean("float", true) == true and Fun.Clean("float", 3) == true and Fun.Clean("float", false) == nil and Fun.Clean("disco") == nil, "on or off")
local zombie, player = { Parent = { Name = "NPCs" } }, { Parent = { Name = "12345RawBody" } }
check(Fun.For(zombie) == nil, "nothing on: nothing looked at")
attrs.Fun_float, attrs.Fun_knockback = true, 10
local on = Fun.For(zombie)
check(on and on.float == true and on.knockback == 10 and on.disco == nil, "what is on")
check(Fun.For(player) == nil, "never a player's own body")
-- Everything there is to turn on is drawn, and everything a card turns on is there.
local function read(p) local f = assert(io.open(root .. "/src/" .. p)) local s = f:read("*a") f:close() return s end
local ragdoll = read("ServerScriptService/Glacier1/Player/Ragdoll.luau") .. read("ServerScriptService/Glacier1/Player/init.client.luau")
for _, what in ipairs(Fun.ALL) do
	if what ~= "voices" then check(ragdoll:find("%." .. what .. "%f[%W]"), what .. " is drawn (Player)") end
end
check(read("ServerScriptService/Glacier1/NPCServer.server.luau"):find("Fun_voices", 1, true) or read("ServerScriptService/Glacier1/NPCServer.server.luau"):find('Get("voices")', 1, true), "voices are heard (NPCServer)")
print(("bodyfun: %d checks, %d failed"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
