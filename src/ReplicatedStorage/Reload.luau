-- ModuleScript: ReplicatedStorage.Reload
-- HOW A GUN RELOADS, in one place: the client (Player/Weapons) predicts it
-- and the server (WeaponServer) does it, by these same rules.
--
-- A weapon module may say:
--
--   chamber = true            -- A ROUND IN THE CHAMBER: reloaded with rounds
--                             -- left, it holds magSize + 1 (the one already
--                             -- chambered stays); from empty, magSize.
--   reloadTimeEmpty = 2.6     -- seconds to reload FROM EMPTY (the bolt or
--                             -- slide has to be worked); reloadTime is the
--                             -- reload with rounds left. Its animation:
--                             -- ReloadEmpty, if the weapon has one (else Reload).
--
--   reloadStyle = "shell"     -- ONE ROUND AT A TIME (shotguns, lever guns,
--                             -- revolvers loaded by hand):
--   reloadStartTime = 0.4     --   seconds before the first round goes in
--   shellTime = 0.5           --   seconds for each round
--   reloadFinishTime = 0.35   --   seconds after the last before it can fire
--                             -- Firing stops it (with a round in); so does a
--                             -- swap. Animations ReloadStart, ReloadShell
--                             -- (each round), ReloadEnd; sounds ReloadShell
--                             -- (each round) -- any missing are skipped, and
--                             -- with no ReloadShell animation, Reload plays
--                             -- for each round.

local Reload = {}

-- The most rounds it holds after a reload that starts with `ammo` in it.
function Reload.Cap(stats, ammo)
	local mag = tonumber(stats and stats.magSize) or 0
	if stats and stats.chamber == true and (tonumber(ammo) or 0) > 0 then
		return mag + 1
	end
	return mag
end

-- Whether a reload with `ammo` in it would add anything.
function Reload.Wanted(stats, ammo)
	return (tonumber(ammo) or 0) < Reload.Cap(stats, ammo)
end

-- Seconds for a whole-magazine reload that starts with `ammo` in it, and
-- whether it is the from-empty one.
function Reload.Time(stats, ammo)
	local empty = (tonumber(ammo) or 0) <= 0
	local emptyTime = tonumber(stats and stats.reloadTimeEmpty)
	if empty and emptyTime then return emptyTime, true end
	return tonumber(stats and stats.reloadTime) or 2, false
end

function Reload.IsShell(stats)
	return type(stats) == "table" and stats.reloadStyle == "shell"
end

-- A shell-by-shell reload's times: before the first, each, after the last.
function Reload.ShellTimes(stats)
	return math.max(tonumber(stats.reloadStartTime) or 0.4, 0),
		math.max(tonumber(stats.shellTime) or 0.5, 0.05),
		math.max(tonumber(stats.reloadFinishTime) or 0.35, 0)
end

return Reload
