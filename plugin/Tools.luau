-- ModuleScript: Tools
--
-- Which editing tool has the mouse. One at a time, like Hammer's tool bar:
-- Select, Block, Paint, Prop. While one is on, the plugin holds the mouse
-- (so Studio's own select-on-click is off) and a few keys work everywhere:
--
--   [  ]   finer / coarser grid
--   Esc    cancel what the tool is doing; again, back to Select; again, off

local UserInputService = game:GetService("UserInputService")

local Grid = require(script.Parent.Grid)

local Tools = {}

Tools.Changed = Instance.new("BindableEvent")   -- the active tool changed
Tools.Status = Instance.new("BindableEvent")    -- (text, isError) for the panel

local plugin, mouse
local registry = {}
local current = nil

function Tools.Register(tool)
	registry[tool.Name] = tool
end

function Tools.Current()
	return current and current.Name or nil
end

function Tools.Say(text, isError)
	Tools.Status:Fire(text, isError)
end

-- nil turns every tool off and hands the mouse back to Studio.
function Tools.Set(name)
	local nextTool = name and registry[name] or nil
	if nextTool == current then return end

	local was = current
	current = nil
	if was then was.Disable() end

	if nextTool then
		if not plugin:IsActivated() then plugin:Activate(true) end
		-- Previews, handles' proxy and grid anchors all live under the camera;
		-- this keeps them out of mouse.Target.
		mouse.TargetFilter = workspace.CurrentCamera
		current = nextTool
		nextTool.Enable(mouse)
	elseif plugin:IsActivated() then
		plugin:Deactivate()
	end

	Tools.Changed:Fire()
end

function Tools.Init(p)
	plugin = p
	mouse = p:GetMouse()

	-- Studio took the mouse back: one of its own tools, or another plugin.
	p.Deactivation:Connect(function()
		if current then
			local was = current
			current = nil
			was.Disable()
			Tools.Changed:Fire()
		end
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not current then return end
		local key = input.KeyCode
		if key == Enum.KeyCode.LeftBracket then
			Grid.Finer()
		elseif key == Enum.KeyCode.RightBracket then
			Grid.Coarser()
		elseif key == Enum.KeyCode.Escape then
			if current.Cancel and current.Cancel() then return end
			if current.Name == "Select" then Tools.Set(nil) else Tools.Set("Select") end
		elseif current.OnKey then
			current.OnKey(input)
		end
	end)
end

return Tools
