-- ModuleScript: Survival/Client
--
-- What the player sees and presses. Nothing here changes the world: every
-- button asks the server (Shared.REMOTE_ACTION) and the screen redraws from
-- what the server sends back (Shared.REMOTE_STATE).
--
--   I   the panel: backpack on the left, details of what is selected under
--       it, crafting or an open container on the right
--   B   build mode without an item: aim at something you built and right
--       click to take it back
--
-- BUILD MODE is entered from an item's Place button. A see-through copy of
-- the item follows your aim, resting on whatever you look at and snapped to
-- the item's grid; it is green where it can go and red where it cannot.
--   left click   place it          R   turn it
--   right click  take back the build you are aiming at, or leave build mode
-- It borrows +attack, +attack2 and +reload from the engine for as long as it
-- is on (Input.Claim), so clicking places instead of swinging what you hold.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local ItemRegistry = require(ReplicatedStorage:WaitForChild("ItemRegistry"))
local Shared = require(script.Parent.Shared)

local Client = {}

local G, Input, State
local plr = Players.LocalPlayer
local actionRemote

local data = {
	bag = Shared.NewBox(Shared.BAG_SIZE),
	container = nil,
	needs = { on = false, hunger = 100, thirst = 100 },
}

local gui, panel, bagGrid, details, rightTitle, craftList, boxGrid, needsFrame, toastHolder, hint
local hungerBar, thirstBar
local isOpen = false
local tab = "craft"          -- "craft" | "box"
local selected = nil         -- { kind = "bag" | "box", index = n }
local build = nil            -- see startBuild

local CATEGORY_COLOR = {
	Resource = Color3.fromRGB(78, 80, 86),
	Food     = Color3.fromRGB(104, 78, 44),
	Medical  = Color3.fromRGB(118, 48, 48),
	Build    = Color3.fromRGB(52, 74, 104),
	Weapon   = Color3.fromRGB(96, 56, 104),
	Other    = Color3.fromRGB(66, 66, 66),
}
local PANEL_BG = Color3.fromRGB(22, 24, 28)
local GOOD = Color3.fromRGB(120, 210, 120)
local BAD = Color3.fromRGB(230, 110, 100)
local DIM = Color3.fromRGB(150, 155, 160)

--=====================================================================
-- SMALL HELPERS
--=====================================================================

local function make(class, props, parent)
	local inst = Instance.new(class)
	for key, value in pairs(props) do inst[key] = value end
	inst.Parent = parent
	return inst
end

local function corner(parent, px)
	make("UICorner", { CornerRadius = UDim.new(0, px or 6) }, parent)
end

local function label(parent, text, props)
	local l = make("TextLabel", {
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		TextSize = 14,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = text,
	}, parent)
	for key, value in pairs(props or {}) do l[key] = value end
	return l
end

local function button(parent, text, onClick, props)
	local b = make("TextButton", {
		AutoButtonColor = true,
		BackgroundColor3 = Color3.fromRGB(58, 62, 70),
		Font = Enum.Font.GothamMedium,
		TextSize = 13,
		TextColor3 = Color3.new(1, 1, 1),
		Text = text,
		Size = UDim2.fromOffset(84, 26),
	}, parent)
	corner(b, 4)
	for key, value in pairs(props or {}) do b[key] = value end
	b.MouseButton1Click:Connect(onClick)
	return b
end

local function clear(frame)
	for _, child in ipairs(frame:GetChildren()) do
		if not child:IsA("UIGridLayout") and not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end
end

local function send(op, ...)
	if actionRemote then actionRemote:FireServer(op, ...) end
end

-- Forward: the panel's buttons can be pressed before the server has
-- answered, so they say so rather than doing nothing.
local toast

local function decode(packet)
	if type(packet) ~= "table" then return nil end
	local box = Shared.NewBox(tonumber(packet.size) or 0)
	for i, s in ipairs(packet.slots or {}) do
		if type(s) == "table" then box.slots[i] = { class = s[1], count = s[2] } end
	end
	box.label = packet.label
	return box
