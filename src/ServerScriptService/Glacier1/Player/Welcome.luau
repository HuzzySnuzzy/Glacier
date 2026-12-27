-- ModuleScript: Player/Welcome
--
-- NEW HERE: the first steps (GlacierModules/Tutorial), one card at a time up at the top of
-- the screen -- open the main menu, what the dial is and does, what you carry, the camera,
-- getting about -- with the key or button each is on, for whatever you play with, and a ring
-- round the thing itself. You do it, and the next one comes; or it goes by itself after a
-- while. Once per player: which you have had is saved with your settings.
--
--   Backspace, SKIP on a phone, or "SKIP THE INTRODUCTION" in the main menu: no more of it
--   Settings > Interface > Introduction: off and on again shows it all once more
--   sv_tutorial 0 (a mode, a pack): not in this game
--
-- Never over a menu, a cutscene or your death, and not in Studio without saving (it would be
-- there on every play test).

local GuiService        = game:GetService("GuiService")
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")

local Modules     = ReplicatedStorage:WaitForChild("GlacierModules")
local ButtonIcons = require(Modules:WaitForChild("ButtonIcons"))
local Config      = require(Modules:WaitForChild("Config"))
local HudImages   = require(Modules:WaitForChild("HudImages"))
local HudKit      = require(Modules:WaitForChild("HudKit"))
local Inventory   = require(Modules:WaitForChild("Inventory"))
local PackMenu    = require(Modules:WaitForChild("PackMenu"))
local PackPad     = require(Modules:WaitForChild("PackPad"))
local Press       = require(Modules:WaitForChild("Press"))
local TouchHud    = require(Modules:WaitForChild("TouchHud"))
local Tutorial    = require(Modules:WaitForChild("Tutorial"))
local UiSound     = require(Modules:WaitForChild("UiSound"))
local Cutscene    = require(script.Parent:WaitForChild("Cutscene"))
local Hotbar      = require(script.Parent:WaitForChild("Hotbar"))
local Input       = require(script.Parent:WaitForChild("Input"))
local FreeLook    = require(script.Parent:WaitForChild("FreeLook"))
local SettingsSave = require(script.Parent:WaitForChild("SettingsSave"))
local State       = require(script.Parent:WaitForChild("State"))

local Welcome = {}

local LOOK = HudImages.Look
local ICE, GOOD = Color3.fromRGB(130, 214, 255), Color3.fromRGB(70, 232, 112)
local W = 470
local SETTLE = 2.5         -- seconds in the game, nothing over it, before the first
local NEXT = 0.7           -- ...and before another
local WAYS = { "up", "right", "down", "left" }

local plr = Players.LocalPlayer
local gui, root, scale, ui, ring, ringEdge = nil, nil, nil, nil, nil, nil
local run = Tutorial.New()
local c = { menu = false, used = {}, ways = {}, v = Config.Values, state = State, by = "keys" }
local ready, clear, solid, told = false, 0, 0, nil
local running = false      -- there is one up, or one to come
local begun = false        -- there has been one

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props) do inst[k] = v end
	inst.Parent = parent
	return inst
end

local function label(name, x, y, w, h, size, props)
	local l = make("TextLabel", root, {
		Name = name, BackgroundTransparency = 1, Font = LOOK.font, TextSize = size, TextColor3 = LOOK.text, Text = "", RichText = true,
		TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), ZIndex = 3,
	})
	for k, v in pairs(props or {}) do l[k] = v end
	return l
end

local function accent()
	local own = PackMenu.Now()
	return own and own.accent or ICE
end

--=====================================================================
-- THE KEYS
--=====================================================================

local PAD = { dpad = true, buttonr3 = true, buttonl3 = true, leftstick = true, rightstick = true }

local function lit(text)
	text = string.gsub(string.gsub(tostring(text), "&", "&amp;"), "<", "&lt;")
	local a = accent()
	return ('<font color="rgb(%d,%d,%d)">%s</font>'):format(a.R * 255 + 0.5, a.G * 255 + 0.5, a.B * 255 + 0.5, text)
end

