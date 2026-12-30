-- ModuleScript: FootDrop
-- Parent: Glacier1
--
-- HOW MUCH LOWER A BODY IS DRAWN THAN IT IS, for what a round hits (WeaponServer). With
-- avi_footik on, an R15 body on a slope or on stairs is seen lower than the box it moves
-- as, its feet on the ground there (Player/FootGround): its hit boxes go down with it, or
-- a shot at the head you see goes over it.
--
-- Worked out when a shot passes near it, from where it was then: on a slope as it is
-- drawn, on stairs about so (there each screen eases it from step to step).
--
--   FootDrop.Of(puppet, cf, floor)   studs. cf: its root then, floor: the height of what
--       it stood on; nil: it stood on nothing (in the air, lying, in a vehicle)
--       (One on its head, UpsideDown: the ceiling's; and it is that much higher.)
--   FootDrop.STANDS                  [animation name]: those it stands in

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules     = ReplicatedStorage:WaitForChild("GlacierModules")
local Config      = require(Modules:WaitForChild("Config"))
local Footing     = require(Modules:WaitForChild("Footing"))
local GroundUnder = require(Modules:WaitForChild("GroundUnder"))
local R15Skin     = require(Modules:WaitForChild("R15Skin"))
local UpsideDown  = require(Modules:WaitForChild("UpsideDown"))

local FootDrop = {}

local function lookOver(x, y, z, down) return GroundUnder.Look(x, y, z, down, true) end

FootDrop.STANDS = Footing.STANDS

local SAME, FOR = 0.05, 0.5      -- one that has not moved is not looked under again for so long: a shotgun's every pellet
local last = setmetatable({}, { __mode = "k" })    -- [puppet] = { at, cf, floor, low }

function FootDrop.Of(puppet, cf, floor)
	if not floor or Config.Values.avi_footik == false or not R15Skin.Of(puppet) then return 0 end
	local now, was = os.clock(), last[puppet]
	if was and now - was.at < FOR and now >= was.at and math.abs(was.floor - floor) < SAME
		and (was.cf.Position - cf.Position).Magnitude < SAME and was.cf.RightVector:Dot(cf.RightVector) > 0.99 then
		return was.low
	end
	local over = UpsideDown.OnItsHead(cf)
	local own = over and UpsideDown.Frame(cf) or cf
	local p, right = own.Position, own.RightVector
	local low = Footing.Drop(over and -floor or floor, p.X, p.Z, right.X, right.Z, over and lookOver or GroundUnder.Look)
	last[puppet] = { at = now, cf = cf, floor = floor, low = low }
	return low
end

return FootDrop
