-- ModuleScript: FreeForAll (Multiplayer/Gamemodes)
--
-- Everyone for themselves: most kills wins. The match is Core's, in
-- TeamDeathmatch beside this.

local Core = require(script.Parent:WaitForChild("TeamDeathmatch"):WaitForChild("Core"))

return Core.Mode("FreeForAll", {
	Name = "Free For All",
	killed = function(m, victim, killer)
		if not killer then return end
		m.kills[killer] = (m.kills[killer] or 0) + 1
		m:tell()
	end,
})