-- What a command is on, for what you play with now.
local function mark(command)
	if c.by == "pad" then
		if PAD[command] then return ButtonIcons.Mark(command) end
		return Input.KeyMark(command, true)
	end
	local key = Input.KeyLabel(command, true)
	return key and lit(string.upper(key)) or nil
end

-- The dial's four, and what is on each: those there is a key for.
local function ways()
	local out = {}
	for _, way in ipairs(WAYS) do
		local command, _, name = Input.CommandOn("dpad" .. way)
		if command then
			local own = PackPad.Of(command)
			name = own and own.label or name or command
			local at = c.by == "pad" and ButtonIcons.Mark("dpad" .. way) or c.by == "touch" and lit(string.upper(way)) or mark(command)
			-- ("My Pack: Go Home" is said for the list of keys; here it is Go Home.)
			if at then table.insert(out, { command = command, way = way, text = at .. "  " .. (string.match(name, ":%s*(.+)$") or name) }) end
		end
	end
	return out
end

--=====================================================================
-- THE CARD
--=====================================================================

local function build()
	gui = make("ScreenGui", plr:WaitForChild("PlayerGui"), {
		Name = "GlacierWelcome", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 12, Enabled = false,
	})
	pcall(function() gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets end)
	root = make("Frame", gui, { Name = "Card", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromOffset(W, 120) })
	scale = make("UIScale", root, {})
	ui = { cells = {} }
	ui.back = HudKit.Plate(root, "panel", { Name = "Back", Size = UDim2.fromScale(1, 1), ZIndex = 1 })
	ui.shade = make("Frame", root, { Name = "Shade", BackgroundColor3 = Color3.fromRGB(6, 9, 13), BackgroundTransparency = 0.45, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 0 })
	make("UICorner", ui.shade, { CornerRadius = UDim.new(0, 7) })
	ui.edge = make("Frame", root, { Name = "Edge", BorderSizePixel = 0, BackgroundColor3 = ICE, Position = UDim2.fromOffset(0, 10), Size = UDim2.new(0, 3, 1, -20), ZIndex = 3 })
	ui.title = label("Title", 18, 9, 300, 18, 16, {})
	ui.skip = label("Skip", W - 218, 9, 200, 18, 14, { TextColor3 = LOOK.dim, TextXAlignment = Enum.TextXAlignment.Right })
	ui.text = label("Text", 18, 31, W - 36, 30, 24)
	for i = 1, 4 do
		ui.cells[i] = label("Way" .. i, 18 + (i - 1) % 2 * 220, 68 + math.floor((i - 1) / 2) * 28, 210, 26, 19, { TextTruncate = Enum.TextTruncate.AtEnd })
	end
	ui.more = label("More", 18, 66, W - 36, 40, 17, { TextColor3 = LOOK.dim, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
	-- How long it stays, along the bottom.
	ui.bar = make("Frame", root, { Name = "Time", BorderSizePixel = 0, BackgroundColor3 = ICE, BackgroundTransparency = 0.35, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 10, 1, -4), Size = UDim2.new(1, -20, 0, 2), ZIndex = 3 })
	ui.press = make("TextButton", root, { Name = "SkipIt", BackgroundTransparency = 1, Text = "", Position = UDim2.fromOffset(W - 120, 0), Size = UDim2.fromOffset(120, 44), ZIndex = 5, Visible = false, Selectable = false })
	ui.press.Activated:Connect(function() Welcome.Skip() end)
	ring = make("Frame", gui, { Name = "Ring", BackgroundTransparency = 1, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Visible = false, ZIndex = 2 })
	ui.round = make("UICorner", ring, { CornerRadius = UDim.new(0, 10) })
	ringEdge = make("UIStroke", ring, { Thickness = 3, Color = ICE })
end

local function relayout()
	local plan = TouchHud.Now()
	if plan then
		TouchHud.Put(root, nil, plan.banner)
		scale.Scale = math.min(plan.banner.room * plan.banner.scale / W, 0.85 * plan.k)
	else
		local tall = gui.AbsoluteSize.Y > 0 and gui.AbsoluteSize.Y or 1080
		scale.Scale = math.clamp(tall / 940, 0.65, 1.6)
		root.AnchorPoint, root.Position = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0.13, 0)
	end
