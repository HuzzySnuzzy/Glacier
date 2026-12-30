-- tools/test_ceilings2.lua: the other half of tools/test_ceilings.lua: dives, water, tricks,
-- ice, belts, slides and terrain, on the ceiling. Run by tools/check_place.py.
--
--   lua5.1 tools/test_ceilings2.lua <repo root>

local root = arg[1] or "."
arg = { [0] = arg[0], root, "over", "2" }
dofile(root .. "/tools/test_movement.lua")