end

--=====================================================================
-- TOASTS AND THE HUD
--=====================================================================

function toast(text, isError)
	if not toastHolder then return end
	local t = label(toastHolder, text, {
		Size = UDim2.new(1, 0, 0, 22),
		TextXAlignment = Enum.TextXAlignment.Center,
		Font = Enum.Font.GothamMedium,
		TextColor3 = isError and BAD or Color3.new(1, 1, 1),
		TextStrokeTransparency = 0.5,
		LayoutOrder = math.floor(os.clock() * 1000) % 1e9,   -- newest last, so lowest
	})
	task.delay(2.5, function()
		for i = 1, 10 do
			if not t.Parent then return end
			t.TextTransparency = i / 10
			t.TextStrokeTransparency = 0.5 + i / 20
			task.wait(0.03)
		end
		t:Destroy()
	end)
end

local function renderNeeds()
	if not needsFrame then return end
	local n = data.needs
	needsFrame.Visible = n.on == true and State.playerBody ~= nil
	hungerBar.Size = UDim2.fromScale(math.clamp(n.hunger / 100, 0, 1), 1)
	thirstBar.Size = UDim2.fromScale(math.clamp(n.thirst / 100, 0, 1), 1)
	hungerBar.BackgroundColor3 = n.hunger > 20 and Color3.fromRGB(210, 160, 80) or BAD
	thirstBar.BackgroundColor3 = n.thirst > 20 and Color3.fromRGB(90, 160, 230) or BAD
end

--=====================================================================
-- THE PANEL
--=====================================================================

local function infoOf(slot)
	return slot and Shared.Info(slot.class) or nil
end

local function slotCell(parent, slot, isSelected, onClick)
	local info = infoOf(slot)
	local cell = make("TextButton", {
		AutoButtonColor = true,
		BackgroundColor3 = info and (CATEGORY_COLOR[info.category] or CATEGORY_COLOR.Other) or Color3.fromRGB(36, 38, 43),
		Text = info and info.name or "",
		TextWrapped = true,
		Font = Enum.Font.GothamMedium,
		TextSize = 11,
		TextColor3 = Color3.new(1, 1, 1),
	}, parent)
	corner(cell, 4)
	if isSelected then
		make("UIStroke", { Color = Color3.fromRGB(255, 220, 120), Thickness = 2 }, cell)
	end
	if slot and slot.count > 1 then
		label(cell, tostring(slot.count), {
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -3, 1, -1),
			Size = UDim2.fromOffset(30, 14),
			TextXAlignment = Enum.TextXAlignment.Right,
			TextSize = 12,
			Font = Enum.Font.GothamBold,
		})
	end
	cell.MouseButton1Click:Connect(onClick)
	return cell
end

local render   -- forward

local function selectSlot(kind, index)
	if selected and selected.kind == kind and selected.index == index then
		selected = nil
	else
		selected = { kind = kind, index = index }
	end
	render()
end

local function renderBag()
	clear(bagGrid)
	for i = 1, data.bag.size do
		local cell = slotCell(bagGrid, data.bag.slots[i],
			selected and selected.kind == "bag" and selected.index == i,
			function() selectSlot("bag", i) end)
		cell.LayoutOrder = i
	end
end

local startBuild   -- forward

