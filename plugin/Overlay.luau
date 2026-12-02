-- ModuleScript: Overlay
--
-- What the editor draws over the world while the panel is open:
--
--   SPAWN ARROWS  over every spawn, pointing where players will face --
--                 SpawnPointServer turns them to the part's LookVector, which
--                 nothing in the part itself shows. A stick with a ball on the
--                 far end, so which end is the front cannot be misread.
--   GRID          a patch of grid on the surface under the cursor, for the
--                 Block tool: Hammer draws its grid everywhere, Studio does
--                 not, and drawing on a grid you cannot see is guessing.
--
-- Spawns are polled twice a second rather than wired to tag signals: the
-- spawn_<Team> tag names are not known in advance.

local CollectionService = game:GetService("CollectionService")
local CoreGui = game:GetService("CoreGui")

local Overlay = {}

local PREFIX = "spawn_"
local LENGTH = 6
local LIFT = 2
local ARROW = Color3.fromRGB(255, 150, 60)
local GRID = Color3.fromRGB(255, 255, 255)

local folder = nil
local anchor = nil     -- the part grid lines are drawn relative to
local marks = {}       -- [part] = { stick, ball }
local lines = {}
local generation = 0

local function newMark(part)
	local stick = Instance.new("BoxHandleAdornment")
	stick.Adornee = part
	stick.AlwaysOnTop = true
	stick.ZIndex = 1
	stick.Color3 = ARROW
	stick.Transparency = 0.15
	stick.Parent = folder

	local ball = Instance.new("SphereHandleAdornment")
	ball.Adornee = part
	ball.AlwaysOnTop = true
	ball.ZIndex = 1
	ball.Color3 = ARROW
	ball.Transparency = 0.15
	ball.Radius = 0.7
	ball.Parent = folder

	return { stick = stick, ball = ball }
end

-- Adornment CFrames are relative to the part, whose front is -Z.
local function pose(mark, part)
	local up = part.Size.Y / 2 + LIFT
	mark.stick.Size = Vector3.new(0.35, 0.35, LENGTH)
	mark.stick.CFrame = CFrame.new(0, up, -LENGTH / 2)
	mark.ball.CFrame = CFrame.new(0, up, -LENGTH)
end

local function sync()
	local live = {}
	for _, tag in ipairs(CollectionService:GetAllTags()) do
		if string.sub(tag, 1, #PREFIX) == PREFIX then
			for _, inst in ipairs(CollectionService:GetTagged(tag)) do
				if inst:IsA("BasePart") and inst:IsDescendantOf(workspace)
					and not inst:IsDescendantOf(workspace.CurrentCamera) then
					live[inst] = true
				end
			end
		end
	end

	for part, mark in pairs(marks) do
		if not live[part] then
			mark.stick:Destroy()
			mark.ball:Destroy()
			marks[part] = nil
		end
	end

	for part in pairs(live) do
		local mark = marks[part]
		if not mark then
			mark = newMark(part)
			marks[part] = mark
		end
		pose(mark, part)
	end
end

local function ensureAnchor()
	if anchor and anchor.Parent then return anchor end
	anchor = Instance.new("Part")
	anchor.Name = "__GlacierGridAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.05, 0.05, 0.05)
	anchor.CFrame = CFrame.new()
	anchor.Locked = true
	anchor.Archivable = false
	anchor.Parent = workspace.CurrentCamera
	return anchor
end

-- A square of grid on the plane through `center`, facing `normal`, with `u`
-- and `v` the two directions lying in it. Sized so there are enough lines to
-- read at any step, but never so many that a fine grid is a wall of them.
function Overlay.ShowGrid(center, normal, u, v, step)
	if not folder or step <= 0 then
		Overlay.HideGrid()
		return
	end
	ensureAnchor()

	local count = math.max(4, math.min(16, math.floor(16 / step)))
	local extent = count * step
	local lift = normal * 0.03
	local used = 0

	local function line(a, b)
		used = used + 1
		local l = lines[used]
		if not l then
			l = Instance.new("LineHandleAdornment")
			l.Thickness = 1
			l.Transparency = 0.55
			l.Color3 = GRID
			l.AlwaysOnTop = false
			l.Adornee = anchor
			l.Parent = folder
			lines[used] = l
		end
		l.Visible = true
		-- A line runs along its CFrame's look direction from its origin. The
		-- normal is the up vector: never parallel to a line in the plane.
		l.CFrame = CFrame.lookAt(a + lift, b + lift, normal)
		l.Length = (b - a).Magnitude
	end

	for k = -count, count do
		local across = u * (k * step)
		line(center + across - v * extent, center + across + v * extent)
		local along = v * (k * step)
		line(center + along - u * extent, center + along + u * extent)
	end
	for j = used + 1, #lines do lines[j].Visible = false end
end

function Overlay.HideGrid()
	for _, l in ipairs(lines) do l.Visible = false end
end

function Overlay.SetEnabled(on)
	generation = generation + 1
	local mine = generation

	for _, mark in pairs(marks) do
		mark.stick:Destroy()
		mark.ball:Destroy()
	end
	marks = {}
	lines = {}
	if anchor then
		anchor:Destroy()
		anchor = nil
	end
	if folder then
		folder:Destroy()
		folder = nil
	end

	if not on then return end

	folder = Instance.new("Folder")
	folder.Name = "GlacierMapToolsOverlay"
	folder.Parent = CoreGui

	task.spawn(function()
		while generation == mine do
			sync()
			task.wait(0.5)
		end
	end)
end

return Overlay