end

-- What it says; again when you put the keyboard down for a controller.
local function write()
	local at = run.at
	local text = Tutorial.Say(at.step.text, c.by, mark) or at.text
	local more = Tutorial.Say(at.step.more, c.by, mark) or at.more or ""
	local down = 66
	ui.title.Text = ("%s   <font color=\"rgb(150,158,168)\">%d / %d</font>"):format(at.step.title, at.n, at.of)
	ButtonIcons.Write(ui.text, text)
	local list = at.step.ways and c.ways or {}
	for i, cell in ipairs(ui.cells) do
		cell.Visible = list[i] ~= nil
		if list[i] then ButtonIcons.Write(cell, list[i].text) end
	end
	if #list > 0 then down = 70 + math.ceil(#list / 2) * 28 end
	ui.more.Position = UDim2.fromOffset(18, down)
	ui.more.Text = more
	local two = #more > 62
	root.Size = UDim2.fromOffset(W, down + (more == "" and 4 or two and 42 or 24) + 8)
	ui.skip.Text = c.by == "keys" and "BACKSPACE SKIPS" or c.by == "touch" and "SKIP" or ""
	ui.press.Visible = c.by == "touch"
	told = c.by
	relayout()
end

local function colour(to)
	ui.edge.BackgroundColor3, ui.bar.BackgroundColor3, ui.title.TextColor3 = to, to, to
	ringEdge.Color = to
	HudKit.Tint(ui.back, to:Lerp(Color3.new(1, 1, 1), 0.6))
end

local POINTS = {
	dial = function() return TouchHud.DialFrame() end,
	hotbar = function() return Hotbar.Frame() end,
}

local function point(now)
	local at = run.at
	local what = at and not run.over and at.step.point
	local of = nil
	if type(what) == "string" then
		of = POINTS[what] and POINTS[what]() or nil
	elseif type(what) == "function" then
		local ok, inst = pcall(what)
		of = ok and typeof(inst) == "Instance" and inst or nil
	end
	ring.Visible = of ~= nil and solid > 0.5
	if not ring.Visible then return end
	local size, from = of.AbsoluteSize, of.AbsolutePosition - gui.AbsolutePosition
	local beat = 0.5 + 0.5 * math.sin(now * 5)
	local out = 10 + 8 * beat
	ring.Position = UDim2.fromOffset(from.X + size.X / 2, from.Y + size.Y / 2)
	ring.Size = UDim2.fromOffset(size.X + out, size.Y + out)
	ui.round.CornerRadius = math.abs(size.X - size.Y) < 0.25 * math.max(size.X, size.Y) and UDim.new(0.5, 0) or UDim.new(0, 10)
	ringEdge.Transparency = 0.15 + 0.5 * beat
end

local function fade(to)
	solid = to
	HudKit.Fade(ui.back, solid)
	ui.shade.BackgroundTransparency = 1 - 0.55 * solid
	ui.edge.BackgroundTransparency = 1 - solid
	ui.bar.BackgroundTransparency = 1 - 0.65 * solid
	for _, l in ipairs({ ui.title, ui.skip, ui.text, ui.more, ui.cells[1], ui.cells[2], ui.cells[3], ui.cells[4] }) do l.TextTransparency = 1 - solid end
	for _, d in ipairs(root:GetDescendants()) do if d:IsA("ImageLabel") and d ~= ui.back then d.ImageTransparency = 1 - solid end end
end

--=====================================================================
-- WHEN
--=====================================================================

local menu, invite = nil, nil

local function wanted()
	return Config.cl_tutorial ~= false and Config.sv_tutorial ~= false
end

-- Nothing over the game, and you are in it.
local function free()
	local at = plr:FindFirstChildOfClass("PlayerGui")
	menu = menu or (at and at:FindFirstChild("menu"))
	invite = invite or (at and at:FindFirstChild("GlacierInvite"))
	c.menu = menu ~= nil and menu.Enabled
	return State.playerBody ~= nil and not State.dead and not State.inVehicle and not State.pickingClass and not c.menu
		and not GuiService.MenuIsOpen and not Input.IsModal() and not Cutscene.Active() and not (invite and invite.Enabled)