local function renderDetails()
	clear(details)
	local box = selected and (selected.kind == "bag" and data.bag or data.container)
	local slot = box and box.slots[selected.index]
	local info = infoOf(slot)
	if not info then
		label(details, "Select something in your bag.", { Size = UDim2.new(1, 0, 0, 20), TextColor3 = DIM })
		return
	end

	label(details, slot.count > 1 and ("%s  x%d"):format(info.name, slot.count) or info.name, {
		Size = UDim2.new(1, 0, 0, 20), Font = Enum.Font.GothamBold, TextSize = 16,
	})
	label(details, info.category, {
		Position = UDim2.fromOffset(0, 20), Size = UDim2.new(1, 0, 0, 16), TextColor3 = DIM, TextSize = 12,
	})
	label(details, info.description, {
		Position = UDim2.fromOffset(0, 38), Size = UDim2.new(1, 0, 0, 34),
		TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextSize = 13,
	})

	local row = make("Frame", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 80), Size = UDim2.new(1, 0, 0, 26),
	}, details)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, row)

	local index = selected.index
	if selected.kind == "box" then
		button(row, "Take", function() send("transfer", "box", index) end)
		return
	end
	if info.consume then button(row, "Use", function() send("use", index) end) end
	if info.equip then button(row, "Equip", function() send("equip", index) end) end
	if info.place then
		button(row, "Place", function()
			Client.SetOpen(false)
			startBuild(index, info.class)
		end)
	end
	if data.container then button(row, "Store", function() send("transfer", "bag", index) end) end
	button(row, "Drop", function() send("drop", index, false) end, { Size = UDim2.fromOffset(60, 26) })
	if slot.count > 1 then
		button(row, "Drop all", function() send("drop", index, true) end, { Size = UDim2.fromOffset(70, 26) })
	end
end

local function stationsHere()
	local body = State.playerBody
	return body and Shared.StationsNear(body.Position, Shared.REACH) or {}
end

local function stationsKey(stations)
	local names = {}
	for name in pairs(stations) do table.insert(names, name) end
	table.sort(names)
	return table.concat(names, ",")
end
local lastStations = ""

local function renderCraft()
	clear(craftList)
	local stations = stationsHere()
	lastStations = stationsKey(stations)
	for order, recipe in ipairs(Shared.Recipes()) do
		local atStation = not recipe.station or stations[recipe.station] == true
		local can = atStation and Shared.AfterCraft(data.bag, recipe) ~= nil

		local rowFrame = make("Frame", {
			BackgroundColor3 = Color3.fromRGB(34, 37, 42), Size = UDim2.new(1, -8, 0, 52), LayoutOrder = order,
		}, craftList)
		corner(rowFrame, 4)
		label(rowFrame, recipe.count > 1 and ("%s  x%d"):format(recipe.name, recipe.count) or recipe.name, {
			Position = UDim2.fromOffset(8, 4), Size = UDim2.new(1, -110, 0, 18), Font = Enum.Font.GothamBold,
		})

		local parts = {}
		for _, input in ipairs(recipe.inputs) do
			local have = Shared.Count(data.bag, input.class)
			local color = have >= input.count and "#78d278" or "#e66e64"
			table.insert(parts, ('<font color="%s">%d/%d</font> %s'):format(
				color, math.min(have, input.count), input.count, Shared.Name(input.class)))
		end
		local needs = table.concat(parts, "   ")
		if recipe.station then
			needs = ('<font color="%s">[%s]</font>   '):format(atStation and "#9aa0a6" or "#e66e64", recipe.station) .. needs
		end
		label(rowFrame, needs, {
			Position = UDim2.fromOffset(8, 24), Size = UDim2.new(1, -110, 0, 22),
			RichText = true, TextSize = 12, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top,
		})

		local b = button(rowFrame, "Craft", function() send("craft", recipe.class) end, {
			AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0),
		})
		if not can then
			b.AutoButtonColor = false
			b.BackgroundColor3 = Color3.fromRGB(44, 46, 50)
			b.TextColor3 = DIM
		end
	end
end

local function renderBox()
	clear(boxGrid)
	local box = data.container
	if not box then return end
	for i = 1, box.size do
		local cell = slotCell(boxGrid, box.slots[i],
			selected and selected.kind == "box" and selected.index == i,
			function() selectSlot("box", i) end)
		cell.LayoutOrder = i
	end
end

function render()
	renderNeeds()
	if not (panel and isOpen) then return end
	if tab == "box" and not data.container then tab = "craft" end
	if selected and selected.kind == "box" and not data.container then selected = nil end

	renderBag()
	renderDetails()
	craftList.Visible = tab == "craft"
	boxGrid.Visible = tab == "box"
	rightTitle.Text = tab == "box" and (data.container and data.container.label or "Container") or "Crafting"
	if tab == "craft" then renderCraft() else renderBox() end
