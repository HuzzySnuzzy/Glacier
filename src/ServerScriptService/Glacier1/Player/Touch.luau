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
--                prone), RELOAD, GRENADE and MELEE.
--                USE comes up when there is something to use (hold it).
--   TOP          MENU, SCORES, CHAT, LIGHT, VIEW, and any a pack adds
--                (Input.DefineCommand's `touch`, or Touch.AddButton): in
--                Roblox's own bar, beside its buttons. With the scoreboard
--                up the ones round FIRE make room for it.
--   HOTBAR       tap a gun to take it up.
--   THE DIAL     (the ammo's, top right) a tap on one of its four keys is
--                that way on a controller's d-pad.
--
-- Where the buttons are, and everything else on a phone's screen, is
-- GlacierModules/TouchHud's plan.
--
-- On with cl_touch 1 (auto: a touch screen, until you take up a mouse, a
-- keyboard or a controller that is really there), 2 (always) or 0 (never).
-- The rest is the Touch page in Settings: cl_touch_sens,
-- cl_touch_scale, cl_touch_opacity, cl_touch_aimassist,
-- cl_touch_autosprint, cl_touch_leftfire, cl_touch_lefty.
--
-- Presses go through Input like any key's (Touch.Init gets its TouchDown
-- and TouchUp), so a pack's Input.Claim and the rest see them the same.
-- While you play by touch State.touchUI is true and the local player's
-- GlacierTouch attribute says so, for a pack's own HUD -- dead and in a
-- menu too, when the buttons are away: the HUD does not change places.

local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local TouchHud = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("TouchHud"))
local Typing = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Typing"))
local Gamepad = require(script.Parent.Gamepad)
local State = require(script.Parent.State)

local Touch = {}
-- Fires (on) when the controls come up or go away.
Touch.Changed = Instance.new("BindableEvent")

local plr = Players.LocalPlayer
local api = nil          -- Touch.Init's: { down, up, isModal, target, slotAt, padKey }

--=====================================================================
-- IN USE
--=====================================================================

-- Whether there is anything but the screen to play with. Roblox says
-- (PreferredInput: Touch, on a phone with nothing connected to it).
local function other()
	local ok, says = pcall(function() return UserInputService.PreferredInput.Name end)
	if ok and says then return says ~= "Touch" end
	return UserInputService.KeyboardEnabled or UserInputService.MouseEnabled or UserInputService.GamepadEnabled
end

local lastWasTouch = UserInputService.TouchEnabled and not other()
local fingerAt = -10       -- when a finger was last on the screen

-- Whether touch is how you are playing: on a touch screen, until you take
-- up something else (cl_touch 1), always (2), never (0).
function Touch.InUse()
	local mode = tonumber(Config.Values.cl_touch) or 1
	if mode <= 0 then return false end
	if mode >= 2 then return true end
	return UserInputService.TouchEnabled and lastWasTouch
end

-- IT MUST NOT FLIP. Roblox makes mouse events out of a finger, for what was
-- made for a mouse; taken for a mouse, each touch turned the whole HUD into
-- a computer's and back. So: only something that is really there, really
-- used, and not at the same time as a finger (TouchHud.After).
local function used(kind)
	local now = os.clock()
	if kind == "Touch" then fingerAt = now end
	lastWasTouch = TouchHud.After(lastWasTouch, kind, now - fingerAt, kind ~= "Touch" and other())
	TouchHud.Say(Touch.InUse())
end

if UserInputService.TouchEnabled then
	local function heard(input)
		local kind = input.UserInputType.Name
		if kind == "Touch" then
			used("Touch")
		elseif not lastWasTouch then
			return
		elseif kind == "Keyboard" then
			-- (A phone's own keyboard, typing into chat, is not a keyboard.)
			if not Typing.Now() then used("Keyboard") end
		elseif kind == "MouseMovement" then
			if input.Delta.Magnitude > 2 then used("Mouse") end
		elseif kind:sub(1, 5) == "Mouse" then
			used("Mouse")
		end
	end
	UserInputService.InputBegan:Connect(heard)
	UserInputService.InputChanged:Connect(heard)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then used("Touch") end
	end)
	-- (A stick that is really moved, a button: Player/Gamepad knows.)
	Gamepad.Changed.Event:Connect(function(on) if on then used("Gamepad") end end)