end

local function seen(id)
	Config.Set("cl_tutorial_seen", Tutorial.Mark(Config.Values.cl_tutorial_seen, id))
end

local function step(dt)
	if not ready then
		local save = SettingsSave.Status()
		if save.state == "loading" or save.state == "unavailable" then return end
		ready = true
		if save.store ~= "datastore" and RunService:IsStudio() then Welcome.quiet = true end
	end
	if not wanted() or (Welcome.quiet and not Welcome.asked) then
		if running then
			running, run = false, Tutorial.New()
			gui.Enabled = false
		end
		return
	end
	local up = free()
	clear = up and clear + dt or 0
	local by = TouchHud.Using() and "touch" or Input.UsingPad() and "pad" or "keys"
	if by ~= c.by or #c.ways == 0 or (run.at and run.at.step.ways) then
		c.by = by
		local was = #c.ways
		c.ways = ways()
		if run.at and (told ~= by or was ~= #c.ways) then write() end
	end
	c.slot, c.third, c.running = State.activeSlot, State.isThirdPerson == true, State.isSprinting == true
	c.carried = Inventory.ShownCount() > 0
	c.turned = FreeLook.Turning()
	local what = Tutorial.Step(run, dt, up and clear > (run.at and 0.3 or begun and NEXT or SETTLE), Tutorial.Seen(Config.Values.cl_tutorial_seen), c, mark)
	if what == "new" then
		running, begun = true, true
		colour(accent())
		write()
		UiSound.Notify("tells")
	elseif what then
		seen(run.at.id)
		if what == "done" then
			colour(GOOD)
			UiSound.Play("ui_click")
		end
	end
	if not run.at then
		if solid > 0 then fade(0) end
		gui.Enabled = false
		running = false
		return
	end
	local want = up and (run.over == nil or run.over > 0.25)
	local to = math.clamp(solid + (want and dt or -dt) / 0.22, 0, 1)
	if to ~= solid or run.shown < 0.4 then fade(to) end
	gui.Enabled = solid > 0
	if not gui.Enabled then return end
	relayout()
	local left = 1 - run.shown / (tonumber(run.at.step.stays) or Tutorial.STAYS)
	ui.bar.Size = UDim2.new(math.clamp(left, 0, 1), -20, 0, 2)
	point(os.clock())
end

-- Whether there is one on the screen (or waiting under a menu).
function Welcome.Up() return running and run.at ~= nil end

-- No more of it: all there is counts as seen.
function Welcome.Skip()
	if not running then return end
	for _, at in ipairs(Tutorial.List()) do seen(at.id) end
	run, running = Tutorial.New(), false
	if gui then fade(0) gui.Enabled = false end
	PackMenu.Changed:Fire()
end

-- All of it once more.
function Welcome.Again()
	Welcome.asked = true
	run, running = Tutorial.New(), false
	Config.Set("cl_tutorial_seen", "-")
end

-- The main menu's line, while it is on.
function Welcome.Line()
	if not (Welcome.Up() and wanted()) then return nil end
	return { text = "SKIP THE INTRODUCTION", desc = "No more of the cards that show you round. Options > Interface has them again.", press = Welcome.Skip }
end

function Welcome.Init()
	build()
	Config.OnChange("cl_tutorial", function(now)
		-- (Not the settings coming back: turned on by hand, it starts over.)
		if ready and now == true then Welcome.Again() end
	end)
	Input.ActionPressed.Event:Connect(function(command) c.used[command] = true end)
	UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode ~= Enum.KeyCode.Backspace or solid <= 0 or UserInputService:GetFocusedTextBox() then return end
		-- (Not the Backspace that left a menu.)
		if Press.Take(input) then Welcome.Skip() end
	end)
	local failed = false
	RunService.Heartbeat:Connect(function(dt)
		if failed then return end
		local ok, err = pcall(step, dt)
		if ok then return end
		-- (It must never be in anybody's way.)
		failed, running = true, false
		gui.Enabled = false
		warn("[Glacier] The introduction stopped: " .. tostring(err))
	end)
end

return Welcome
