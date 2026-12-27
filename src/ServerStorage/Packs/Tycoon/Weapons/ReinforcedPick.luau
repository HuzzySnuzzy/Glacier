-- Reinforced Pick -- the Tycoon pack's Ice Pick over again, the reinforced one: for volcanic permafrost, and what a blizzard brings
-- (Gamemodes/Tycoon/Mine). Quicker to swing; its model is its own.
local pick = table.clone(require(script.Parent:WaitForChild("IcePick")))
pick.name = "Reinforced Pick"
pick.fireRate = 92
return pick
