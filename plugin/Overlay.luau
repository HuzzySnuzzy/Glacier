-- ModuleScript: Overlay
--
-- An arrow over every spawn in Workspace, pointing where players will face:
-- SpawnPointServer turns them to the part's LookVector, which nothing in the
-- part itself shows. A stick with a ball on the far end, so which end is the
-- front cannot be misread.
--
-- Polled twice a second while the panel is open rather than wired to every
-- spawn_<Team> tag signal: the tag names are not known in advance.

local CollectionService = game:GetService("CollectionService")
local CoreGui = game:GetService("CoreGui")

local Overlay = {}

local PREFIX = "spawn_"
local LENGTH = 6
local LIFT = 2
local COLOR = Color3.fromRGB(255, 150, 60)

local folder
local marks = {}       -- [part] = { stick, ball }
local generation = 0

local function newMark(part)
	local stick = Instance.new("BoxHandleAdornment")
	stick.Adornee = part
	stick.AlwaysOnTop = true
	stick.ZIndex = 1
	stick.Color3 = COLOR
	stick.Transparency = 0.15
	stick.Parent = folder

	local ball = Instance.new("SphereHandleAdornment")
	ball.Adornee = part
	ball.AlwaysOnTop = true
	ball.ZIndex = 1
	ball.Color3 = COLOR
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
				if inst:IsA("BasePart") and inst:IsDescendantOf(workspace) then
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

function Overlay.SetEnabled(on)
	generation += 1
	local mine = generation

	for _, mark in pairs(marks) do
		mark.stick:Destroy()
		mark.ball:Destroy()
	end
	table.clear(marks)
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
