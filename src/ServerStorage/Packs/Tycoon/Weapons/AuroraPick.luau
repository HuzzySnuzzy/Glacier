-- Aurora Pick -- the Tycoon pack's Ice Pick over again, one that Black Ice breaks for
-- (Gamemodes/Tycoon/Mine). Quicker to swing; its model is its own.
local pick = table.clone(require(script.Parent:WaitForChild("IcePick")))
pick.name = "Aurora Pick"
pick.fireRate = 108
return pick
