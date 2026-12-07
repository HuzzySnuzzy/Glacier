-- ModuleScript: Overlay
--
-- What the plugin draws over the world while its panel is open:
--
--   SPAWN ARROWS  over every spawn (and NPC spawner), pointing where players
--                 (NPCs) will face -- the part's LookVector, which
--                 nothing in the part itself shows. A stick with a ball on the
--                 far end, so which end is the front cannot be misread.
--   TAG LABELS    (a toggle, remembered) over everything carrying a tag the
--                 engine or a pack reads: what it is, and the attribute values
--                 that decide what it does -- "Loot box  office" -- so a map's
--                 fixtures can be read at a glance instead of clicked one by one.
--
-- Polled twice a second rather than wired to tag signals: the tag names are
-- not all known in advance (spawn_<Team>, a pack's new list).

local CollectionService = game:GetService("CollectionService")
local CoreGui = game:GetService("CoreGui")

local Registry = require(script.Parent.Registry)

local Overlay = {}

local SPAWN_PREFIX = "spawn_"
-- Other tags whose part's front is the way something will face.
local FACING_TAGS = { NPCSpawner = true }
local LENGTH = 6
local LIFT = 2
local ARROW = Color3.fromRGB(255, 150, 60)
local MAX_LABELS = 400
local SETTING = "GlacierDevTools_labels"

local plugin
local folder = nil
local marks = {}       -- [part] = { stick, ball }
local labels = {}      -- [inst] = BillboardGui
local generation = 0
local labelsOn = false

function Overlay.Init(p)
	plugin = p
	local ok, saved = pcall(function() return plugin:GetSetting(SETTING) end)
	labelsOn = ok and saved == true
end

function Overlay.LabelsOn()
	return labelsOn
end

--=====================================================================
-- SPAWN ARROWS
--=====================================================================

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

local function inWorld(inst)
	return inst:IsDescendantOf(workspace) and not inst:IsDescendantOf(workspace.CurrentCamera)
end

local function syncSpawns()
	local live = {}
	for _, tag in ipairs(CollectionService:GetAllTags()) do
		if string.sub(tag, 1, #SPAWN_PREFIX) == SPAWN_PREFIX or FACING_TAGS[tag] then
			for _, inst in ipairs(CollectionService:GetTagged(tag)) do
				if inst:IsA("BasePart") and inWorld(inst) then live[inst] = true end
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

--=====================================================================
-- TAG LABELS
--=====================================================================

-- "Loot box  office" -- the label, then the values of the attributes that
-- pick between options (the ones that change what it is).
local function describe(def, inst)
	local text = def.label
	for _, attr in ipairs(def.attributes) do
		if attr.options or attr.required then
			local v = inst:GetAttribute(attr.name)
			if v == nil then
				text = text .. "  (no " .. attr.name .. ")"
			else
				text = text .. "  " .. tostring(v)
			end
		end
	end
	return text
end

local function anchorOf(inst)
	if inst:IsA("BasePart") or inst:IsA("Attachment") then return inst end
	if inst:IsA("Model") then return inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true) end
	if inst:IsA("Light") and inst.Parent and inst.Parent:IsA("BasePart") then return inst.Parent end
	return nil
end

local function newLabel(adornee)
	local gui = Instance.new("BillboardGui")
	gui.AlwaysOnTop = true
	gui.Size = UDim2.new(0, 220, 0, 18)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 2.5, 0)
	gui.MaxDistance = 150
	gui.LightInfluence = 0
	gui.Adornee = adornee
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.new(1, 0, 1, 0)
	text.Font = Enum.Font.SourceSansBold
	text.TextSize = 14
	text.TextColor3 = Color3.fromRGB(255, 235, 170)
	text.TextStrokeTransparency = 0.3
	text.Parent = gui
	gui.Parent = folder
	return gui
end

local function syncLabels()
	local wanted = {}
	local n = 0
	if labelsOn then
		for _, row in ipairs(Registry.Rows()) do
			if string.sub(row.name, 1, #SPAWN_PREFIX) ~= SPAWN_PREFIX then   -- spawns have arrows
				for _, inst in ipairs(CollectionService:GetTagged(row.name)) do
					if n < MAX_LABELS and inWorld(inst) then
						local line = describe(row.def, inst)
						if wanted[inst] then
							wanted[inst] = wanted[inst] .. "  |  " .. line
						else
							wanted[inst] = line
							n = n + 1
						end
					end
				end
			end
		end
	end
	for inst, gui in pairs(labels) do
		if not wanted[inst] then
			gui:Destroy()
			labels[inst] = nil
		end
	end
	for inst, text in pairs(wanted) do
		local adornee = anchorOf(inst)
		if adornee then
			local gui = labels[inst]
			if not gui then
				gui = newLabel(adornee)
				labels[inst] = gui
			end
			gui.Adornee = adornee
			local label = gui:FindFirstChildWhichIsA("TextLabel")
			if label and label.Text ~= text then label.Text = text end
		end
	end
end

function Overlay.SetLabels(on)
	labelsOn = on == true
	if plugin then pcall(function() plugin:SetSetting(SETTING, labelsOn) end) end
	if folder then syncLabels() end
end

--=====================================================================

local function clear()
	for _, mark in pairs(marks) do
		mark.stick:Destroy()
		mark.ball:Destroy()
	end
	marks = {}
	for _, gui in pairs(labels) do gui:Destroy() end
	labels = {}
	if folder then
		folder:Destroy()
		folder = nil
	end
end

function Overlay.SetEnabled(on)
	generation = generation + 1
	local mine = generation
	clear()
	if not on then return end

	folder = Instance.new("Folder")
	folder.Name = "GlacierDevToolsOverlay"
	folder.Parent = CoreGui

	task.spawn(function()
		while generation == mine do
			local ok, err = pcall(function()
				syncSpawns()
				syncLabels()
			end)
			if not ok then warn("[Glacier Dev Tools] overlay: " .. tostring(err)) end
			task.wait(0.5)
		end
	end)
end

return Overlay
