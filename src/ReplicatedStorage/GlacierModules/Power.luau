-- ModuleScript: ReplicatedStorage.GlacierModules.Power
--
-- POWER GRIDS. A grid is a code -- "B", "Lab-2", "SECTOR_C" -- and every
-- region (ReplicatedStorage.GlacierModules.Regions) that sets Power_Grid to that code is on
-- it. When a grid loses power, every place on it does at once, wherever
-- those places are on the map: that is what makes it a grid rather than a
-- room. A region inside another inherits its grid unless it sets its own.
--
-- WHAT A GRID'S POWER DEPENDS ON (PowerServer works it out):
--   PowerBreaker  tagged switches on the grid: ALL must be on (and not
--                 broken). One thrown breaker kills the grid.
--   PowerSource   tagged generators on the grid: AT LEAST ONE must be
--                 running (and not broken), if the grid has any. A grid
--                 with no sources is fed from outside and is simply on.
--   a script      Glacier.SetPower(grid, false) cuts it, true forces it on,
--                 nil hands it back to its switches. Kept in the world save.
-- A switch's grid is its PowerGrid attribute, else the grid of the region it
-- stands in.
--
-- WHAT LOSING IT DOES, to whatever is on the grid (its PowerGrid attribute,
-- on it or an ancestor; else the region it is in):
--   lights        every Light goes out, and a Neon part holding one goes
--                 dull. PowerEmergency on a light (or its part, or a model
--                 above) does the opposite: it comes on in a blackout.
--                 PowerIgnore leaves one alone (a battery lamp).
--   NeedsPower    a door, a button, anything Usable, a Trigger or a Mover
--                 that has it (on it or an ancestor): uses are refused
--                 ("No power", or PowerDeniedText), triggers do nothing,
--                 and movers stop where they are until the power is back.
--   PowerHide     a part with it goes invisible and stops colliding: a laser
--                 fence, a hologram, a force field.
--   the place     players in a dead region see it darker (Power_Dark on the
--                 region, 0 to 1), on their own screen.
--
-- The state of each grid is a BoolValue named after it in
-- ReplicatedStorage.GlacierContent.PowerGrids, written by the server and read here on both
-- sides. A grid nobody has written is on.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")

local Regions = require(script.Parent:WaitForChild("Regions"))

local Power = {}

Power.SOURCE_TAG = "PowerSource"
Power.BREAKER_TAG = "PowerBreaker"
Power.FOLDER = "PowerGrids"
Power.NO_POWER = "No power"

-- ReplicatedStorage.GlacierContent.PowerGrids; made by the server.
function Power.Folder(create)
	local Content = require(script.Parent:WaitForChild("Content"))
	if create and RunService:IsServer() then return Content.Make(Power.FOLDER) end
	return Content.Folder(Power.FOLDER)
end

-- A grid code as written, trimmed; nil for none.
function Power.Clean(grid)
	if type(grid) ~= "string" then return nil end
	grid = grid:match("^%s*(.-)%s*$")
	if grid == "" then return nil end
	return grid
end

-- The grid of the region at `point`, or nil.
function Power.GridAt(point)
	if typeof(point) ~= "Vector3" then return nil end
	local v = Regions.Value(Regions.Stack(point), "Power_Grid")
	return Power.Clean(v)
end

-- Where a thing is, for finding its region: a Model's middle, a part's, an
-- attachment's; a Light or anything else by its parent.
function Power.CentreOf(inst)
	local x = inst
	while x and x ~= game do
		if x:IsA("Model") then return (x:GetBoundingBox()).Position end
		if x:IsA("BasePart") then return x.Position end
		if x:IsA("Attachment") then return x.WorldPosition end
		x = x.Parent
	end
	return nil
end

-- An attribute on it or the nearest ancestor that has one (up to the world).
local function inherited(inst, attr)
	local x = inst
	while x and x ~= workspace and x ~= game do
		local v = x:GetAttribute(attr)
		if v ~= nil and not (type(v) == "string" and v:match("^%s*$")) then return v end
		x = x.Parent
	end
	return nil
