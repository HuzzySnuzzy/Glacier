-- tools/test_wallpush.lua: a gun against a wall is pushed back, lowered and blocked; a blade
-- is not (GlacierModules/WallPush). Run by tools/check_place.py; prints FAIL: lines.
--   lua5.1 tools/test_wallpush.lua <repo root>
local root = arg[1] or "."
local W = dofile(root .. "/src/ReplicatedStorage/GlacierModules/WallPush.luau")
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end

local gun, pick, bat = { range = 500 }, { slot = "melee", range = 7 }, { range = 5.5 }
check(not W.IsBlade(gun) and not W.IsBlade({}) and not W.IsBlade(nil), "guns")
check(W.IsBlade(pick) and W.IsBlade(bat), "blades, by slot or by reach")

local push, lower, blocked = W.Place(gun, 0, 1.5, 0.6)
check(push == 0 and lower == 0 and not blocked, "nothing in the way")
push, lower, blocked = W.Place(gun, 0.4, 1.5, 0.6)
check(push == 0.4 and lower == 0 and not blocked, "a little: only back")
push, lower, blocked = W.Place(gun, 0.95, 1.5, 0.6)
check(push == 0.95 and lower > 0.2 and lower < 0.8 and blocked, "further: lowered and blocked")
push, lower, blocked = W.Place(gun, 1.5, 1.5, 1)
check(push == 1.5 and lower == 1 and not blocked, "wp_wallBlock 1: it fires whatever")
local last = 0
for i = 0, 100 do
	local _, l = W.Place(gun, i / 100 * 1.5, 1.5, 0.6)
	check(l >= last and l - last < 0.03, "lowered smoothly")
	last = l
end
for i = 0, 100 do
	push, lower, blocked = W.Place(pick, i / 100 * 3, 1.5, 0.6)
	check(push <= W.BLADE and lower == 0 and not blocked, "a pick at the ice swings, " .. i)
end
check(W.Place(gun, nil, nil, nil) == 0, "nonsense is held in")
-- What the screen uses is this, and not a rule of its own.
local f = assert(io.open(root .. "/src/ServerScriptService/Glacier1/Player/Visuals.luau"))
local src = f:read("*a") f:close()
check(src:find("State.gunBlocked = blocked", 1, true) and src:find("WallPush.Place(", 1, true), "Player/Visuals goes by it")
print(("wall push: %d checks, %d failed"):format(n, bad))