end

function Client.SetOpen(open, whichTab)
	if whichTab then tab = whichTab end
	if open == isOpen then
		render()
		return
	end
	isOpen = open
	panel.Visible = open
	Input.SetModal("survival", open)
	if open then
		if build then Client.StopBuild() end
		render()
	else
		selected = nil
		if data.container then send("close") end
	end
end

local function buildGui()
	gui = make("ScreenGui", {
		Name = "Survival", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 5,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, plr:WaitForChild("PlayerGui"))

	-- HUD: needs, toasts, the build hint.
	needsFrame = make("Frame", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -110), Size = UDim2.fromOffset(190, 40), Visible = false,
	}, gui)
	local function bar(y, name)
		label(needsFrame, name, { Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(60, 14), TextSize = 12 })
		local back = make("Frame", {
			BackgroundColor3 = Color3.fromRGB(30, 30, 34), BackgroundTransparency = 0.2,
			Position = UDim2.fromOffset(60, y + 2), Size = UDim2.fromOffset(130, 10),
		}, needsFrame)
		corner(back, 3)
		local fill = make("Frame", { BorderSizePixel = 0, Size = UDim2.fromScale(1, 1) }, back)
		corner(fill, 3)
		return fill
	end
	hungerBar = bar(4, "Hunger")
	thirstBar = bar(22, "Thirst")

	toastHolder = make("Frame", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -160), Size = UDim2.fromOffset(420, 140),
	}, gui)
	make("UIListLayout", {
		VerticalAlignment = Enum.VerticalAlignment.Bottom, SortOrder = Enum.SortOrder.LayoutOrder,
	}, toastHolder)

	hint = label(gui, "", {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 60), Size = UDim2.fromOffset(640, 24),
		TextXAlignment = Enum.TextXAlignment.Center, Font = Enum.Font.GothamMedium,
		TextStrokeTransparency = 0.4, Visible = false,
	})

	-- THE PANEL
	panel = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(820, 470), BackgroundColor3 = PANEL_BG, BackgroundTransparency = 0.05,
		Visible = false,
	}, gui)
	corner(panel, 8)

	label(panel, "BACKPACK", {
		Position = UDim2.fromOffset(14, 8), Size = UDim2.fromOffset(200, 24), Font = Enum.Font.GothamBold, TextSize = 16,
	})
	button(panel, "Put away held", function() send("stash") end, {
		Position = UDim2.fromOffset(230, 8), Size = UDim2.fromOffset(110, 24),
	})
	button(panel, "X", function() Client.SetOpen(false) end, {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 8), Size = UDim2.fromOffset(28, 24),
	})

	bagGrid = make("Frame", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 40), Size = UDim2.fromOffset(372, 248),
	}, panel)
	make("UIGridLayout", {
		CellSize = UDim2.fromOffset(58, 58), CellPadding = UDim2.fromOffset(4, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, bagGrid)

	details = make("Frame", {
		BackgroundColor3 = Color3.fromRGB(30, 33, 38), Position = UDim2.fromOffset(14, 300),
		Size = UDim2.fromOffset(372, 156),
	}, panel)
	corner(details, 6)
	make("UIPadding", {
		PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10),
		PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8),
	}, details)

	-- Right side: tabs, then the crafting list or the open container.
	local tabs = make("Frame", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(400, 8), Size = UDim2.fromOffset(300, 24),
	}, panel)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6) }, tabs)
	button(tabs, "Crafting", function() Client.SetOpen(true, "craft") end)
	button(tabs, "Container", function()
		if data.container then Client.SetOpen(true, "box") else toast("Nothing is open", true) end
	end)

	rightTitle = label(panel, "Crafting", {
		Position = UDim2.fromOffset(600, 8), Size = UDim2.fromOffset(170, 24), TextColor3 = DIM,
		TextXAlignment = Enum.TextXAlignment.Right, TextTruncate = Enum.TextTruncate.AtEnd,
	})

	craftList = make("ScrollingFrame", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(400, 40), Size = UDim2.fromOffset(406, 416),
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 6,
		BorderSizePixel = 0,
	}, panel)
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, craftList)

	boxGrid = make("Frame", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(400, 40), Size = UDim2.fromOffset(406, 416),
		Visible = false,
	}, panel)
	make("UIGridLayout", {
		CellSize = UDim2.fromOffset(58, 58), CellPadding = UDim2.fromOffset(4, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, boxGrid)
end

--=====================================================================
-- BUILD MODE
--=====================================================================

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function builtAncestor(part)
	local at = part
	while at and at ~= workspace do
		if CollectionService:HasTag(at, Shared.TAG_BUILT) then return at end
		at = at.Parent
	end
	return nil
end

local function makeGhost(class)
	local template = ItemRegistry.Model(class)
	if not template then return nil end
	local ghost = template:Clone()
	local all = ghost:GetDescendants()
	table.insert(all, ghost)
	for _, d in ipairs(all) do
		for _, tag in ipairs(CollectionService:GetTags(d)) do CollectionService:RemoveTag(d, tag) end
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
		elseif d:IsA("Light") then
			d.Enabled = false
		end
	end
	ghost.Name = "SurvivalGhost"
	return ghost
end

local function setHint()
	if not build then
		hint.Visible = false
		return
	end
	hint.Visible = true
	if build.class then
		hint.Text = ("Placing %s   --   left click place   R turn   right click take back / exit   B exit")
			:format(Shared.Name(build.class))
	else
		hint.Text = "Build mode   --   aim at something you built and right click to take it back   B exit"
	end
end

local function updateBuild()
	if not build then return end
	if not State.playerBody then
		Client.StopBuild()
		return
	end

	local cam = workspace.CurrentCamera
	-- Built without nils: a hole in this list quietly drops what follows it.
	local ignore = { cam, State.playerBody }
	if State.playerPuppet then table.insert(ignore, State.playerPuppet) end
	local drops = workspace:FindFirstChild("SurvivalDrops")
	if drops then table.insert(ignore, drops) end
	rayParams.FilterDescendantsInstances = ignore
	local origin = cam.CFrame.Position
	local hit = workspace:Raycast(origin, cam.CFrame.LookVector * (Shared.BUILD_REACH + 12), rayParams)

	-- What right click would take back: your own build, under the aim.
	local target = hit and builtAncestor(hit.Instance)
	if target and target:GetAttribute("OwnerId") ~= plr.UserId then target = nil end
	build.target = target
	build.removeHighlight.Adornee = target

	if not build.class then return end
	local ghost = build.ghost
	if not hit then
		ghost.Parent = nil
		build.valid = false
		return
	end

	local center = Shared.RestOn(hit.Position, hit.Normal, build.size, build.yaw, build.grid)
	local frame = Shared.BoxFrame(center, build.yaw)
	ghost:PivotTo(Shared.PivotFor(ghost, frame))
	ghost.Parent = cam

	local body = State.playerBody
	local inReach = (center - body.Position).Magnitude <= Shared.BUILD_REACH + build.size.Magnitude / 2
	local blocked = Shared.Blocked(frame, build.size, ignore) or Shared.PlayerInside(frame, build.size)
	build.center = center
	build.valid = inReach and not blocked
	build.highlight.FillColor = build.valid and GOOD or BAD
	build.highlight.OutlineColor = build.valid and GOOD or BAD
end

function Client.StopBuild()
	if not build then return end
	for _, release in ipairs(build.releases) do release() end
	if build.ghost then build.ghost:Destroy() end
	build.removeHighlight:Destroy()
	if build.conn then build.conn:Disconnect() end
	build = nil
	setHint()
end

-- index/class nil: build mode for taking things back only.
function startBuild(index, class)
	Client.StopBuild()
	local info = class and Shared.Info(class)
	if class and not (info and info.place) then return end

	build = {
		index = index,
		class = class,
		yaw = 0,
		step = info and tonumber(info.place.rotate) or 15,
		grid = info and tonumber(info.place.grid) or 0.5,
		releases = {},
	}
	build.removeHighlight = make("Highlight", {
		FillColor = BAD, OutlineColor = BAD, FillTransparency = 0.6, OutlineTransparency = 0,
		DepthMode = Enum.HighlightDepthMode.Occluded,
	}, workspace.CurrentCamera)

	if class then
		build.ghost = makeGhost(class)
		if not build.ghost then
			toast(Shared.Name(class) .. " has no model to place", true)
			Client.StopBuild()
			return
		end
		local _, size = Shared.Footprint(build.ghost)
		build.size = size
		build.highlight = make("Highlight", {
			FillTransparency = 0.55, OutlineTransparency = 0.1, DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
		}, build.ghost)
	end

	table.insert(build.releases, Input.Claim("+attack", function()
		if build and build.class and build.valid then
			send("place", build.index, build.center, build.yaw)
		end
	end))
	table.insert(build.releases, Input.Claim("+attack2", function()
		if not build then return end
		if build.target then
			send("demolish", build.target)
		else
			Client.StopBuild()
		end
	end))
	table.insert(build.releases, Input.Claim("+reload", function()
		if build and build.class then build.yaw = (build.yaw + build.step) % 360 end
	end))

	build.conn = RunService.RenderStepped:Connect(updateBuild)
	setHint()
end

-- After the server answers a place: keep going while any of it is left.
local function followBuildStack()
	if not (build and build.class) then return end
	local slot = data.bag.slots[build.index]
	if slot and slot.class == build.class then return end
	for i = 1, data.bag.size do
		local s = data.bag.slots[i]
		if s and s.class == build.class then
			build.index = i
			return
		end
	end
	Client.StopBuild()
end

--=====================================================================
-- START
--=====================================================================

function Client.Start(ctx)
	G = ctx.Glacier
	Input = G.Input
	State = G.State
	Shared.DefineCvars(Config)

	buildGui()

	-- KEYS FIRST, before anything that waits: a key that only starts working
	-- once the server has answered is a key that "does nothing".
	Config.Command("inventory", {
		args = {},
		help = "open or close the survival backpack",
		run = function()
			Client.SetOpen(not isOpen)
			return true
		end,
	})
	Config.Command("build", {
		args = {},
		help = "build mode for taking back what you built (place things from the backpack)",
		run = function()
			if build then Client.StopBuild() else startBuild(nil, nil) end
			return true
		end,
	})
	Input.DefineCommand("inventory", { label = "Backpack", order = 40, modalPassthrough = true }, "i")
	Input.DefineCommand("build", { label = "Build mode", order = 41 }, "b")

	UserInputService.InputBegan:Connect(function(input)
		if isOpen and input.KeyCode == Enum.KeyCode.Escape then Client.SetOpen(false) end
	end)

	local okState, stateRemote = pcall(G.Remote, Shared.REMOTE_STATE, 120)
	local okAction, action = pcall(G.Remote, Shared.REMOTE_ACTION, 120)
	if not (okState and okAction) then
		warn("[Survival] the server half never answered -- is the Survival system running there?")
		return
	end
	actionRemote = action

	stateRemote.OnClientEvent:Connect(function(kind, a, b)
		if kind == "state" and type(a) == "table" then
			data.bag = decode(a.bag) or data.bag
			data.container = decode(a.container)
			if type(a.needs) == "table" then data.needs = a.needs end
			followBuildStack()
			render()
		elseif kind == "toast" then
			toast(tostring(a), b == true)
		elseif kind == "open" then
			Client.SetOpen(true, a == "container" and "box" or "craft")
		end
	end)

	-- Stations come and go as you walk; the crafting list says so while open.
	-- Redrawn only when that changes, so a click is never lost to a redraw.
	task.spawn(function()
		while true do
			task.wait(0.5)
			if isOpen and tab == "craft" and stationsKey(stationsHere()) ~= lastStations then
				renderCraft()
			end
			renderNeeds()
		end
	end)

	send("sync")
	print("[Survival] client ready")
end

return Client
