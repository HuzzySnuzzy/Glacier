-- ModuleScript: PaintTool
--
-- Hammer's texture application tool: click a part to give it the current
-- material and colour; Alt+click to pick those up from a part instead.

local UserInputService = game:GetService("UserInputService")

local History = require(script.Parent.History)
local Tools = require(script.Parent.Tools)
local Palette = require(script.Parent.Palette)

local Paint = { Name = "Paint" }

local mouse = nil
local conns = {}

local function onClick()
	local target = mouse and mouse.Target
	if not target or target:IsA("Terrain") then return end

	if UserInputService:IsKeyDown(Enum.KeyCode.LeftAlt) or UserInputService:IsKeyDown(Enum.KeyCode.RightAlt) then
		Palette.Sample(target)
		Tools.Say(("Picked up %s"):format(target.Material.Name))
		return
	end

	local ok, err = History.Record("Paint " .. target.Name, function()
		Palette.ApplyTo(target)
	end)
	if not ok then Tools.Say(err, true) end
end

function Paint.Enable(m)
	mouse = m
	table.insert(conns, m.Button1Down:Connect(onClick))
end

function Paint.Disable()
	for _, c in ipairs(conns) do c:Disconnect() end
	conns = {}
	mouse = nil
end

return Paint