end
TouchHud.Say(Touch.InUse())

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
-- Where each is, and how big: TouchHud (CLUSTER, DRIVING, LEFT, by these
-- ids). cl_touch_lefty mirrors them left for right.

local CLUSTER = {
	{ id = "fire",    label = "FIRE",   cmd = "+attack",  kind = "hold",   look = true, big = true },
	{ id = "aim",     label = "AIM",    cmd = "+attack2", kind = "toggle" },
	{ id = "crouch",  label = "CROUCH", cmd = "+duck",    kind = "hold" },
	{ id = "jump",    label = "JUMP",   cmd = "+jump",    kind = "hold" },
	{ id = "reload",  label = "RELOAD", cmd = "+reload",  kind = "hold",   gun = true },
	{ id = "grenade", label = "NADE",   cmd = "+grenade", kind = "hold" },
	{ id = "melee",   label = "MELEE",  cmd = "+melee",   kind = "hold" },
	{ id = "use",     label = "USE",    cmd = "+use",     kind = "hold",   needsTarget = true },
}
-- In a car: the stick drives; these replace the cluster.
local DRIVING = {
	{ id = "handbrake", label = "BRAKE", cmd = "+handbrake", kind = "hold", big = true },
	{ id = "exit",      label = "EXIT",  cmd = "vexit",      kind = "tap" },
}
-- A second trigger on the left, over the stick (cl_touch_leftfire).
local LEFT_FIRE = { id = "fire2", label = "FIRE", cmd = "+attack", kind = "hold", look = true }
-- The top row, from the left.
local TOP = {
	{ id = "menu",   label = "MENU",   cmd = "togglemenu",  kind = "tap" },
	{ id = "scores", label = "SCORES", cmd = "+showscores", kind = "toggle" },
	{ id = "chat",   label = "CHAT",   cmd = "messagemode", kind = "tap" },
	{ id = "light",  label = "LIGHT",  cmd = "flashlight",  kind = "tap" },
	{ id = "view",   label = "VIEW",   cmd = "thirdperson", kind = "tap" },
}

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
local WAYS = { "up", "right", "down", "left" }
function Touch.LabelFor(command)
	for _, list in ipairs({ CLUSTER, DRIVING, TOP, extra }) do
		for _, def in ipairs(list) do
			if def.cmd == command then return def.label end
		end
	end
	if ALSO[command] then return ALSO[command] end
	if api and api.padKey and TouchHud.HasDial() then
		for _, way in ipairs(WAYS) do
			if api.padKey(way) == command then return "DIAL " .. string.upper(way) end
		end
	end
	return nil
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

-- Whether a button is any use as things are: on foot or driving, a gun to
-- reload, something to use. (One that is made is so from the start: with all
-- of them there until the next frame, BRAKE lay under FIRE.)
local alive = false
local function wanted(def, target)
	if def.row then return true end
	-- (Dead: the row at the top is still there. The scoreboard is where the
	-- rest are.)
	if not alive or State.scoresUp then return false end
	if def.driving then return State.inVehicle == true end
	if State.inVehicle == true then return false end
	if def.id == "fire2" then return Config.Values.cl_touch_leftfire ~= false end
	if def.gun and State.currentWeaponStats == nil then return false end
	return not def.needsTarget or target ~= nil
end

