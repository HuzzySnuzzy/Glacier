-- tools/test_packapi.lua: which Glacier goes with which pack (GlacierModules/Version),
-- outside Roblox. Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_packapi.lua <repo root>

local root = arg[1] or "."
local Version = dofile(root .. "/src/ReplicatedStorage/GlacierModules/Version.luau")
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
local function suits(need, have) local ok, why = Version.Suits(need, have) return ok, why or "" end

check(Version.Read(Version.NUMBER) ~= nil and string.match(Version.NUMBER, "^%d+%.%d+%.%d+$"), "this one's number is one")
check(suits(nil, "1.2.0"), "a pack that does not say goes with any")
for _, need in ipairs({ "1.2.0", "1.2", "1.1.9", "1.0", "1", 1.2, " 1.2.0 ", "v1.2.0" }) do check(suits(need, "1.2.0"), tostring(need) .. " goes with 1.2.0") end
for _, need in ipairs({ "1.2.1", "1.3", "1.10.0", "2.0" }) do
	local ok, why = suits(need, "1.2.0")
	check(ok == false and string.find(why, "or newer", 1, true) and string.find(why, tostring(need), 1, true) and string.find(why, "1.2.0", 1, true), need .. " is too new for 1.2.0: " .. why)
end
check(suits("1.9.9", "1.10.0"), "9 comes before 10")
local ok, why = suits("1.2.0", "2.0.0")
check(ok == false and string.find(why, "made for Glacier 1.2.0", 1, true), "one of an older major: " .. why)
for _, need in ipairs({ "soon", "", "1.x", {}, true }) do
	ok, why = suits(need, "1.2.0")
	check(ok == false and string.find(why, "not a version", 1, true), tostring(need) .. " is no version: " .. why)
end
print(("pack versions: %d checks, %d bad"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
