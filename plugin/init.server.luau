-- Plugin: Glacier Map Tools
--
-- A level editor in the spirit of Hammer, inside Studio:
--
--   SELECT  click parts; drag handles to move, resize and rotate on the grid
--   BLOCK   drag on any surface to draw a brush -- floors, walls, foundations
--   PAINT   click to apply the palette's material and colour; Alt picks one up
--   PROP    place things from ServerStorage.Props
--
-- plus a grid with [ and ] to change it, operations on the selection (nudge,
-- duplicate, rotate, snap to grid, make hollow), the maps in
-- ReplicatedStorage.Maps, and the engine's tags as toggles. Every change is a
-- single Ctrl+Z.
--
-- Build:  rojo build plugin.project.json --plugin GlacierMapTools.rbxm
--
-- Written in the Lua 5.1 subset of Luau (no +=, no if-expressions) so that
-- `luac -p` can syntax-check it; tools/check_place.py does.

local RunService = game:GetService("RunService")

-- Edit mode only. Studio runs a plugin in the play session's DataModels as
-- well, where editing would be editing a copy that is about to be thrown away.
if RunService:IsRunning() then return end

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Selection = game:GetService("Selection")

local UI = require(script.UI)
local Grid = require(script.Grid)
local Palette = require(script.Palette)
local Tools = require(script.Tools)
local Maps = require(script.Maps)
local Tags = require(script.Tags)
local Overlay = require(script.Overlay)
local Brushes = require(script.Brushes)
local SelectTool = require(script.SelectTool)
local BlockTool = require(script.BlockTool)
local PaintTool = require(script.PaintTool)
local Props = require(script.Props)

Grid.Init(plugin)
Palette.Init(plugin)
Maps.Init(plugin)
Tools.Init(plugin)
Tools.Register(SelectTool)
Tools.Register(BlockTool)
Tools.Register(PaintTool)
Tools.Register(Props)

local toolbar = plugin:CreateToolbar("Glacier")
local button = toolbar:CreateButton("GlacierMapTools",
	"Build Glacier maps: brushes, props, materials and tags", "", "Map Tools")
button.ClickableWhenViewportHidden = true

local widget = plugin:CreateDockWidgetPluginGui("GlacierMapTools",
	DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Right, false, false, 330, 640, 270, 340))
widget.Title = "Glacier Map Tools"
widget.Name = "GlacierMapTools"
widget.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

--=====================================================================
-- PANEL
--=====================================================================

local root, status
local toolsBody, contextBody, paletteBody, mapsBody, tagsBody

-- The tool whose settings the panel shows: the live one, or the last one
-- picked, so it can be set up before it is switched on.
local shown = "Select"

local TOOL_LABELS = { Select = "Select", Block = "Block", Paint = "Paint", Prop = "Prop" }
local TOOL_ORDER = { "Select", "Block", "Paint", "Prop" }

local HINTS = {
	Select = "Click to select, Shift+click to add, Alt+click takes the whole group. "
		.. "Drag the handles. Alt+arrows and Alt+PgUp/PgDn nudge. [ ] grid, Esc off.",
	Block = "Drag on any surface -- or empty space, for the ground at y = 0 -- to "
		.. "draw a brush rising Height off it. [ ] grid, Esc cancels.",
	Paint = "Click a part to give it the palette's material and colour. Alt+click "
		.. "picks them up from a part.",
	Prop = "Click to place. R / Shift+R turn it by the grid angle. Placed props "
		.. "go in the open map's Props folder.",
}

local function setStatus(text, isError)
	if not status then return end
	status.Text = text or ""
	status.TextColor3 = UI.Color(isError and "ErrorText" or "DimmedText")
end

-- For the (ok, err) every action returns.
local function report(ok, err, success)
	if ok then
		if success then setStatus(success) end
	else
		setStatus(err or "that did not work", true)
	end
end

local renderTools, renderContext, renderPalette, renderMaps, renderTags