-- Lays every button out for the screen as it is now.
local function layout()
	if not area then return end
	for _, b in pairs(shown) do b.frame:Destroy() end
	table.clear(shown)
	local view = TouchHud.View()
	if not view then return end
	local plan = TouchHud.Plan(view)
	local S = plan.S
	local target = api and api.target and api.target() or nil

	local function add(def, x, y, r)
		local f, stroke = circle(area, "Touch_" .. def.id, r)
		f.Visible = wanted(def, target)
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

	local places = TouchHud.Buttons(view, S, Config.Values.cl_touch_lefty == true)
	for _, list in ipairs({ CLUSTER, DRIVING, { LEFT_FIRE } }) do
		for _, def in ipairs(list) do
			def.driving = list == DRIVING
			local at = places[def.id]
			add(def, at.x, at.y, at.r)
		end
	end
	local row = {}
	for _, list in ipairs({ TOP, extra }) do
		for _, def in ipairs(list) do
			def.row = true
			table.insert(row, def)
		end
	end
	local along, r = TouchHud.Row(view, #row)
	for i, def in ipairs(row) do add(def, along[i][1], along[i][2], r) end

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
	-- Clear of the notch or Dynamic Island, the corners and the home bar.
	-- (Of Roblox's own buttons, by the plan.)
	gui.IgnoreGuiInset = true
	pcall(function() gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets end)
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
	-- (Another button of Roblox's in its bar, the screen turned.)
	TouchHud.Connect(function() if visible then rebuild() end end)
	layout()
end

-- (What was held or on stays so.)
local function carried()
	local was = {}
	for id, b in pairs(shown) do was[id] = { b.held, b.toggled } end
	return was
end
rebuild = function()
	if not area then return end
	local was = carried()
	layout()
	for id, b in pairs(shown) do
		if was[id] then
			b.held, b.toggled = was[id][1], was[id][2]
			paint(b)
		end
	end
	for _, f in pairs(Touch.fingers or {}) do
		if f.button then f.button = shown[f.button.def.id] end
	end
end

--=====================================================================
-- FINGERS
--=====================================================================

local fingers = {}   -- [InputObject] = { kind = "stick"|"look"|"button", button, last }
Touch.fingers = fingers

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
	paint(b)
	if finger then finger.button = b end
end

-- Taking up another gun: out of the sights first.
local function unaim()
	local aim = shown.aim
	if aim and aim.toggled then
		aim.toggled = false
		api.up("+attack2", "touch:aim")
		paint(aim)
	end
end

local function release(finger)
	if finger.cmd then
		if api then api.up(finger.cmd, "touch:dial") end
		finger.cmd = nil
	end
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
	return x < TouchHud.STICK and y > 0.36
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
	local pos = Vector2.new(input.Position.X, input.Position.Y)
	-- A hotbar slot: take it up.
	if alive and api and api.slotAt then
		local index = api.slotAt(pos)
		if index then
			unaim()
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
	if not alive then return end
	-- One of the dial's keys: what the d-pad has there.
	local way = not State.scoresUp and api and api.padKey and TouchHud.DialAt(pos.X, pos.Y)
	local command = way and api.padKey(way)
	if command then
		local f = { kind = "key" }
		fingers[input] = f
		api.down(command, "touch:dial")
		if command:sub(1, 1) == "+" then f.cmd = command else api.up(command, "touch:dial") end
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
	local using = Touch.InUse()
	if using ~= (State.touchUI == true) then
		State.touchUI = using
		plr:SetAttribute("GlacierTouch", using)
		Touch.Changed:Fire(using)
	end
	local inGame = State.playerBody ~= nil and not State.dead
	if inGame ~= alive then
		alive = inGame
		if not alive then releaseAll() end
	end
	local modal = api and api.isModal and api.isModal() or false
	local want = using and not modal and State.cutscene ~= true and State.menuOpen ~= true
	if want ~= visible then
		visible = want
		if not want then releaseAll() end
		if want then rebuild() end
		if gui then gui.Enabled = want end
	end
	if not visible then return end

	local target = api and api.target and api.target() or nil
	for _, b in pairs(shown) do
		local on = wanted(b.def, target)
		if b.frame.Visible ~= on then
			b.frame.Visible = on
			if not on and (b.held or b.toggled) then
				b.held, b.toggled = false, false
				api.up(b.def.cmd, "touch:" .. b.def.id)
				paint(b)
			end
		end
	end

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
-- target = Interact.Target, slotAt = Hud.SlotAt, padKey(way): the command on
-- that key of the d-pad }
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
