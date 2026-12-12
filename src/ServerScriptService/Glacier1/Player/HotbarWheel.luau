-- ModuleScript: HotbarWheel
-- Parent: Player (the LocalScript's module folder)
--
-- THE HOTBAR AS A WHEEL, for a controller: hold L1 (+hotbarwheel) and your
-- slots fan out round the middle of the screen; push the look stick towards
-- one and let go of L1 to take it out. The look stick does not turn the
-- camera while the wheel is up (Gamepad.Look), and letting go with the stick
-- in the middle changes nothing.
--
-- Bound to anything else (a key), it opens the same and the mouse's
-- direction picks instead.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")

local ItemRegistry = require(ReplicatedStorage:WaitForChild("ItemRegistry"))
local Inventory    = require(ReplicatedStorage:WaitForChild("Inventory"))
local State        = require(script.Parent.State)
local Input        = require(script.Parent.Input)
local Gamepad      = require(script.Parent.Gamepad)

local plr = Players.LocalPlayer

local HotbarWheel = {}

local RADIUS = 150
local TILE = Vector2.new(118, 54)
local ACCENT = Color3.fromRGB(90, 160, 255)
local PICK_AT = 0.45      -- how far over the stick must be to pick

local ui = nil
local open = false
local picked = nil
local mouseAim = Vector2.zero

local function build()
	if ui and ui.gui.Parent then return ui end
	local gui = Instance.new("ScreenGui")
	gui.Name = "HotbarWheel"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 40
	gui.Enabled = false
	gui.Parent = plr:WaitForChild("PlayerGui")

	local disc = Instance.new("Frame")
	disc.AnchorPoint = Vector2.new(0.5, 0.5)
	disc.Position = UDim2.fromScale(0.5, 0.5)
	disc.Size = UDim2.fromOffset((RADIUS + TILE.X) * 2, (RADIUS + TILE.X) * 2)
	disc.BackgroundColor3 = Color3.new(0, 0, 0)
	disc.BackgroundTransparency = 0.55
	disc.BorderSizePixel = 0
	disc.Parent = gui
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = disc

	local centre = Instance.new("TextLabel")
	centre.AnchorPoint = Vector2.new(0.5, 0.5)
	centre.Position = UDim2.fromScale(0.5, 0.5)
	centre.Size = UDim2.fromOffset(180, 60)
	centre.BackgroundTransparency = 1
	centre.Font = Enum.Font.GothamBold
	centre.TextSize = 18
	centre.TextColor3 = Color3.new(1, 1, 1)
	centre.TextWrapped = true
	centre.TextStrokeTransparency = 0.6
	centre.Text = ""
	centre.Parent = gui

	ui = { gui = gui, disc = disc, centre = centre, tiles = {} }
	return ui
end

local function nameOf(item)
	local stats = item and ItemRegistry.Stats(item.class)
	local name = (type(stats) == "table" and (stats.displayName or stats.name)) or (item and item.class) or ""
	return tostring(name)
end

-- The tiles round the wheel: slot 1 at the top, on clockwise.
local function layout()
	local u = build()
	for _, t in ipairs(u.tiles) do t.frame:Destroy() end
	table.clear(u.tiles)
	local n = math.max(Inventory.ActiveCount(), 1)
	for i = 1, n do
		local angle = (i - 1) / n * math.pi * 2
		local frame = Instance.new("Frame")
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Position = UDim2.new(0.5, math.sin(angle) * RADIUS, 0.5, -math.cos(angle) * RADIUS)
		frame.Size = UDim2.fromOffset(TILE.X, TILE.Y)
		frame.BackgroundColor3 = Color3.fromRGB(28, 31, 38)
		frame.BackgroundTransparency = 0.15
		frame.BorderSizePixel = 0
		frame.Parent = u.gui
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = frame
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(70, 76, 90)
		stroke.Thickness = 1
		stroke.Parent = frame
		local scale = Instance.new("UIScale")
		scale.Parent = frame

		local number = Instance.new("TextLabel")
		number.BackgroundTransparency = 1
		number.Position = UDim2.fromOffset(8, 4)
		number.Size = UDim2.fromOffset(24, 14)
		number.Font = Enum.Font.GothamBold
		number.TextSize = 11
		number.TextXAlignment = Enum.TextXAlignment.Left
		number.TextColor3 = Color3.fromRGB(150, 156, 170)
		number.Text = tostring(i == 10 and 0 or i)
		number.Parent = frame

		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromOffset(8, 18)
		label.Size = UDim2.new(1, -16, 0, 30)
		label.Font = Enum.Font.GothamMedium
		label.TextSize = 13
		label.TextWrapped = true
		label.TextTruncate = Enum.TextTruncate.AtEnd
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextYAlignment = Enum.TextYAlignment.Top
		label.TextColor3 = Color3.new(1, 1, 1)
		label.Parent = frame

		table.insert(u.tiles, { frame = frame, stroke = stroke, scale = scale, label = label, number = number })
	end
end

local function paint()
	local u = build()
	for i, t in ipairs(u.tiles) do
		local item = Inventory.Get(State, i)
		local count = item and (item.count or 1) or 0
		t.label.Text = item and (nameOf(item) .. (count > 1 and ("  x" .. count) or "")) or "empty"
		t.label.TextColor3 = item and Color3.new(1, 1, 1) or Color3.fromRGB(110, 115, 128)
		local on = picked == i
		local held = State.activeSlot == i
		t.stroke.Color = on and ACCENT or (held and Color3.fromRGB(200, 200, 210) or Color3.fromRGB(70, 76, 90))
		t.stroke.Thickness = on and 2 or 1
		t.frame.BackgroundColor3 = on and Color3.fromRGB(40, 64, 104) or Color3.fromRGB(28, 31, 38)
		t.scale.Scale = on and 1.12 or 1
	end
	local item = picked and Inventory.Get(State, picked)
	u.centre.Text = picked and (item and nameOf(item) or "empty") or "Push the stick at a slot"
end

-- The slot the stick (or the mouse) points at, or the last one when it is
-- back in the middle.
local function aimSlot()
	local dir = Gamepad.UsingPad() and Gamepad.RightStick() or mouseAim
	local n = #(ui and ui.tiles or {})
	if n == 0 or dir.Magnitude < PICK_AT then return picked end
	-- 0 is up, clockwise (the stick's Y is up).
	local angle = math.atan2(dir.X, dir.Y)
	if angle < 0 then angle += math.pi * 2 end
	local step = math.pi * 2 / n
	return (math.floor(angle / step + 0.5) % n) + 1
end

local function setOpen(on)
	if open == on then return end
	open = on
	State.wheelOpen = on
	local u = build()
	if on then
		picked = nil
		mouseAim = Vector2.zero
		layout()
		paint()
		u.gui.Enabled = true
	else
		u.gui.Enabled = false
		if picked and Inventory.Get(State, picked) and picked ~= State.activeSlot then
			Input.SelectSlot(picked)
		end
		picked = nil
	end
end

local started = false
function HotbarWheel.Init()
	if started then return end
	started = true

	Input.ActionPressed.Event:Connect(function(cmd)
		if cmd == "+hotbarwheel" and not Input.IsModal() then setOpen(true) end
	end)

	-- Off the pad: the mouse's travel picks, as a stick would.
	UserInputService.InputChanged:Connect(function(input)
		if open and input.UserInputType == Enum.UserInputType.MouseMovement then
			local d = Vector2.new(input.Delta.X, -input.Delta.Y) / 60
			mouseAim = mouseAim + d
			if mouseAim.Magnitude > 1 then mouseAim = mouseAim.Unit end
		end
	end)

	RunService.RenderStepped:Connect(function()
		if not open then return end
		if not Input.IsDown("+hotbarwheel") or Input.IsModal() then
			setOpen(false)
			return
		end
		local slot = aimSlot()
		if slot ~= picked then picked = slot end
		paint()
	end)
end

function HotbarWheel.IsOpen() return open end

return HotbarWheel
