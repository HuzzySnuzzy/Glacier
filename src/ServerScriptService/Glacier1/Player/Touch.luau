-- ModuleScript: Player/Touch
-- TOUCH CONTROLS: the engine on a phone or a tablet.
--
-- What it draws, in the screen's safe area (clear of a notch or Dynamic
-- Island, the rounded corners, the home bar and Roblox's own buttons):
--
--   LEFT THUMB   a stick wherever you put your thumb down on the left of
--                the screen. How far you push it is how fast you go; push
--                it on past the ring, forwards, and you sprint (the arrow
--                above it lights) until you stop. In a car it steers and
--                drives.
--   RIGHT THUMB  drag anywhere that is not a button to look. FIRE is the big
--                button; drag from it and you look while you fire. Round it:
--                AIM (a tap in, a tap out), JUMP, CROUCH (tap; hold to go
--                prone), RELOAD, GRENADE, MELEE and SWAP (the next weapon).
--                USE comes up when there is something to use (hold it).
--   TOP          MENU, SCORES, CHAT, LIGHT, VIEW, and any a pack adds
--                (Input.DefineCommand's `touch`, or Touch.AddButton).
--   HOTBAR       tap a slot to take it up.
--
-- On with cl_touch 1 (auto: a touch screen, last touched), 2 (always) or
-- 0 (never). The rest is the Touch page in Settings: cl_touch_sens,
-- cl_touch_scale, cl_touch_opacity, cl_touch_aimassist,
-- cl_touch_autosprint, cl_touch_leftfire, cl_touch_lefty.
--
-- Presses go through Input like any key's (Touch.Init gets its TouchDown
-- and TouchUp), so a pack's Input.Claim and the rest see them the same.
-- While touch controls are up, State.touchUI is true and the local
-- player's GlacierTouch attribute says so, for a pack's own HUD.

local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local State = require(script.Parent.State)

local Touch = {}
-- Fires (on) when the controls come up or go away.
Touch.Changed = Instance.new("BindableEvent")

local plr = Players.LocalPlayer
local api = nil          -- Touch.Init's: { down, up, isModal, target, slotAt }

--=====================================================================
-- IN USE
--=====================================================================

local lastWasTouch = UserInputService.TouchEnabled
	and not (UserInputService.KeyboardEnabled or UserInputService.MouseEnabled or UserInputService.GamepadEnabled)

-- Whether touch is how you are playing: on a touch screen you last
-- touched (cl_touch 1), always (2), never (0).
function Touch.InUse()
	local mode = tonumber(Config.Values.cl_touch) or 1
	if mode <= 0 then return false end
	if mode >= 2 then return true end
	return UserInputService.TouchEnabled and lastWasTouch
end

