-- Plugin: Glacier Map Tools
--
-- Build with:  rojo build plugin.project.json --plugin GlacierMapTools.rbxm
-- (writes straight into Studio's plugins folder; restart Studio or reload
-- plugins to pick up a rebuild). Plugins tab -> Glacier -> Map Tools.
--
-- MAPS   open a map from ReplicatedStorage.Maps to edit it in Workspace, close
--        it back, start a new one, or export it to a file for the repo. Press
--        Play with a map open and that map is the one that loads.
-- PROPS  pick from ServerStorage.Props and click to place, on the grid.
-- TAGS   the engine's tags (ReplicatedStorage.MapTags) as toggles on whatever
--        is selected, each saying what it does.
--
-- And an arrow over every spawn while the panel is open.

local RunService = game:GetService("RunService")

-- Edit mode only. Studio runs a plugin in the play session's DataModels as
-- well, where moving maps around would be editing a copy that is about to be
-- thrown away.
if RunService:IsRunning() then return end

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Selection = game:GetService("Selection")

local UI = require(script.UI)
local Maps = require(script.Maps)
local Props = require(script.Props)
local Tags = require(script.Tags)
local Overlay = require(script.Overlay)

Maps.Init(plugin)
Props.Init(plugin)

local toolbar = plugin:CreateToolbar("Glacier")
local button = toolbar:CreateButton("GlacierMapTools",
	"Maps, props and tags for Glacier map building", "", "Map Tools")
button.ClickableWhenViewportHidden = true

local widget = plugin:CreateDockWidgetPluginGui("GlacierMapTools",
	DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Right, false, false, 320, 560, 260, 320))
widget.Title = "Glacier Map Tools"
widget.Name = "GlacierMapTools"
widget.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

--=====================================================================
-- PANEL
--=====================================================================

local root, status, mapsBody, propsBody, tagsBody

local function setStatus(text, kind)
	if not status then return end
	status.Text = text or ""
	status.TextColor3 = UI.Color(kind == "error" and "ErrorText" or "DimmedText")
end

-- For the (ok, err) every action returns.
local function report(ok, err, success)
	if ok then
		if success then setStatus(success) end
	else
		setStatus(err or "that did not work", "error")
	end
end

local renderMaps, renderProps, renderTags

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
		UI.Label(mapsBody, "Press Play to test it: an open map loads instead of mp_startmap.",
			{ dim = true, small = true })
	else
		UI.Label(mapsBody, "No map open.", { dim = true })
	end

	local list = Maps.List()
	if #list == 0 and not current then
		UI.Label(mapsBody, "ReplicatedStorage.Maps is empty.", { dim = true, small = true })
	end
	for _, map in ipairs(list) do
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

renderProps = function()
	UI.Clear(propsBody)

	local row = UI.Row(propsBody)
	UI.Button(row, Props.grid == 0 and "Grid: off" or ("Grid: %d"):format(Props.grid), function()
		Props.CycleGrid()
		renderProps()
	end, { width = 90 })
	UI.Button(row, ("Rotate: %d deg"):format(Props.step), function()
		Props.CycleStep()
		renderProps()
	end, { width = 100 })

	local list = Props.List()
	if #list == 0 then
		UI.Label(propsBody, "ServerStorage.Props is empty -- put Models or Parts in it.",
			{ dim = true, small = true })
	end
	for _, prop in ipairs(list) do
		local live = Props.Active() == prop
		UI.Button(propsBody, prop.Name, function()
			if Props.Active() == prop then Props.Stop() else Props.Start(prop) end
		end, { active = live, left = true })
	end

	UI.Label(propsBody, "Click a prop, then click in the world. R rotates, Shift+R back, "
		.. "Esc stops. Props go in the open map's Props folder.", { dim = true, small = true })
end

renderTags = function()
	UI.Clear(tagsBody)
	local selected = Selection:Get()
	UI.Label(tagsBody, #selected == 0 and "Select something to tag it."
		or ("%d selected"):format(#selected), { dim = true })

	local rows, known = Tags.Rows()
	for _, entry in ipairs(rows) do
		local state = #selected > 0 and Tags.State(entry.name, selected) or "none"
		local box = state == "all" and "[x]" or (state == "some" and "[-]" or "[  ]")
		UI.Button(tagsBody, ("%s  %s   %s"):format(box, entry.label, entry.name), function()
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
			local state = Tags.State(name, selected)
			local box = state == "all" and "[x]" or "[-]"
			UI.Button(tagsBody, ("%s  %s"):format(box, name), function()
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
	UI.List(root, 14)

	status = UI.Label(root, "", { dim = true, small = true })
	mapsBody = UI.Section(root, "MAPS")
	propsBody = UI.Section(root, "PROPS")
	tagsBody = UI.Section(root, "TAGS")

	renderMaps()
	renderProps()
	renderTags()
end

-- Coalesced: a burst of changes (a map moving, its children arriving) is one
-- rebuild at the end of the frame, not one per event.
local pending = {}
local function refresh(which)
	if not widget.Enabled then return end
	local first = next(pending) == nil
	pending[which] = true
	if not first then return end
	task.defer(function()
		local todo = pending
		pending = {}
		if not root then return end
		if todo.maps then renderMaps() end
		if todo.props then renderProps() end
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
		Props.Stop()
	end
end

button.Click:Connect(function()
	widget.Enabled = not widget.Enabled
end)
widget:GetPropertyChangedSignal("Enabled"):Connect(onEnabled)

Selection.SelectionChanged:Connect(function() refresh("tags") end)
Props.Changed.Event:Connect(function()
	refresh("props")
	local prop = Props.Active()
	setStatus(prop and ("Placing %s"):format(prop.Name) or "")
end)

-- Maps come and go from ReplicatedStorage.Maps and Workspace (opening one
-- moves it between the two); props from ServerStorage.Props.
ReplicatedStorage.DescendantAdded:Connect(function() refresh("maps") end)
ReplicatedStorage.DescendantRemoving:Connect(function() refresh("maps") end)
workspace.ChildAdded:Connect(function() refresh("maps") end)
workspace.ChildRemoved:Connect(function() refresh("maps") end)
ServerStorage.DescendantAdded:Connect(function() refresh("props") end)
ServerStorage.DescendantRemoving:Connect(function() refresh("props") end)

settings().Studio.ThemeChanged:Connect(function()
	if widget.Enabled then build() end
end)

plugin.Unloading:Connect(function()
	Props.Stop()
	Overlay.SetEnabled(false)
end)

onEnabled()
