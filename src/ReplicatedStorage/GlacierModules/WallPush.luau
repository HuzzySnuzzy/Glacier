-- ModuleScript: ReplicatedStorage.GlacierModules.WallPush
-- What is in your hands, right up against something (Player/Visuals):
--
--   a gun     slides back, is tipped down past a third of the way, and pushed far
--             enough (wp_wallBlock) will not fire
--   a blade   goes into what it is swung at: hardly back, never lowered, and it always
--             swings. Right up to something is where one is used.
--
-- Plain Lua 5.1, so tools/test_wallpush.lua runs it outside Roblox.

local WallPush = {}

WallPush.BLADE = 0.3     -- studs a blade goes back, at most
WallPush.REACH = 20      -- studs: under this it is swung, whatever its module calls it

function WallPush.IsBlade(stats)
	if type(stats) ~= "table" then return false end
	return stats.slot == "melee" or (tonumber(stats.range) or 500) < WallPush.REACH
end

-- push: studs there is no room for; most: the furthest back anything goes; blockAt: the
-- share of that at which a gun is blocked (1: never).
-- Returns how far back it goes, how far it is lowered (0..1), and whether it is blocked.
function WallPush.Place(stats, push, most, blockAt)
	push = math.max(tonumber(push) or 0, 0)
	if WallPush.IsBlade(stats) then return math.min(push, WallPush.BLADE), 0, false end
	most = math.max(tonumber(most) or 1.5, 0.001)
	blockAt = tonumber(blockAt) or 0.6
	local share = math.min(push / most, 1)
	local lower = math.min(math.max((share - 0.35) / 0.65, 0), 1)
	return push, lower * lower * (3 - 2 * lower), blockAt < 1 and share >= blockAt
end

return WallPush
