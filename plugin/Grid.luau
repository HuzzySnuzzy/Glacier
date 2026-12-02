-- ModuleScript: Grid
--
-- One grid for every tool, Hammer-style: power-of-two steps, [ and ] to go
-- finer or coarser, and a snap switch for the odd free placement. Remembered
-- between Studio sessions.

local Grid = {}

Grid.SIZES = { 0.125, 0.25, 0.5, 1, 2, 4, 8, 16, 32, 64 }
Grid.ANGLES = { 15, 45, 90 }

Grid.size = 1
Grid.snap = true
Grid.angle = 45

Grid.Changed = Instance.new("BindableEvent")

local plugin

local function indexOf(list, value)
	for i, v in ipairs(list) do
		if v == value then return i end
	end
	return nil
end

local function changed()
	if plugin then
		plugin:SetSetting("GlacierGrid", { size = Grid.size, snap = Grid.snap, angle = Grid.angle })
	end
	Grid.Changed:Fire()
end

function Grid.Init(p)
	plugin = p
	local saved = p:GetSetting("GlacierGrid")
	if type(saved) == "table" then
		if indexOf(Grid.SIZES, saved.size) then Grid.size = saved.size end
		if type(saved.snap) == "boolean" then Grid.snap = saved.snap end
		if indexOf(Grid.ANGLES, saved.angle) then Grid.angle = saved.angle end
	end
end

-- The step to snap to right now: the grid size, or 0 with snapping off.
function Grid.Step()
	if Grid.snap then return Grid.size end
	return 0
end

function Grid.Finer()
	local i = indexOf(Grid.SIZES, Grid.size) or 4
	Grid.size = Grid.SIZES[math.max(1, i - 1)]
	changed()
end

function Grid.Coarser()
	local i = indexOf(Grid.SIZES, Grid.size) or 4
	Grid.size = Grid.SIZES[math.min(#Grid.SIZES, i + 1)]
	changed()
end

function Grid.ToggleSnap()
	Grid.snap = not Grid.snap
	changed()
end

function Grid.CycleAngle()
	local i = indexOf(Grid.ANGLES, Grid.angle) or 1
	Grid.angle = Grid.ANGLES[i % #Grid.ANGLES + 1]
	changed()
end

function Grid.Round(x, step)
	step = step or Grid.Step()
	if step <= 0 then return x end
	return math.floor(x / step + 0.5) * step
end

-- A point snapped on every axis but `keep` ("X", "Y" or "Z"): snapping along
-- a surface, never off it.
function Grid.Snap(v, keep)
	local step = Grid.Step()
	if step <= 0 then return v end
	return Vector3.new(
		keep == "X" and v.X or Grid.Round(v.X, step),
		keep == "Y" and v.Y or Grid.Round(v.Y, step),
		keep == "Z" and v.Z or Grid.Round(v.Z, step))
end

function Grid.Label(x)
	return ("%g"):format(x)
end

return Grid
