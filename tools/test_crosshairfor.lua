-- What gets a crosshair (GlacierModules/CrosshairFor), tried without Roblox:
--   lua5.1 tools/test_crosshairfor.lua .
local root = arg[1] or "."
local For = dofile(root .. "/src/ReplicatedStorage/GlacierModules/CrosshairFor.luau")
local bad, n = 0, 0
local function ok(v, what)
	n = n + 1
	if not v then bad = bad + 1 print("FAIL: " .. what) end
end

ok(For.Held({ slot = "primary", fireRate = 600, range = 500 }) == true, "a rifle")
ok(For.Held({ fireRate = 70, range = 120, pellets = 8 }) == true, "a shotgun")
ok(For.Held({ kind = "weapon" }) == true, "a weapon by its kind, no range said")
ok(For.Held({ slot = "utility", throwable = { fuse = 3 } }) == true, "a grenade")

ok(For.Held(nil) == false, "empty hands")
ok(For.Held({ slot = "melee", fireRate = 90, range = 5.5 }) == false, "a bayonet")
ok(For.Held({ slot = "melee", fireRate = 90 }) == false, "a blade with no range said")
ok(For.Held({ slot = "any", fireRate = 100, range = 5 }) == false, "fists (Non)")
ok(For.Held({ slot = "any", fireRate = 60, range = 6, shield = { block = 1 } }) == false, "the shield")
ok(For.Held({ useTime = 1 }) == false, "a bandage")
ok(For.Held({ name = "Plank" }) == false, "a plank")

ok(For.Held({ slot = "melee", fireRate = 90, range = 5, crosshair = true }) == true, "a blade that asks for one")
ok(For.Held({ slot = "primary", fireRate = 600, crosshair = false }) == false, "a gun that wants none")
ok(For.Held(nil, true) == true and For.Held({ slot = "melee", range = 5 }, true) == true, "a grenade on its way out of any hand")
ok(For.Held({ slot = "melee", range = 5 }, false) == false, "and none after it")

-- The packs' own, as they are written.
local function field(path, name)
	local f = assert(io.open(root .. "/" .. path)) local s = f:read("*a") f:close()
	s = s:gsub("%-%-[^\n]*", "")
	return s:match("[\n{,]%s*" .. name .. "%s*=%s*\"?([%w%._]+)")
end
local W = "src/ServerStorage/Packs/"
local B = "docs/examples/Base/Weapons/"
local there = dofile((arg[1] or ".") .. "/tools/pack_there.lua")
for path, want in pairs({
	[B .. "ak47.luau"] = true, [B .. "USP.luau"] = true, [B .. "negev.luau"] = true, [B .. "flintlock.luau"] = true,
	[B .. "Knife.luau"] = false, [B .. "Non.luau"] = false,
	[W .. "Entropy_Station/Weapons/MendingWand.luau"] = true, [W .. "Entropy_Station/Weapons/ThrowingKnife.luau"] = true,
	[W .. "Entropy_Station/Weapons/PipeClub.luau"] = false, [W .. "Zombies/Weapons/ZombieShield.luau"] = false,
}) do if there(path:match("^" .. W .. "([^/]+)") or "") or path:sub(1, #B) == B then
	local s = { slot = field(path, "slot"), range = tonumber(field(path, "range")), fireRate = tonumber(field(path, "fireRate")) }
	ok(s.fireRate ~= nil, path .. " read")
	ok(For.Held(s) == want, path)
end end

print(("crosshairfor: %d checks, %d bad"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
