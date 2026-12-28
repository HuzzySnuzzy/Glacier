-- Thunderhead -- the Tycoon pack's Ice Pick over again, one that Absolute Zero breaks for
-- (Gamemodes/Tycoon/Mine). Quicker to swing; its model is its own.
local pick = table.clone(require(script.Parent:WaitForChild("IcePick")))
pick.name = "Thunderhead"
pick.fireRate = 120
return pick
