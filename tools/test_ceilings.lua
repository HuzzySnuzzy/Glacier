-- tools/test_ceilings.lua: upside down (GlacierModules/UpsideDown, Player/Flip): the checks
-- of tools/test_movement.lua on walls, stairs, ramps, slopes, crouching and lying down, on
-- the ceiling. The rest of them: tools/test_ceilings2.lua, side by side with this one.
-- Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_ceilings.lua <repo root>

local root = arg[1] or "."
arg = { [0] = arg[0], root, "over", "1" }
dofile(root .. "/tools/test_movement.lua")