UserInputService.LastInputTypeChanged:Connect(function(kind)
	if kind == Enum.UserInputType.Touch then
		lastWasTouch = true
	elseif kind == Enum.UserInputType.Keyboard then
		-- (A phone's own keyboard, typing into chat, is not a keyboard.)
		if not UserInputService:GetFocusedTextBox() then lastWasTouch = false end
	elseif kind.Name:match("^Mouse") or kind.Name:match("^Gamepad") then
		lastWasTouch = false
	end
end)

--=====================================================================
-- THE STICK
--=====================================================================

local stick = { input = nil, centre = Vector2.zero, at = Vector2.zero, vec = Vector2.zero, travel = 0 }
local DEAD = 0.1

-- The stick as it lies: X right, Y forward, and how far over it is (0..1,
-- past the dead zone). Zero unless touch is in use.
function Touch.Move()
	if not Touch.InUse() then return Vector2.zero, 0 end
	return stick.vec, stick.travel
end

--=====================================================================
-- THE BUTTONS
--=====================================================================
-- Places are from the screen's bottom-right corner (the cluster) or its
-- top-middle (the top row), in shares of the screen's short side; `r` is
-- the radius, the same. cl_touch_lefty mirrors them left for right.

local CLUSTER = {
	{ id = "fire",    label = "FIRE",   cmd = "+attack",  kind = "hold",   x = 0.21, y = 0.21, r = 0.100, look = true, big = true },
	{ id = "aim",     label = "AIM",    cmd = "+attack2", kind = "toggle", x = 0.45, y = 0.17, r = 0.075 },
	{ id = "crouch",  label = "CROUCH", cmd = "+duck",    kind = "hold",   x = 0.06, y = 0.08, r = 0.060 },
	{ id = "jump",    label = "JUMP",   cmd = "+jump",    kind = "hold",   x = 0.08, y = 0.36, r = 0.070 },
	{ id = "reload",  label = "RELOAD", cmd = "+reload",  kind = "hold",   x = 0.39, y = 0.36, r = 0.060, gun = true },
	{ id = "grenade", label = "NADE",   cmd = "+grenade", kind = "hold",   x = 0.23, y = 0.42, r = 0.055 },
	{ id = "melee",   label = "MELEE",  cmd = "+melee",   kind = "hold",   x = 0.62, y = 0.12, r = 0.055 },
	{ id = "swap",    label = "SWAP",   cmd = "invnext",  kind = "tap",    x = 0.10, y = 0.55, r = 0.055 },
	{ id = "use",     label = "USE",    cmd = "+use",     kind = "hold",   x = 0.42, y = 0.55, r = 0.070, needsTarget = true },
}
-- In a car: the stick drives; these replace the cluster.
local DRIVING = {
	{ id = "handbrake", label = "BRAKE", cmd = "+handbrake", kind = "hold", x = 0.21, y = 0.21, r = 0.100, big = true },
	{ id = "exit",      label = "EXIT",  cmd = "vexit",      kind = "tap",  x = 0.45, y = 0.17, r = 0.075 },
}
-- A second trigger on the left, over the stick (cl_touch_leftfire).
local LEFT_FIRE = { id = "fire2", label = "FIRE", cmd = "+attack", kind = "hold", x = 0.12, y = 0.62, r = 0.065, left = true, look = true }
-- The top row, centred.
local TOP = {
	{ id = "menu",   label = "MENU",   cmd = "togglemenu",  kind = "tap" },
	{ id = "scores", label = "SCORES", cmd = "+showscores", kind = "toggle" },
	{ id = "chat",   label = "CHAT",   cmd = "messagemode", kind = "tap" },
	{ id = "light",  label = "LIGHT",  cmd = "flashlight",  kind = "tap" },
	{ id = "view",   label = "VIEW",   cmd = "thirdperson", kind = "tap" },
}
local TOP_R = 0.042

-- A pack's own, on the top row: Touch.AddButton("inventory", "BAG", "inventory").
-- kind: "tap" (a one-shot command), "hold" (a +command held with the
-- finger) or "toggle" (a +command held until tapped again).
local extra = {}
local rebuild   -- (below)
function Touch.AddButton(id, label, command, kind)
	if type(id) ~= "string" or type(command) ~= "string" then return end
	for _, b in ipairs(TOP) do if b.id == id then return end end
	for _, b in ipairs(extra) do if b.id == id then return end end
	table.insert(extra, { id = id, label = string.upper(tostring(label or id)), cmd = command,
		kind = kind or (command:sub(1, 1) == "+" and "hold" or "tap") })
	if rebuild then rebuild() end
end

-- The on-screen button a command is on, by its label ("USE"), or nil: for
-- prompts on a touch screen.
local ALSO = { ["+usereload"] = "USE" }
function Touch.LabelFor(command)
	for _, list in ipairs({ CLUSTER, DRIVING, TOP, extra }) do
		for _, def in ipairs(list) do
			if def.cmd == command then return def.label end
		end
	end
	return ALSO[command]
end

function Touch.RemoveButton(id)
	for i, b in ipairs(extra) do
		if b.id == id then table.remove(extra, i) break end
	end
	if rebuild then rebuild() end
end

--=====================================================================
-- DRAWING
--=====================================================================

local gui, area, stickBase, stickKnob, sprintMark
local shown = {}          -- [id] = { def, frame, label, stroke, centre, radius, held, toggled }
local visible = false

local BG = Color3.fromRGB(16, 20, 26)
local LIT = Color3.fromRGB(92, 172, 255)
local INK = Color3.fromRGB(235, 240, 245)

local function circle(parent, name, radius)
	local f = Instance.new("Frame")
	f.Name = name
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Size = UDim2.fromOffset(radius * 2, radius * 2)
	f.BackgroundColor3 = BG
	f.BorderSizePixel = 0
	f.Active = false
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = f
	local stroke = Instance.new("UIStroke")
	stroke.Color = INK
	stroke.Thickness = 1.5
	stroke.Parent = f
	f.Parent = parent
	return f, stroke
end

local function opacity()
	return math.clamp(tonumber(Config.Values.cl_touch_opacity) or 0.6, 0.1, 1)
end

local function paint(b)
	local o = opacity()
	local on = b.held or b.toggled
	b.frame.BackgroundColor3 = on and LIT or BG
	b.frame.BackgroundTransparency = 1 - (on and math.min(o + 0.15, 0.95) or o * 0.75)
	b.stroke.Transparency = 1 - math.min(o + 0.1, 1)
	b.label.TextTransparency = 1 - math.min(o + 0.3, 1)
end

-- Lays every button out for the safe area's size now.
local function layout()
	if not area then return end
	for _, b in pairs(shown) do b.frame:Destroy() end
	table.clear(shown)
	local size = area.AbsoluteSize
	local W, H = size.X, size.Y
	if W < 10 or H < 10 then return end
	local S = math.min(W, H) * math.clamp(tonumber(Config.Values.cl_touch_scale) or 1, 0.6, 1.5)
	local lefty = Config.Values.cl_touch_lefty == true

	local function add(def, x, y, r)
		if lefty then x = W - x end
		local f, stroke = circle(area, "Touch_" .. def.id, r)
		f.Position = UDim2.fromOffset(x, y)
		-- Fitted inside the circle, however short the word or small the button.
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Position = UDim2.fromScale(0.5, 0.5)
		label.Size = UDim2.fromScale(0.84, def.big and 0.3 or 0.36)
		label.Font = Enum.Font.GothamBold
		label.Text = def.label
		label.TextColor3 = INK
		label.TextScaled = true
		local fit = Instance.new("UITextSizeConstraint")
		fit.MaxTextSize = 20
		fit.MinTextSize = 6
		fit.Parent = label
		label.Parent = f
		local b = { def = def, frame = f, stroke = stroke, label = label, radius = r, centre = Vector2.new(x, y) }
		shown[def.id] = b
		paint(b)
		return b
	end

	for _, def in ipairs(CLUSTER) do add(def, W - def.x * S, H - def.y * S, def.r * S) end
	for _, def in ipairs(DRIVING) do add(def, W - def.x * S, H - def.y * S, def.r * S) end
	add(LEFT_FIRE, LEFT_FIRE.x * S, H - LEFT_FIRE.y * S, LEFT_FIRE.r * S)
	local row = {}
	for _, def in ipairs(TOP) do table.insert(row, def) end
	for _, def in ipairs(extra) do table.insert(row, def) end
	local step = TOP_R * S * 2.5
	local x0 = W / 2 - (#row - 1) * step / 2
	for i, def in ipairs(row) do
		-- (Mirroring a centred row would only reverse it: undone.)
		local x = x0 + (i - 1) * step
		add(def, lefty and W - x or x, TOP_R * S * 1.4, TOP_R * S)
	end

	-- The stick, drawn where your thumb goes down.
	local R = 0.15 * S
	stick.radius = R
	stickBase.Size = UDim2.fromOffset(R * 2, R * 2)
	stickKnob.Size = UDim2.fromOffset(R * 0.9, R * 0.9)
	sprintMark.Size = UDim2.fromOffset(R * 0.9, R * 0.5)
end

local function build()
	if gui then return end
	gui = Instance.new("ScreenGui")
	gui.Name = "GlacierTouch"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 7   -- over the HUD and a pack's (a menu hides it)
	gui.Enabled = false
	-- Clear of the notch or Dynamic Island, the corners, the home bar and
	-- Roblox's own buttons.
	if not pcall(function() gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets end) then
		gui.IgnoreGuiInset = false
	end
	area = Instance.new("Frame")
	area.Name = "Area"
	area.BackgroundTransparency = 1
	area.Size = UDim2.fromScale(1, 1)
	area.Parent = gui

	stickBase = circle(area, "StickBase", 40)
	stickBase.Visible = false
	stickBase.ZIndex = 2
	stickKnob = circle(area, "StickKnob", 18)
	stickKnob.Visible = false
	stickKnob.ZIndex = 3
	sprintMark = Instance.new("TextLabel")
	sprintMark.Name = "Sprint"
	sprintMark.AnchorPoint = Vector2.new(0.5, 1)
	sprintMark.BackgroundTransparency = 1
	sprintMark.Font = Enum.Font.GothamBlack
	sprintMark.Text = "^"
	sprintMark.TextScaled = true
	sprintMark.TextColor3 = INK
	sprintMark.Visible = false
	sprintMark.Parent = area

	gui.Parent = plr:WaitForChild("PlayerGui")
	area:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	layout()
end

rebuild = function()
	if area then layout() end
end

--=====================================================================
-- FINGERS
--=====================================================================

local fingers = {}   -- [InputObject] = { kind = "stick"|"look"|"button", button, last }

local function press(b, finger)
	if not api then return end
	local def = b.def
	if def.kind == "toggle" then
		b.toggled = not b.toggled
		if b.toggled then api.down(def.cmd, "touch:" .. def.id) else api.up(def.cmd, "touch:" .. def.id) end
	elseif def.kind == "tap" then
		api.down(def.cmd, "touch:" .. def.id)
		api.up(def.cmd, "touch:" .. def.id)
		b.held = true
		task.delay(0.12, function() b.held = false if b.frame.Parent then paint(b) end end)
	else
		b.held = true
		api.down(def.cmd, "touch:" .. def.id)
	end
	-- Swapping guns: out of the sights first.
	if def.id == "swap" then
		local aim = shown.aim
		if aim and aim.toggled then
			aim.toggled = false
			api.up("+attack2", "touch:aim")
			paint(aim)
		end
	end
	paint(b)
	if finger then finger.button = b end
end

local function release(finger)
	local b = finger.button
	if b and b.def.kind == "hold" and b.held then
		b.held = false
		if api then api.up(b.def.cmd, "touch:" .. b.def.id) end
		paint(b)
	end
end

-- Everything let go: a menu opening, dying, touch going away.
local function releaseAll()
	for _, f in pairs(fingers) do release(f) end
	table.clear(fingers)
	stick.input, stick.vec, stick.travel = nil, Vector2.zero, 0
	if stickBase then stickBase.Visible, stickKnob.Visible, sprintMark.Visible = false, false, false end
	for _, b in pairs(shown) do
		if b.toggled then
			b.toggled = false
			if api then api.up(b.def.cmd, "touch:" .. b.def.id) end
			paint(b)
		end
	end
end
Touch.ReleaseAll = releaseAll

local function buttonAt(pos)
	local best, bestD = nil, math.huge
	for _, b in pairs(shown) do
		if b.frame.Visible then
			local d = (pos - (b.frame.AbsolutePosition + b.frame.AbsoluteSize / 2)).Magnitude
			-- A little generous: a thumb is wider than its centre.
			if d <= b.radius * 1.2 and d < bestD then best, bestD = b, d end
		end
	end
	return best
end

local function look(delta)
	if State.wheelOpen then return end
	local sens = math.max(tonumber(Config.Values.cl_touch_sens) or 0.3, 0.01)
	-- Through a scope the same drag turns as far on screen as it would
	-- unzoomed (the controller's rule), and slower over a target with the
	-- aim assist on (its slowdown, this frame).
	local cam = workspace.CurrentCamera
	local fovNow = cam and cam.FieldOfView or 70
	local fovBase = math.max(tonumber(Config.Values.fov) or 70, 1)
	local scale = sens * math.clamp(fovNow / fovBase, 0.1, 1) * math.clamp(State.aimAssistSlow or 1, 0, 1)
	if State.inVehicle then
		local v = tonumber(Config.Values.cl_vehicle_sensitivity)
		scale *= (v and v > 0) and v or 1
	end
	local pitch = Config.Values.m_invert and -0.85 or 0.85
	State.cameraX = (State.cameraX or 0) - delta.X * scale
	State.cameraY = math.clamp((State.cameraY or 0) - delta.Y * scale * pitch, -89, 89)
	State.lastLookAt = State.gameTime or os.clock()
end

local function stickZone(pos)
	local size = area.AbsoluteSize
	local base = area.AbsolutePosition
	local x = (pos.X - base.X) / math.max(size.X, 1)
	local y = (pos.Y - base.Y) / math.max(size.Y, 1)
	if Config.Values.cl_touch_lefty == true then x = 1 - x end
	return x < 0.42 and y > 0.25
end

local function moveStick(pos)
	local R = stick.radius or 60
	local off = pos - stick.centre
	local dist = off.Magnitude
	stick.at = pos
	local over = math.min(dist / R, 1)
	local dir = dist > 1e-3 and off / dist or Vector2.zero
	local t = over > DEAD and (over - DEAD) / (1 - DEAD) or 0
	stick.travel = t
	stick.vec = Vector2.new(dir.X, -dir.Y) * (t > 0 and 1 or 0)
	local base = area.AbsolutePosition
	stickKnob.Position = UDim2.fromOffset(stick.centre.X - base.X + dir.X * over * R, stick.centre.Y - base.Y + dir.Y * over * R)
	-- ON PAST THE RING, FORWARDS: sprint, until you stop.
	if Config.Values.cl_touch_autosprint ~= false and api and dist > R * 1.25 and -dir.Y > 0.75
		and not State.wantsSprint and not State.inVehicle then
		api.down("+sprint", "touch:stick")
		api.up("+sprint", "touch:stick")
	end
end

local function began(input, processed)
	if processed or not visible or not area then return end
	lastWasTouch = true
	local pos = Vector2.new(input.Position.X, input.Position.Y)
	-- A hotbar slot: take it up.
	if api and api.slotAt then
		local index = api.slotAt(pos)
		if index then
			api.down("slot" .. index, "touch:slot")
			api.up("slot" .. index, "touch:slot")
			fingers[input] = { kind = "none" }
			return
		end
	end
	local b = buttonAt(pos)
	if b then
		local f = { kind = "button", last = pos }
		fingers[input] = f
		press(b, f)
		return
	end
	if not stick.input and stickZone(pos) then
		stick.input = input
		-- Kept wholly on screen.
		local R = stick.radius or 60
		local base, size = area.AbsolutePosition, area.AbsoluteSize
		stick.centre = Vector2.new(
			math.clamp(pos.X, base.X + R, base.X + size.X - R),
			math.clamp(pos.Y, base.Y + R, base.Y + size.Y - R))
		stickBase.Position = UDim2.fromOffset(stick.centre.X - base.X, stick.centre.Y - base.Y)
		stickBase.Visible, stickKnob.Visible = true, true
		stickBase.BackgroundTransparency = 1 - opacity() * 0.5
		stickKnob.BackgroundTransparency = 1 - opacity()
		sprintMark.Position = UDim2.fromOffset(stick.centre.X - base.X, stick.centre.Y - base.Y - R * 1.05)
		fingers[input] = { kind = "stick" }
		moveStick(pos)
		return
	end
	fingers[input] = { kind = "look", last = pos }
end

local function moved(input)
	local f = fingers[input]
	if not f then return end
	local pos = Vector2.new(input.Position.X, input.Position.Y)
	if f.kind == "stick" then
		moveStick(pos)
	elseif f.kind == "look" or (f.kind == "button" and f.button and f.button.def.look) then
		if not (api and api.isModal and api.isModal()) then look(pos - f.last) end
		f.last = pos
	end
end

local function ended(input)
	local f = fingers[input]
	if not f then return end
	fingers[input] = nil
	if f.kind == "stick" then
		stick.input, stick.vec, stick.travel = nil, Vector2.zero, 0
		stickBase.Visible, stickKnob.Visible, sprintMark.Visible = false, false, false
	else
		release(f)
	end
end

--=====================================================================
-- EACH FRAME
--=====================================================================

local function update()
	local inGame = State.playerBody ~= nil and not State.dead
	local modal = api and api.isModal and api.isModal() or false
	local want = Touch.InUse() and inGame and not modal and State.cutscene ~= true
	if want ~= visible then
		visible = want
		if not want then releaseAll() end
		if gui then gui.Enabled = want end
		State.touchUI = want
		plr:SetAttribute("GlacierTouch", want)
		Touch.Changed:Fire(want)
	end
	if not visible then return end

	local driving = State.inVehicle == true
	local hasGun = State.currentWeaponStats ~= nil
	local target = api and api.target and api.target() or nil
	for _, def in ipairs(CLUSTER) do
		local b = shown[def.id]
		if b then
			local on = not driving
			if def.gun and not hasGun then on = false end
			if def.needsTarget and not target then on = false end
			if b.frame.Visible ~= on then
				b.frame.Visible = on
				if not on and (b.held or b.toggled) then
					if b.toggled then b.toggled = false api.up(def.cmd, "touch:" .. def.id) end
					b.held = false
					api.up(def.cmd, "touch:" .. def.id)
					paint(b)
				end
			end
		end
	end
	for _, def in ipairs(DRIVING) do
		local b = shown[def.id]
		if b then b.frame.Visible = driving end
	end
	local left = shown.fire2
	if left then left.frame.Visible = not driving and Config.Values.cl_touch_leftfire ~= false end

	-- What is lit: crouched, the sprint arrow.
	local crouch = shown.crouch
	if crouch then
		local lit = State.isCrouching == true or State.isProne == true
		if crouch.toggled ~= lit then crouch.toggled = lit paint(crouch) end
	end
	if stick.input then
		sprintMark.Visible = State.wantsSprint == true or Config.Values.cl_touch_autosprint ~= false
		sprintMark.TextColor3 = State.wantsSprint and LIT or INK
		sprintMark.TextTransparency = State.wantsSprint and 0 or 0.6
	end
end

--=====================================================================
-- START
--=====================================================================

-- deps: { down = Input.TouchDown, up = Input.TouchUp, isModal = Input.IsModal,
-- target = Interact.Target, slotAt = Hud.SlotAt }
function Touch.Init(deps)
	api = deps
	build()
	UserInputService.TouchStarted:Connect(began)
	UserInputService.TouchMoved:Connect(moved)
	UserInputService.TouchEnded:Connect(ended)
	RunService.RenderStepped:Connect(update)
	for _, name in ipairs({ "cl_touch_scale", "cl_touch_opacity", "cl_touch_lefty" }) do
		Config.OnChange(name, function() releaseAll() layout() end)
	end
	Config.OnChange("cl_touch", function() update() end)
end

return Touch
