-- ModuleScript: HotbarWheel
-- Parent: Player (the LocalScript's module folder)
--
-- THE HOTBAR AS A WHEEL, for a controller: hold L1 (+hotbarwheel) and your
-- slots fan out round the middle of the screen; push the look stick towards
-- one and let go of L1 to take it out. The look stick does not turn the
-- camera while the wheel is up (Gamepad.Look).
--
-- LETTING GO WITHOUT PICKING (a tap of L1) puts your hands down: the weapon
-- goes away. Tap again with empty hands and the last one comes back out.
--
-- Bound to anything else (a key), it opens the same and the mouse's
-- direction picks instead.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")

local ItemRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))
local Config       = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Inventory    = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Inventory"))
local ButtonIcons  = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ButtonIcons"))
local State        = require(script.Parent.State)
local Input        = require(script.Parent.Input)
local Gamepad      = require(script.Parent.Gamepad)

local plr = Players.LocalPlayer

local HotbarWheel = {}

local TILE = Vector2.new(92, 54)
local GAP = 18            -- pixels between neighbouring tiles

-- Far enough out that neighbours do not touch: ten slots need a wider ring
-- than four.
local function radiusFor(n)
	if n <= 1 then return 0 end
	return math.max(130, (TILE.X + GAP) / (2 * math.sin(math.pi / n)))
end
local ACCENT = Color3.fromRGB(90, 160, 255)
local PICK_AT = 0.45      -- how far over the stick must be to pick

local ui = nil
local open = false
local picked = nil
local pushed = false      -- the stick (or mouse) went over a slot this time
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

	-- A soft dark ring behind the tiles, sized to them (layout).
	local disc = Instance.new("Frame")
	disc.AnchorPoint = Vector2.new(0.5, 0.5)
	disc.Position = UDim2.fromScale(0.5, 0.5)
	disc.BackgroundColor3 = Color3.new(0, 0, 0)
	disc.BackgroundTransparency = 0.7
	disc.BorderSizePixel = 0
	disc.Parent = gui
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = disc

	-- What is picked, in the middle (where the crosshair was).
	local centre = Instance.new("Frame")
	centre.AnchorPoint = Vector2.new(0.5, 0.5)
	centre.Position = UDim2.fromScale(0.5, 0.5)
	centre.Size = UDim2.fromOffset(150, 58)
	centre.BackgroundColor3 = Color3.fromRGB(20, 22, 27)
	centre.BackgroundTransparency = 0.2
	centre.BorderSizePixel = 0
	centre.Parent = gui
	local centreCorner = Instance.new("UICorner")
	centreCorner.CornerRadius = UDim.new(0, 10)
	centreCorner.Parent = centre
	local centreName = Instance.new("TextLabel")
	centreName.BackgroundTransparency = 1
	centreName.Position = UDim2.fromOffset(8, 6)
	centreName.Size = UDim2.new(1, -16, 0, 26)
	centreName.Font = Enum.Font.GothamBold
	centreName.TextSize = 16
	centreName.TextColor3 = Color3.new(1, 1, 1)
	centreName.TextTruncate = Enum.TextTruncate.AtEnd
	centreName.Text = ""
	centreName.Parent = centre
	local centreNote = Instance.new("TextLabel")
	centreNote.BackgroundTransparency = 1
	centreNote.Position = UDim2.fromOffset(8, 32)
	centreNote.Size = UDim2.new(1, -16, 0, 18)
	centreNote.Font = Enum.Font.Gotham
	centreNote.TextSize = 12
	centreNote.TextColor3 = Color3.fromRGB(150, 156, 170)
	centreNote.Text = ""
	centreNote.Parent = centre

	ui = { gui = gui, disc = disc, centre = centre, centreName = centreName, centreNote = centreNote, tiles = {} }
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
	local n = math.max(Inventory.ShownCount(), 1)
	local radius = radiusFor(n)
	local across = (radius + TILE.X * 0.5 + 26) * 2
	u.disc.Size = UDim2.fromOffset(across, across)
	for i = 1, n do
		local angle = (i - 1) / n * math.pi * 2
		local frame = Instance.new("Frame")
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Position = UDim2.new(0.5, math.sin(angle) * radius, 0.5, -math.cos(angle) * radius)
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
		-- An empty slot is just its number, faint: less to read.
		t.label.Text = item and (nameOf(item) .. (count > 1 and ("  x" .. count) or "")) or ""
		t.label.TextColor3 = Color3.new(1, 1, 1)
		local on = picked == i
		local held = State.activeSlot == i
		-- A grenade is thrown, not taken out (Input.Holdable): dimmed.
		local throwOnly = item and Input.Holdable and not Input.Holdable(i)
		if throwOnly then t.label.TextColor3 = Color3.fromRGB(150, 156, 170) end
		t.stroke.Color = on and ACCENT or (held and Color3.fromRGB(200, 200, 210) or Color3.fromRGB(70, 76, 90))
		t.stroke.Thickness = on and 2 or 1
		t.stroke.Transparency = (item or on) and 0 or 0.6
		t.frame.BackgroundColor3 = on and Color3.fromRGB(40, 64, 104) or Color3.fromRGB(28, 31, 38)
		t.frame.BackgroundTransparency = (item or on) and 0.15 or 0.6
		t.number.TextColor3 = item and Color3.fromRGB(150, 156, 170) or Color3.fromRGB(95, 100, 112)
		t.scale.Scale = on and 1.12 or (item and 1 or 0.82)
	end
	local item = picked and Inventory.Get(State, picked)
	if picked then
		local count = item and (item.count or 1) or 0
		u.centreName.Text = item and nameOf(item) or "Empty"
		local note = ("Slot %d%s"):format(picked == 10 and 0 or picked, count > 1 and ("  ·  x" .. count) or "")
		if item and Input.Holdable and not Input.Holdable(picked) then
			note = ("Thrown with %s, not held"):format(Input.KeyMark("+grenade") or "its key")
		end
		ButtonIcons.Write(u.centreNote, note)
	else
		-- What letting go now does (putAway).
		u.centreName.Text = Inventory.Get(State, State.activeSlot) and "Put away" or "Take out last"
		ButtonIcons.Write(u.centreNote, Gamepad.UsingPad() and ("or push %s at a slot"):format(ButtonIcons.Mark("rightstick")) or "or move the mouse at a slot")
	end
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

