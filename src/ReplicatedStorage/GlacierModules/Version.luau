-- ModuleScript: ReplicatedStorage/GlacierModules/Version
-- WHICH GLACIER THIS IS, and whether a pack goes with it.
--
--   Version.NUMBER            "major.minor.patch" (Glacier.Version, `version`)
--   Version.Suits(need)       true; or false and why, in words for a person
--
-- A pack says in its PackInfo the oldest Glacier it works with:
--
--   Glacier = "1.2.0",
--
-- and is not installed on an older one (PackServer), nor on another major one: a new
-- first number means that something packs used has changed or gone. What to raise:
--   patch   nothing a pack could notice
--   minor   something new for packs; what there was works as before
--   major   something packs could use is gone, or works another way
--
-- Plain Lua: tools/test_packapi.lua runs it, tools/pack_api.py reads NUMBER.

local Version = {}

Version.NUMBER = "1.10.1"

-- "1.2", "1.2.3" or 1.2: { 1, 2, 3 }. Nil when it is not one.
function Version.Read(v)
	if type(v) ~= "string" and type(v) ~= "number" then return nil end
	local a, b, c = string.match(tostring(v), "^%s*v?(%d+)%.?(%d*)%.?(%d*)%s*$")
	if not a then return nil end
	return { tonumber(a), tonumber(b) or 0, tonumber(c) or 0 }
end

function Version.Suits(need, have)
	if need == nil then return true end
	have = have or Version.NUMBER
	local want, is = Version.Read(need), Version.Read(have)
	if not want then return false, ("its PackInfo says Glacier = %s, which is not a version (\"1.2.0\")"):format(tostring(need)) end
	if want[1] < is[1] then
		return false, ("it was made for Glacier %s, and this is %s: get a newer version of the pack"):format(tostring(need), tostring(have))
	end
	for i = 1, 3 do
		if want[i] > is[i] then
			return false, ("it needs Glacier %s or newer, and this is %s: update Glacier"):format(tostring(need), tostring(have))
		elseif want[i] < is[i] then
			return true
		end
	end
	return true
end

return Version
