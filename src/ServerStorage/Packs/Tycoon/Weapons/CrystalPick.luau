-- Crystal Pick -- the Tycoon pack's Ice Pick over again, the crystal one: any ice there is, in a blow or two
-- (Gamemodes/Tycoon/Mine). Quicker to swing; its model is its own.
local pick = table.clone(require(script.Parent:WaitForChild("IcePick")))
pick.name = "Crystal Pick"
pick.fireRate = 104
return pick
