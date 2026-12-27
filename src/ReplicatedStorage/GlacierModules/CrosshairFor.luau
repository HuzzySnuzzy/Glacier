-- ModuleScript: ReplicatedStorage.GlacierModules.CrosshairFor
-- Whether what is in your hands gets a crosshair: only something you AIM.
--
--   a gun, a wand, anything that shoots     yes
--   a grenade, held or being thrown         yes
--   a blade, a club, fists, a shield        no (slot = "melee", or a range
--                                           under 20 studs: they reach, not aim)
--   an apple, a plank, nothing at all       no
--
-- A weapon's module may say otherwise: `crosshair = true` or `false`.
--
-- Plain Lua 5.1, so tools/test_crosshairfor.lua runs it outside Roblox.

local CrosshairFor = {}

local REACH = 20   -- studs: under this it is swung, not aimed (Classes, BulletPath)

-- stats: the held item's module, or nil for empty hands. throwing: a grenade
-- is on its way out of your hand, whatever else you carry (State.throwBusy).
function CrosshairFor.Held(stats, throwing)
	if throwing == true then return true end
	if type(stats) ~= "table" then return false end
	if type(stats.crosshair) == "boolean" then return stats.crosshair end
	if type(stats.throwable) == "table" then return true end
	if stats.shield ~= nil or stats.slot == "melee" then return false end
	if (tonumber(stats.range) or 500) < REACH then return false end
	return stats.kind == "weapon" or type(stats.fireRate) == "number"
end

return CrosshairFor