end
Power.Inherited = inherited

-- Its grid: PowerGrid on it or an ancestor, else the region it is in.
function Power.GridOf(inst)
	if typeof(inst) ~= "Instance" then return nil end
	local set = Power.Clean(inherited(inst, "PowerGrid"))
	if set then return set end
	return Power.GridAt(Power.CentreOf(inst))
end

-- Is the grid on? No grid, or one nobody has written, is.
function Power.IsOn(grid)
	grid = Power.Clean(grid)
	if not grid then return true end
	local f = Power.Folder(false)
	local v = f and f:FindFirstChild(grid)
	if v and v:IsA("BoolValue") then return v.Value end
	return true
end

-- Has it power: on no grid, or on one that is on.
function Power.Powered(inst)
	return Power.IsOn(Power.GridOf(inst))
end

function Power.NeedsPower(inst)
	return typeof(inst) == "Instance" and inherited(inst, "NeedsPower") == true
end

-- Needs power and has none: refused, idle, stopped.
function Power.Blocked(inst)
	if not Power.NeedsPower(inst) then return false end
	return not Power.Powered(inst)
end

function Power.DeniedText(inst)
	local text = inherited(inst, "PowerDeniedText")
	if type(text) == "string" and text ~= "" then return text end
	return Power.NO_POWER
end

Power.EMERGENCY_TAG = "EmergencyLight"

-- A light that comes on in a blackout: PowerEmergency on it or above, or the
-- EmergencyLight tag on it or above.
function Power.IsEmergency(light)
	if inherited(light, "PowerEmergency") == true then return true end
	local x = light
	while x and x ~= workspace and x ~= game do
		if CollectionService:HasTag(x, Power.EMERGENCY_TAG) then return true end
		x = x.Parent
	end
	return false
end

function Power.IsSwitch(inst)
	return CollectionService:HasTag(inst, Power.SOURCE_TAG) or CollectionService:HasTag(inst, Power.BREAKER_TAG)
end

-- The switch a part belongs to (itself or an ancestor with the tag), or nil.
function Power.SwitchOf(inst)
	local x = inst
	while x and x ~= workspace and x ~= game do
		if Power.IsSwitch(x) then return x end
		x = x.Parent
	end
	return nil
end

-- What a switch's prompt says: "Switch on" / "Switch off" for a breaker,
-- "Start" / "Stop" for a generator (PowerVerbs "on,off" to change them), and
-- "Repair" while it is broken.
function Power.VerbOf(switch)
	if switch:GetAttribute("PowerBroken") == true then
		local repair = switch:GetAttribute("PowerRepairVerb")
		return type(repair) == "string" and repair ~= "" and repair or "Repair"
	end
	local text = switch:GetAttribute("PowerVerbs")
	if type(text) ~= "string" or text == "" then
		text = CollectionService:HasTag(switch, Power.SOURCE_TAG) and "Start,Stop" or "Switch on,Switch off"
	end
	local on, off = string.match(text, "^%s*([^,]-)%s*,%s*(.-)%s*$")
	on, off = on or text, off or text
	return switch:GetAttribute("PowerOn") == false and on or off
end

-- Fires (grid, on) when a grid changes, on whichever side this runs.
local changed = Instance.new("BindableEvent")
Power.Changed = changed.Event

task.spawn(function()
	local f = Power.Folder(RunService:IsServer())
		or require(script.Parent:WaitForChild("Content")).WaitFolder(Power.FOLDER, 60)
	if not f then return end
	local hooked = {}
	local function hook(v)
		if hooked[v] or not v:IsA("BoolValue") then return end
		hooked[v] = true
		v.Changed:Connect(function(on) changed:Fire(v.Name, on) end)
	end
	for _, v in ipairs(f:GetChildren()) do hook(v) end
	f.ChildAdded:Connect(hook)
end)

return Power
