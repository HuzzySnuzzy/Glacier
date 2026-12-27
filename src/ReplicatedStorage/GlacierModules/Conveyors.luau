-- ModuleScript: ReplicatedStorage.GlacierModules.Conveyors
--
-- CONVEYORS: a part tagged Conveyor carries whoever stands on it the way its
-- FRONT faces (the Dev Tools debug view draws the arrow), along its surface
-- if it slopes. You walk, run, jump and shoot on it as you please: its pace
-- is added to yours, and goes with you when you jump or step off.
--
--   Speed    studs a second (8); under 0 it runs backwards
--   Slide    true: a slide. Whoever is on it goes prone and slips along it at
--            Speed, steering only a little, no jumping, and gets up at the
--            end. It may be steeper than a floor you could stand on.
--   Enabled  false: it stands still
--
-- An anchored part a script has given a velocity (AssemblyLinearVelocity,
-- Roblox's own way to make a conveyor) carries you just the same.
--
-- Player/Physics moves the player, NPCServer the NPCs, and ConveyorServer
-- gives the part that velocity, so loose things are taken along too.
-- Plain Lua 5.1 (tools/test_movement.lua).

local CollectionService = game:GetService("CollectionService")

local Conveyors = {}

Conveyors.TAG = "Conveyor"
Conveyors.SPEED = 8        -- studs/s, with no Speed set
Conveyors.STEEPEST = 0.3   -- a slide's face: up to about 72 degrees steep (its normal's Y)

-- How it runs: its speed (0: not at all), and whether it is a slide. Nil if
-- the part is no conveyor.
function Conveyors.Read(part)
	if not CollectionService:HasTag(part, Conveyors.TAG) then return nil end
	if part:GetAttribute("Enabled") == false then return 0, false end
	local speed = tonumber(part:GetAttribute("Speed")) or Conveyors.SPEED
	if speed ~= speed or math.abs(speed) > 1000 then speed = 0 end
	return speed, part:GetAttribute("Slide") == true
end

-- The way it runs on a surface facing `normal`, at full speed along it.
local function along(way, normal, speed)
	way = way - normal * way:Dot(normal)
	if way.Magnitude < 0.05 then return nil end   -- (it faces straight into the floor)
	return way.Unit * speed
end

-- What `part` does to someone standing on a face of it with this normal:
-- the velocity it carries them at, and whether it is a slide. Nil: nothing.
function Conveyors.Of(part, normal)
	if not part or part == workspace.Terrain then return nil end
	local speed, slide = Conveyors.Read(part)
	if speed then
		if speed == 0 then return nil end
		local v = along(part.CFrame.LookVector, normal, speed)
		if not v then return nil end
		return v, slide
	end
	if not part.Anchored then return nil end
	local v = part.AssemblyLinearVelocity
	if not v or v.Magnitude < 0.05 or v.Magnitude > 1000 then return nil end
	v = along(v.Unit, normal, v.Magnitude)
	if not v then return nil end
	return v, false
end

-- A slide's face that holds you though it is too steep to stand on.
function Conveyors.Holds(part, normal)
	if not part or normal.Y < Conveyors.STEEPEST or part == workspace.Terrain then return false end
	local speed, slide = Conveyors.Read(part)
	return speed ~= nil and speed ~= 0 and slide
end

return Conveyors
