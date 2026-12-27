-- ModuleScript: Overlay
--
-- What the plugin draws over the world while its panel is open:
--
--   SPAWN ARROWS  over every spawn (and NPC spawner), pointing where players
--                 (NPCs) will face, and over every conveyor, the way it
--                 runs -- the part's LookVector, which
--                 nothing in the part itself shows. A stick with a ball on the
--                 far end, so which end is the front cannot be misread.
--   REGIONS       every region's box (Regions tab), as a wireframe with its
--                 name over it -- boxes of any size, drawn on lines rather
--                 than parts. The selected one is drawn on top, in yellow.
--   TAG LABELS    (a toggle, remembered) over everything carrying a tag the
--                 engine or a pack reads: what it is, and the attribute values
--                 that decide what it does -- "Loot box  office" -- so a map's
--                 fixtures can be read at a glance instead of clicked one by one.
--   DEBUG VIEW    (a toggle, remembered; DebugView) movers' paths and where
--                 they end up, doors' lock sides, call buttons' links,
--                 triggers, ladders' faces, water, saved things -- and the
--                 tag labels with them.
--
-- Polled twice a second rather than wired to tag signals: the tag names are
-- not all known in advance (spawn_<Team>, a pack's new list).

local CollectionService = game:GetService("CollectionService")
local CoreGui = game:GetService("CoreGui")
local Selection = game:GetService("Selection")

local Registry = require(script.Parent.Registry)
local DebugView = require(script.Parent.DebugView)

local Overlay = {}

local SPAWN_PREFIX = "spawn_"
-- Other tags whose part's front is the way something will face.
local FACING_TAGS = { NPCSpawner = true, Conveyor = true }
local LENGTH = 6
local LIFT = 2
local ARROW = Color3.fromRGB(255, 150, 60)
local MAX_LABELS = 400
local SETTING = "GlacierDevTools_labels"
local DEBUG_SETTING = "GlacierDevTools_debug"
local CATS_SETTING = "GlacierDevTools_debugCats"

local plugin
local folder = nil
local marks = {}       -- [part] = { stick, ball }
local regionMarks = {} -- [region] = { wire, label, key }
local REGION_TAG = "GlacierRegion"
local REGION = Color3.fromRGB(90, 200, 255)
local REGION_PICKED = Color3.fromRGB(255, 220, 90)
local labels = {}      -- [inst] = BillboardGui
local generation = 0
local labelsOn = false
local debugOn = false
local catsOff = {}      -- [category] = false: switched off on the scene's panel

function Overlay.Init(p)
	plugin = p
	local ok, saved = pcall(function() return plugin:GetSetting(SETTING) end)
	labelsOn = ok and saved == true
	local okD, savedD = pcall(function() return plugin:GetSetting(DEBUG_SETTING) end)
	debugOn = okD and savedD == true
	local okC, savedC = pcall(function() return plugin:GetSetting(CATS_SETTING) end)
	if okC and type(savedC) == "table" then
		for k, v in pairs(savedC) do
			if type(k) == "string" and v == false then catsOff[k] = false end
		end
	end
end

-- A debug category (DebugView.CATEGORIES) shown or not.
function Overlay.CategoryOn(key)
	return catsOff[key] ~= false
end

function Overlay.SetCategory(key, on)
	catsOff[key] = (on == false) and false or nil
	if plugin then pcall(function() plugin:SetSetting(CATS_SETTING, catsOff) end) end
	if folder then DebugView.Sync(folder, debugOn, catsOff) end
end

function Overlay.DebugOn()
	return debugOn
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
	-- (A conveyor with a Speed under 0 runs backwards.)
	local way = CollectionService:HasTag(part, "Conveyor") and (tonumber(part:GetAttribute("Speed")) or 1) < 0 and 1 or -1
	mark.stick.Size = Vector3.new(0.35, 0.35, LENGTH)
	mark.stick.CFrame = CFrame.new(0, up, way * LENGTH / 2)
	mark.ball.CFrame = CFrame.new(0, up, way * LENGTH)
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
-- REGIONS
--=====================================================================

-- On the Terrain, whose frame is the world's: a wireframe's lines and a
-- billboard's offset are then world positions, and nothing caps their size.
local function regionMark()
	local wire = Instance.new("WireframeHandleAdornment")
	wire.Adornee = workspace.Terrain
	wire.Thickness = 2
	wire.Parent = folder
	local label = Instance.new("BillboardGui")
	label.Adornee = workspace.Terrain
	label.Size = UDim2.new(0, 260, 0, 20)
	label.LightInfluence = 0
	label.MaxDistance = 4000
	label.Parent = folder
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.new(1, 0, 1, 0)
	text.Font = Enum.Font.SourceSansBold
	text.TextSize = 16
	text.TextStrokeTransparency = 0.3
	text.Parent = label
	return { wire = wire, label = label, text = text, key = "" }
end

local function drawBox(wire, lo, hi)
	wire:Clear()
	local c = {
		Vector3.new(lo.X, lo.Y, lo.Z), Vector3.new(hi.X, lo.Y, lo.Z),
		Vector3.new(hi.X, lo.Y, hi.Z), Vector3.new(lo.X, lo.Y, hi.Z),
		Vector3.new(lo.X, hi.Y, lo.Z), Vector3.new(hi.X, hi.Y, lo.Z),
		Vector3.new(hi.X, hi.Y, hi.Z), Vector3.new(lo.X, hi.Y, hi.Z),
	}
	local edges = { {1,2},{2,3},{3,4},{4,1},{5,6},{6,7},{7,8},{8,5},{1,5},{2,6},{3,7},{4,8} }
	for _, e in ipairs(edges) do wire:AddLine(c[e[1]], c[e[2]]) end
end

local function syncRegions()
	local picked = {}
	for _, inst in ipairs(Selection:Get()) do picked[inst] = true end
	local live = {}
	for _, region in ipairs(CollectionService:GetTagged(REGION_TAG)) do
		local a, b = region:GetAttribute("Min"), region:GetAttribute("Max")
		if inWorld(region) and region:GetAttribute("IsDefault") ~= true
			and typeof(a) == "Vector3" and typeof(b) == "Vector3" then
			live[region] = true
			local mark = regionMarks[region]
			if not mark then
				mark = regionMark()
				regionMarks[region] = mark
			end
			local lo, hi = a:Min(b), a:Max(b)
			local shown = region:GetAttribute("DisplayName")
			if type(shown) ~= "string" or shown == "" then shown = region.Name end
			local priority = tonumber(region:GetAttribute("Priority")) or 0
			if priority ~= 0 then shown = shown .. "  (" .. tostring(priority) .. ")" end
			local on = picked[region] == true
			local key = tostring(lo) .. tostring(hi) .. shown .. tostring(on)
			if mark.key ~= key then
				mark.key = key
				drawBox(mark.wire, lo, hi)
				local colour = REGION
				if on then colour = REGION_PICKED end
				mark.wire.Color3 = colour
				mark.wire.AlwaysOnTop = on
				mark.label.StudsOffsetWorldSpace = Vector3.new((lo.X + hi.X) / 2, hi.Y + 2, (lo.Z + hi.Z) / 2)
				mark.label.AlwaysOnTop = on
				mark.text.Text = shown
				mark.text.TextColor3 = colour
			end
		end
	end
	for region, mark in pairs(regionMarks) do
		if not live[region] then
			mark.wire:Destroy()
			mark.label:Destroy()
			regionMarks[region] = nil
		end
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
	if labelsOn or debugOn then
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

function Overlay.SetDebug(on)
	debugOn = on == true
	if plugin then pcall(function() plugin:SetSetting(DEBUG_SETTING, debugOn) end) end
	if folder then
		syncLabels()
		DebugView.Sync(folder, debugOn, catsOff)
	end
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
	for _, mark in pairs(regionMarks) do
		mark.wire:Destroy()
		mark.label:Destroy()
	end
	regionMarks = {}
	DebugView.Clear()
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
				syncRegions()
				syncLabels()
				DebugView.Sync(folder, debugOn, catsOff)
			end)
			if not ok then warn("[Glacier Dev Tools] overlay: " .. tostring(err)) end
			task.wait(0.5)
		end
	end)
end

return Overlay
