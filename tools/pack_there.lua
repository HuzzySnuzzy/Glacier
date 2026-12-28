-- tools/pack_there.lua: whether a pack is in this folder, for a test of the engine that
-- looks at a pack too. Glacier by itself has none; joined with a pack (tools/packs.py)
-- that part of the test runs:
--
--   local there = dofile(root .. "/tools/pack_there.lua")
--   if there("Zombies") then ... end

return function(name)
	local f = io.open((arg[1] or ".") .. "/src/ServerStorage/Packs/" .. name .. "/PackInfo.luau")
	if f then f:close() end
	return f ~= nil
end