-- Nothing picked: hands down, on an empty slot (how the hotbar already
-- means "nothing in hand") or, with every slot full, on none. Already
-- empty-handed, the last thing you held comes back out instead.
local function putAway()
	if not Inventory.Get(State, State.activeSlot) then
		local last = State.lastSlot
		if last and last >= 1 and Inventory.Get(State, last) then Input.SelectSlot(last) end
		return
	end
	for i = 1, Inventory.ShownCount() do
		if not Inventory.Get(State, i) then
			Input.SelectSlot(i)
			return
		end
	end
	Input.SelectSlot(0)
end

local function setOpen(on)
	if open == on then return end
	open = on
	State.wheelOpen = on
	local u = build()
	if on then
		picked = nil
		pushed = false
		mouseAim = Vector2.zero
		layout()
		paint()
		u.gui.Enabled = true
	else
		u.gui.Enabled = false
		if pushed and picked and Inventory.Get(State, picked) then
			if picked ~= State.activeSlot then Input.SelectSlot(picked) end
		elseif not pushed or not picked then
			putAway()
		end
		picked, pushed = nil, false
	end
end

local started = false
function HotbarWheel.Init()
	if started then return end
	started = true

	Input.ActionPressed.Event:Connect(function(cmd)
		if cmd == "+hotbarwheel" and Config.sv_hotbar ~= false and not Input.IsModal() then setOpen(true) end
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
		if slot ~= picked then
			picked = slot
			if slot then pushed = true end
		end
		paint()
	end)
end

function HotbarWheel.IsOpen() return open end

return HotbarWheel
