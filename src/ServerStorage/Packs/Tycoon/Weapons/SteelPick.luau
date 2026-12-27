-- Steel Pick -- the Tycoon pack's Ice Pick over again, the steel one: the Deep Frost Cave's ice breaks for it
-- (Gamemodes/Tycoon/Mine). Quicker to swing; its model is its own.
local pick = table.clone(require(script.Parent:WaitForChild("IcePick")))
pick.name = "Steel Pick"
pick.fireRate = 86
return pick