renderTools = function()
	UI.Clear(toolsBody)
	local current = Tools.Current()

	local row = UI.Row(toolsBody)
	for _, name in ipairs(TOOL_ORDER) do
		UI.Button(row, TOOL_LABELS[name], function()
			shown = name
			if Tools.Current() == name then Tools.Set(nil) else Tools.Set(name) end
		end, { width = 66, active = current == name })
	end

	local grid = UI.Row(toolsBody)
	UI.Button(grid, "[", function() Grid.Finer() end, { width = 24 })
	UI.Label(grid, ("Grid %s"):format(Grid.Label(Grid.size)), { width = UDim.new(0, 58) })
	UI.Button(grid, "]", function() Grid.Coarser() end, { width = 24 })
	UI.Button(grid, Grid.snap and "Snap on" or "Snap off", function() Grid.ToggleSnap() end,
		{ width = 70, active = Grid.snap })
	UI.Button(grid, ("%d deg"):format(Grid.angle), function() Grid.CycleAngle() end, { width = 58 })

	if not current then
		UI.Label(toolsBody, "No tool on: Studio has the mouse.", { dim = true, small = true })
	end
end

local function selectContext(body)
	local modes = UI.Row(body)
	for _, mode in ipairs(SelectTool.MODES) do
		UI.Button(modes, mode, function() SelectTool.SetMode(mode) end,
			{ width = 84, active = SelectTool.mode == mode })
	end

	UI.Label(body, "Nudge (one grid step, relative to the view)", { dim = true, small = true })
	local nudge = UI.Row(body)
	for _, pair in ipairs({ { "Left", "left" }, { "Fwd", "forward" }, { "Back", "back" }, { "Right", "right" } }) do
		UI.Button(nudge, pair[1], function() report(Brushes.NudgeView(pair[2])) end, { width = 62 })
	end
	local vertical = UI.Row(body)
	UI.Button(vertical, "Up", function() report(Brushes.NudgeView("up")) end, { width = 62 })
	UI.Button(vertical, "Down", function() report(Brushes.NudgeView("down")) end, { width = 62 })

	local edit = UI.Row(body)
	UI.Button(edit, "Duplicate", function() report(Brushes.Duplicate()) end, { width = 96 })
	UI.Button(edit, "Delete", function() report(Brushes.Delete()) end, { width = 70 })
	UI.Button(edit, "Snap", function() report(Brushes.SnapToGrid(), nil, "Snapped to the grid") end, { width = 70 })

	local turn = UI.Row(body)
	UI.Button(turn, ("Rotate %d"):format(Grid.angle), function()
		report(Brushes.Rotate(Grid.angle))
	end, { width = 96 })
	UI.Button(turn, ("Rotate -%d"):format(Grid.angle), function()
		report(Brushes.Rotate(-Grid.angle))
	end, { width = 96 })

	UI.Button(body, ("Make hollow  (walls %s thick)"):format(Grid.Label(Grid.size)), function()
		report(Brushes.Hollow(Grid.size), nil, "Hollowed")
	end)
end

local function blockContext(body)
	local shapes = UI.Row(body)
	for _, shape in ipairs(BlockTool.SHAPES) do
		UI.Button(shapes, shape, function() BlockTool.SetShape(shape) end,
			{ width = 84, active = BlockTool.shape == shape })
	end

	local height = UI.Row(body)
	UI.Label(height, "Height", { width = UDim.new(0, 50) })
	UI.Button(height, "-", function()
		report(BlockTool.SetHeight(math.max(Grid.size, BlockTool.height - Grid.size)))
	end, { width = 24 })
	local box = UI.TextBox(height, "studs", UDim.new(0, 60))
	box.Text = Grid.Label(BlockTool.height)
	box.FocusLost:Connect(function()
		local ok, err = BlockTool.SetHeight(box.Text)
		if not ok then
			report(ok, err)
			box.Text = Grid.Label(BlockTool.height)
		end
	end)
	UI.Button(height, "+", function()
		report(BlockTool.SetHeight(BlockTool.height + Grid.size))
	end, { width = 24 })
end

local function propContext(body)
	local list = Props.List()
	if #list == 0 then
		UI.Label(body, "ServerStorage.Props is empty -- put Models or Parts in it.",
			{ dim = true, small = true })
	end
	local chosen = Props.Chosen()
	for _, prop in ipairs(list) do
		UI.Button(body, prop.Name, function() Props.Choose(prop) end,
			{ active = chosen == prop and Tools.Current() == "Prop", left = true })
	end
