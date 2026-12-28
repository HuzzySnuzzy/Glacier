-- ModuleScript: TeamDeathmatch (Multiplayer/Gamemodes)
--
-- Two sides; every kill is a point for yours. First to the limit, or ahead
-- when time runs out. (Core, inside this, is the match itself, for every
-- mode of the pack; docs/MULTIPLAYER.md.)

local Core = require(script:WaitForChild("Core"))

return Core.Mode("TeamDeathmatch", {
	Name = "Team Deathmatch",
	killed = function(m, victim, killer)
		if killer then m:add(m.side[killer], 1) end
	end,
})
