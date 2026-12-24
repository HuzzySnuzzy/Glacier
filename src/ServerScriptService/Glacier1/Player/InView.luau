-- ModuleScript: InView
-- Parent: Player
--
-- Whether a place can be on the screen, and how far off it is: what draws or
-- poses many things asks, and leaves what nobody can see (BodyDetail). Behind
-- a wall still counts as on the screen: finding out would take a ray each.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local BodyDetail = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("BodyDetail"))

local InView = {}

local from, wide, high = nil, 1, 1

-- The camera as it is now: once, before asking about many.
function InView.Look()
	local cam = workspace.CurrentCamera
	if not cam then
		from = nil
		return
	end
	from = cam.CFrame
	high = math.tan(math.rad(cam.FieldOfView) / 2)
	local size = cam.ViewportSize
	wide = high * (size.Y > 0 and size.X / size.Y or 16 / 9)
end

-- Whether `position`, and `room` studs round it, may be on the screen; how far
-- off it is; and how far off it LOOKS: through a scope, nearer.
-- With no camera, everything is seen.
local PLAIN = math.tan(math.rad(70) / 2)
function InView.Of(position, room)
	if not from then return true, 0, 0 end
	local at = from:PointToObjectSpace(position)
	local far = at.Magnitude
	return BodyDetail.OnScreen(at.X, at.Y, -at.Z, wide, high, room), far, far * high / PLAIN
end

return InView
