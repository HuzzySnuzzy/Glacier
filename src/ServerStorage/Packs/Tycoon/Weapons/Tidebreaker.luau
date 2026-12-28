-- Tidebreaker -- the Tycoon pack's Ice Pick over again, one that Thunder Ice breaks for
-- (Gamemodes/Tycoon/Mine). Quicker to swing; its model is its own.
local pick = table.clone(require(script.Parent:WaitForChild("IcePick")))
pick.name = "Tidebreaker"
pick.fireRate = 116
return pick