end

renderContext = function()
	UI.Clear(contextBody)
	if shown == "Select" then selectContext(contextBody)
	elseif shown == "Block" then blockContext(contextBody)
	elseif shown == "Prop" then propContext(contextBody)
	end
	UI.Label(contextBody, HINTS[shown] or "", { dim = true, small = true })
end

renderPalette = function()
	UI.Clear(paletteBody)
	UI.Label(paletteBody, ("%s, #%s"):format(Palette.material, Palette.color:ToHex()), { dim = true })

	local materials = UI.Grid(paletteBody, 96, 22)
	for _, name in ipairs(Palette.MATERIALS) do
		UI.Button(materials, name, function() Palette.SetMaterial(name) end,
			{ active = Palette.material == name })
	end

	local chips = UI.Grid(paletteBody, 22, 22)
	for _, color in ipairs(Palette.COLORS) do
		UI.Swatch(chips, color, function() Palette.SetColor(color) end,
			color:ToHex() == Palette.color:ToHex())
	end

	local hex = UI.Row(paletteBody)
	local box = UI.TextBox(hex, "hex, e.g. d97326", UDim.new(1, -66))
	UI.Button(hex, "Set", function() report(Palette.SetHex(box.Text)) end, { width = 60 })
end

renderMaps = function()
	UI.Clear(mapsBody)
	local current = Maps.Current()

	if current then
		local row = UI.Row(mapsBody)
		UI.Label(row, "Open: " .. current.Name, { width = UDim.new(1, -138), bold = true })
		UI.Button(row, "Close", function()
			report(Maps.Close())
			renderMaps()
		end, { width = 60 })
		UI.Button(row, "Export", function()
			local name = current.Name
			local ok, err = Maps.Export()
			report(ok, err, ("Exported %s. It belongs in src/ReplicatedStorage/Maps/ -- "
				.. "if the repo also has %s.model.json, delete that one."):format(name, name))
		end, { width = 66 })
		UI.Label(mapsBody, "Press Play to test it: an open map loads instead of mp_startmap. "
			.. "New brushes go in its Geometry folder, props in Props.", { dim = true, small = true })
	else
		UI.Label(mapsBody, "No map open -- new things go straight into Workspace.",
			{ dim = true, small = true })
	end

	for _, map in ipairs(Maps.List()) do
		local row = UI.Row(mapsBody)
		UI.Label(row, map.Name, { width = UDim.new(1, -66) })
		UI.Button(row, "Open", function()
			report(Maps.Open(map), nil, "Opened " .. map.Name)
			renderMaps()
		end, { width = 60 })
	end

	local row = UI.Row(mapsBody)
	local box = UI.TextBox(row, "new map name", UDim.new(1, -66))
	UI.Button(row, "New", function()
		local name = box.Text
		local ok, err = Maps.New(name)
		report(ok, err, "Created " .. name)
		renderMaps()
	end, { width = 60 })
end

