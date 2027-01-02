-- tools/pack_there.lua: whether a pack is in this folder and where, for a test of the
-- engine that looks at a pack too. Glacier by itself has none; joined with a pack
-- (tools/packs.py) that part of the test runs:
--
--   local pack = dofile((arg[1] or ".") .. "/tools/pack_there.lua")
--   if pack("Zombies") then read(pack("Zombies") .. "/Sounds.luau") end
--
-- "src/ServerStorage/Packs/<name>", or for a game in a pack of games (GlacierModules/
-- PackTree) "src/ServerStorage/Packs/<pack>/Games/<name>"; false when there is none.

local root = (arg[1] or ".") .. "/"
local PACKS = "src/ServerStorage/Packs/"
local found = {}

local function has(at)
	local f = io.open(root .. at .. "/PackInfo.luau")
	if f then f:close() end
	return f ~= nil
end

return function(name)
	if found[name] == nil then
		found[name] = has(PACKS .. name) and PACKS .. name or false
		if not found[name] then
			local list = io.popen('ls -d "' .. root .. PACKS .. '"*/Games/' .. name .. " 2>/dev/null")
			for line in list and list:lines() or function() end do
				local at = line:match("(src/ServerStorage/Packs/.+)$")
				if at and has(at) then found[name] = at end
			end
			if list then list:close() end
		end
	end
	return found[name]
end