renderTags = function()
	UI.Clear(tagsBody)
	local selected = Selection:Get()
	UI.Label(tagsBody, #selected == 0 and "Select something to tag it."
		or ("%d selected"):format(#selected), { dim = true })

	local rows, known = Tags.Rows()
	for _, entry in ipairs(rows) do
		local state = "none"
		if #selected > 0 then state = Tags.State(entry.name, selected) end
		local mark = "[  ]"
		if state == "all" then mark = "[x]" elseif state == "some" then mark = "[-]" end
		UI.Button(tagsBody, ("%s  %s   %s"):format(mark, entry.label, entry.name), function()
			report(Tags.Toggle(entry.name, Selection:Get()))
			renderTags()
		end, { active = state == "all", left = true })
		if entry.help then
			UI.Label(tagsBody, entry.help, { dim = true, small = true })
		end
	end

	local others = Tags.Others(selected, known)
	if #others > 0 then
		UI.Label(tagsBody, "Other tags on the selection", { bold = true })
		for _, name in ipairs(others) do
			local mark = "[-]"
			if Tags.State(name, selected) == "all" then mark = "[x]" end
			UI.Button(tagsBody, ("%s  %s"):format(mark, name), function()
				report(Tags.Toggle(name, Selection:Get()))
				renderTags()
			end, { left = true })
		end
	end

	local row = UI.Row(tagsBody)
	local box = UI.TextBox(row, "another tag, e.g. spawn_CT", UDim.new(1, -66))
	UI.Button(row, "Add", function()
		report(Tags.Add(box.Text, Selection:Get()))
		renderTags()
	end, { width = 60 })
end


local function build()
	if root then root:Destroy() end

	root = Instance.new("ScrollingFrame")
	root.Size = UDim2.fromScale(1, 1)
	root.CanvasSize = UDim2.new()
	root.AutomaticCanvasSize = Enum.AutomaticSize.Y
	root.ScrollingDirection = Enum.ScrollingDirection.Y
	root.ScrollBarThickness = 6
	root.BorderSizePixel = 0
	root.BackgroundColor3 = UI.Color("MainBackground")
	root.Parent = widget

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 14)
	pad.Parent = root
	UI.List(root, 12)

	status = UI.Label(root, "", { dim = true, small = true })
	toolsBody = UI.Section(root, "TOOLS")
	contextBody = UI.Section(root, "TOOL")
	paletteBody = UI.Section(root, "PALETTE")
	mapsBody = UI.Section(root, "MAPS")
	tagsBody = UI.Section(root, "TAGS")

	renderTools()
	renderContext()
	renderPalette()
	renderMaps()
	renderTags()
end

-- Coalesced: a burst of changes is one rebuild at the end of the frame.
local pending = {}
local scheduled = false
local function refresh(which)
	if not widget.Enabled or not root then return end
	pending[which] = true
	if scheduled then return end
	scheduled = true
	task.defer(function()
		scheduled = false
		local todo = pending
		pending = {}
		if not root then return end
		if todo.tools then renderTools() end
		if todo.context then renderContext() end
		if todo.palette then renderPalette() end
		if todo.maps then renderMaps() end
		if todo.tags then renderTags() end
	end)
end

--=====================================================================
-- WIRING
--=====================================================================

local function onEnabled()
	button:SetActive(widget.Enabled)
	Overlay.SetEnabled(widget.Enabled)
	if widget.Enabled then
		build()
	else
		Tools.Set(nil)
	end
end

button.Click:Connect(function()
	widget.Enabled = not widget.Enabled
end)
widget:GetPropertyChangedSignal("Enabled"):Connect(onEnabled)

Tools.Changed.Event:Connect(function()
	if Tools.Current() then shown = Tools.Current() end
	refresh("tools")
	refresh("context")
end)
Tools.Status.Event:Connect(setStatus)
Grid.Changed.Event:Connect(function()
	refresh("tools")
	refresh("context")
end)
SelectTool.Changed.Event:Connect(function() refresh("context") end)
BlockTool.Changed.Event:Connect(function() refresh("context") end)
Props.Changed.Event:Connect(function() refresh("context") end)
Palette.Changed.Event:Connect(function() refresh("palette") end)
Selection.SelectionChanged:Connect(function() refresh("tags") end)

-- Maps come and go from ReplicatedStorage.Maps and Workspace (opening one
-- moves it between the two); props from ServerStorage.Props.
ReplicatedStorage.DescendantAdded:Connect(function() refresh("maps") end)
ReplicatedStorage.DescendantRemoving:Connect(function() refresh("maps") end)
workspace.ChildAdded:Connect(function() refresh("maps") end)
workspace.ChildRemoved:Connect(function() refresh("maps") end)
ServerStorage.DescendantAdded:Connect(function() refresh("context") end)
ServerStorage.DescendantRemoving:Connect(function() refresh("context") end)

settings().Studio.ThemeChanged:Connect(function()
	if widget.Enabled then build() end
end)

plugin.Unloading:Connect(function()
	Tools.Set(nil)
	Overlay.SetEnabled(false)
end)

onEnabled()
