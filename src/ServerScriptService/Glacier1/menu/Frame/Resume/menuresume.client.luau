-- LocalScript: menuresume
-- ui = menu / Frame / Resume / menuresume
--
-- The Resume button, and -- because it already owned gui.Enabled -- the shell
-- the other two buttons hang off: what mode the menu is in, and the key that
-- opens it.
--
-- TWO MODES, and the difference is the whole reason this file grew.
--
--   join   the server is asking you to pick a side or spawn. The menu was
--          opened by ShowJoinUI, Resume means "deploy me", and F1 must not
--          dismiss it -- there is nothing behind it to go back to.
--   pause  you are alive and pressed F1. Resume means "put me back", and
--          firing RequestSpawn here would respawn a living player, which
--          reads as the menu killing you.
--
-- The mode lives as an attribute on the ScreenGui rather than in a local, so
-- menuquit and menusettings can read it without this script having to export
-- anything to them.
--
-- MODAL. "menu" is in Input's MODAL_GUIS list, so the cursor and the movement
-- suppression are handled the moment gui.Enabled flips. Nothing here has to
-- ask for them.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))
local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))

local plr = Players.LocalPlayer

local RequestSpawn = ReplicatedStorage:WaitForChild("GlacierRemotes"):WaitForChild("RequestSpawn")
local ShowJoinUI   = ReplicatedStorage:WaitForChild("GlacierRemotes"):WaitForChild("ShowJoinUI")

local button = script.Parent
local gui = button:FindFirstAncestorWhichIsA("ScreenGui")
if not gui then
	error("[menuresume] not under a ScreenGui -- expected menu / Frame / Resume / menuresume", 0)
end

-- The panel to animate. Whatever sits between the button and the ScreenGui is
-- the frame the player sees, and walking up to it means the layout can be
-- rearranged in Studio without this breaking.
local panel = button.Parent

--=====================================================================
-- CLIENT MODULES
--=====================================================================
-- The client controller's module folder, found the one way the whole engine
-- finds it. A second copy of Input would have different BindableEvents, and
-- every key wired through it would silently do nothing.
local ClientModules = Glacier.ClientFolder()
local Input = ClientModules and require(ClientModules:WaitForChild("Input"))

--=====================================================================
-- MODE
--=====================================================================

local MODE = "Mode"   -- attribute name, shared with menuquit and menusettings

local function setMode(value)
	gui:SetAttribute(MODE, value)
end

-- WHETHER YOU ARE IN THE GAME, from the world rather than from the menu.
--
-- The mode attribute is a CACHE of the last thing the server said, and the
-- server does not always say it: with SHOW_UI_ON_RESPAWN off -- the shipped
-- setting -- dying fires no ShowJoinUI at all, so the attribute is still
-- reading "pause" from the spawn before. Resume in pause mode means "put me
-- back", which for a player with no body is closing the menu and nothing
-- else. Press it while dead and the menu shuts on an empty world.
--
-- THROUGH GLACIER, which owns the engine's one definition of alive. The
-- previous attempt at this asked whether a RawBody EXISTED, which is a
-- different question with the same shape and the wrong answer: a corpse still
-- has a RawBody -- that is what makes it a corpse -- so the menu went on
-- believing a dead player was a live one and Resume went on doing nothing.
--
-- Everything that rule reads is a replicated instance or attribute, so the
-- answer here is the same one the server would give.
local function alive()
	return Glacier.IsAlive(plr)
end

-- Kept in step with the world, because menuquit and menusettings read it and
-- would otherwise inherit the same staleness. Derived rather than remembered
-- -- which is the whole point.
local function syncMode()
	local value = alive() and "pause" or "join"
	if gui:GetAttribute(MODE) ~= value then setMode(value) end
	return value
end

setMode("join")   -- how a session starts: you have not spawned yet

--=====================================================================
-- OPEN AND CLOSE
--=====================================================================

local TweenService = game:GetService("TweenService")
local OPEN_INFO  = TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local CLOSE_INFO = TweenInfo.new(0.14, Enum.EasingStyle.Quint, Enum.EasingDirection.In)

-- A UIScale rather than a transparency fade: fading a Frame does not fade its
-- children, so the buttons would hang at full opacity over a vanishing panel.
local scale = panel:FindFirstChildOfClass("UIScale")
if not scale then
	scale = Instance.new("UIScale")
	scale.Parent = panel
end

--=====================================================================
-- THE SOURCE LAYOUT
--=====================================================================
-- The game's name low on the left and the menu as plain words under it, as
-- Source games have it: no boxes, grey until the pointer is on one, then
-- white and a step to the right.
--
-- BEHIND IT, THE GAME ITSELF: blurred, with the camera circling slowly round
-- you (Player/MenuCam; cl_menu_blur, cl_menu_cinematic). The dark backdrop
-- that used to lie over the left of the screen is only drawn with both of
-- those turned off -- then it is what makes the words readable over the
-- world. Otherwise the words carry a soft shadow of their own.

local backdrop = gui:FindFirstChild("Backdrop")
if not backdrop then
	backdrop = Instance.new("Frame")
	backdrop.Name = "Backdrop"
	backdrop.BackgroundColor3 = Color3.new(0, 0, 0)
	backdrop.BackgroundTransparency = 0
	backdrop.BorderSizePixel = 0
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.ZIndex = 0
	local fade = Instance.new("UIGradient")
	fade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(0.45, 0.6),
		NumberSequenceKeypoint.new(1, 0.85),
	})
	fade.Parent = backdrop
	backdrop.Parent = gui
end

local function shadowWords(on)
	for _, item in ipairs(panel:GetDescendants()) do
		if (item:IsA("TextButton") or item:IsA("TextLabel")) and item.Parent == panel then
			if item:GetAttribute("RestStroke") == nil then
				item:SetAttribute("RestStroke", item.TextStrokeTransparency)
			end
			item.TextStrokeTransparency = on and 0.55 or item:GetAttribute("RestStroke")
		end
	end
end

-- COVERED (Glacier.CoverMenu): a pack's own screen stands in for this one --
-- the Zombies lobby before a game starts. The menu still holds the input
-- and opens Options over that screen, but shows none of itself, and F1
-- leaves it be.
local function covered()
	return gui:GetAttribute("Covered") == true
end

-- FRONT (Player/FrontMenu): the menu in the look of Zombies' lobby draws all
-- of it now -- this panel is only what stands in for it until it has loaded
-- (or if it never does). What this script still does is say when the menu
-- is up, and what Resume means.
local function drawn()
	return not covered() and gui:GetAttribute("Front") ~= true
end

local function syncBackdrop()
	local blurred = (tonumber(Config.cl_menu_blur) or 0) > 0
	local circling = Config.cl_menu_cinematic ~= false
	local plain = not blurred and not circling
	backdrop.Visible = plain and drawn()
	shadowWords(not plain)
end
Config.OnChange("cl_menu_blur", syncBackdrop)
Config.OnChange("cl_menu_cinematic", syncBackdrop)
syncBackdrop()

local IDLE = Color3.fromRGB(198, 204, 214)
local HOT = Color3.fromRGB(255, 255, 255)
local HOVER = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

-- Where a button rests: read each time, since a pack's buttons move Quit.
local function restOf(item)
	local rest = item:GetAttribute("Rest")
	return typeof(rest) == "UDim2" and rest or item.Position
end

local hovered = {}
local function hookHover(item)
	if hovered[item] then return end
	hovered[item] = true
	item.TextColor3 = IDLE
	item.MouseEnter:Connect(function()
		TweenService:Create(item, HOVER, {
			TextColor3 = HOT, Position = restOf(item) + UDim2.fromOffset(6, 0),
		}):Play()
	end)
	item.MouseLeave:Connect(function()
		TweenService:Create(item, HOVER, { TextColor3 = IDLE, Position = restOf(item) }):Play()
	end)
end

for _, item in ipairs(panel:GetChildren()) do
	if item:IsA("TextButton") then
		item:SetAttribute("Rest", item.Position)
		hookHover(item)
	end
end

--=====================================================================
-- A PACK'S BUTTONS (Glacier.AddMenuButton)
--=====================================================================
-- Below Options, one line each in their MenuOrder, and Quit after them.
-- The panel grows upward (it is anchored at its bottom), so nothing moves
-- under the pointer but Quit.

local STEP = 40
local QUIT_GAP = 54
local baseHeight = panel.Size.Y.Offset
local optionsButton = panel:FindFirstChild("Settings")
local quitButton = panel:FindFirstChild("Quit")
local optionsY = optionsButton and optionsButton.Position.Y.Offset or 148
local quitY = quitButton and quitButton.Position.Y.Offset or (optionsY + QUIT_GAP)

local function relayout()
	local extra = {}
	for _, item in ipairs(panel:GetChildren()) do
		if item:IsA("TextButton") and item:GetAttribute("MenuButton") == true then table.insert(extra, item) end
	end
	table.sort(extra, function(a, b)
		local oa, ob = tonumber(a:GetAttribute("MenuOrder")) or 50, tonumber(b:GetAttribute("MenuOrder")) or 50
		if oa ~= ob then return oa < ob end
		return a.Name < b.Name
	end)
	for i, item in ipairs(extra) do
		local pos = UDim2.new(0, 4, 0, optionsY + STEP * i)
		item:SetAttribute("Rest", pos)
		item.Position = pos
		hookHover(item)
	end
	local push = STEP * #extra
	if quitButton then
		local pos = UDim2.new(0, 4, 0, quitY + push)
		quitButton:SetAttribute("Rest", pos)
		quitButton.Position = pos
	end
	panel.Size = UDim2.new(panel.Size.X.Scale, panel.Size.X.Offset, 0, baseHeight + push)
	syncBackdrop()
end

panel.ChildAdded:Connect(function(item)
	if item:IsA("TextButton") and item:GetAttribute("MenuButton") == true then task.defer(relayout) end
end)
panel.ChildRemoved:Connect(function(item)
	if item:IsA("TextButton") and item:GetAttribute("MenuButton") == true then
		hovered[item] = nil
		task.defer(relayout)
	end
end)
relayout()

-- Resume says what it will do: put you into the game, or back into it.
local function relabel()
	button.Text = gui:GetAttribute(MODE) == "join" and "Join Game" or "Resume Game"
end
gui:GetAttributeChangedSignal(MODE):Connect(relabel)
relabel()

local closeTween

local function open(newMode)
	if newMode then setMode(newMode) end
	if closeTween then closeTween:Cancel() closeTween = nil end

	gui.Enabled = true
	panel.Visible = drawn()
	scale.Scale = 0.97
	TweenService:Create(scale, OPEN_INFO, { Scale = 1 }):Play()
end

local function close()
	if not gui.Enabled then return end

	closeTween = TweenService:Create(scale, CLOSE_INFO, { Scale = 0.97 })
	closeTween:Play()

	-- Disabled only after the motion finishes, or the panel vanishes on the
	-- first frame and the tween plays to an empty screen.
	local thisTween = closeTween
	task.delay(CLOSE_INFO.Time, function()
		-- Guarded, because open() may have run inside those 140ms -- F1
		-- pressed twice quickly -- and disabling then would leave the menu
		-- open as far as every caller is concerned and gone as far as the
		-- player is.
		if closeTween == thisTween then
			gui.Enabled = false
			closeTween = nil
		end
	end)
end

--=====================================================================
-- RESUME
--=====================================================================

-- Guards a double click during the request's round trip.
--
-- Cleared by the server's answer -- OR by a timeout, which is the part that
-- matters. The server can refuse a request without saying so: mid-round
-- intermission and an unexpired respawn timer both drop their latch and
-- return, sending nothing back. A client that only ever unlatches on a reply
-- is then stuck with a dead Resume button until the next round happens to
-- push the join screen at it again.
--
-- Two seconds is far longer than a round trip and far shorter than anyone's
-- patience. Re-arming does not spawn anything twice: the server ignores a
-- request from a player who is already alive.
local RETRY_AFTER = 2

local sent = false
local sentToken = 0

local function resume()
	if not gui.Enabled then return end

	-- DECIDED FROM THE WORLD. See alive(): the mode attribute goes stale on
	-- every death the server does not announce, and trusting it is what made
	-- Resume a button that closed the menu while you lay dead behind it.
	if syncMode() == "join" then
		if sent then return end
		sent = true

		sentToken += 1
		local token = sentToken
		task.delay(RETRY_AFTER, function()
			-- Tokened, so a timeout from an EARLIER click cannot re-arm the
			-- button in the middle of a later request that is still in flight.
			if token == sentToken then sent = false end
		end)

		RequestSpawn:FireServer()
		-- NOT closed here: the server answers with ShowJoinUI(false) when the
		-- spawn actually happens, and closing early on a refused request would
		-- drop the player into a game they were never put into.
		return
	end

	close()
end
button.Activated:Connect(resume)

-- The same, from the menu in front (FrontMenu's JOIN GAME, DEPLOY, RESUME).
local asker = Instance.new("BindableEvent")
asker.Name = "AskResume"
asker.Parent = gui
asker.Event:Connect(resume)

-- (Asked which class first: SELECT A CLASS is an answer too, and going back
-- from it must not leave a button that does nothing.)
plr:GetAttributeChangedSignal("PickingClass"):Connect(function()
	sentToken += 1
	sent = false
end)

ShowJoinUI.OnClientEvent:Connect(function(visible)
	-- Bumped either way, so a timeout still pending from the click that
	-- caused this answer cannot fire afterwards and unlatch a fresh request.
	sentToken += 1
	sent = false

	if visible then
		open("join")
	else
		setMode("pause")
		close()
	end
end)

--=====================================================================
-- F1
--=====================================================================

local function toggle()
	-- OPENING is always allowed. CLOSING is not.
	--
	-- The distinction matters and the single guard this replaces did not make
	-- it: it refused the whole toggle in join mode, which was harmless only
	-- because the mode was stale and read "pause" while you were dead. With
	-- the mode telling the truth, that same guard stopped a dead player from
	-- opening the menu at all -- so the key that is supposed to get you back
	-- into the game did nothing.
	--
	-- The rule is about the CLOSE: there is no game behind the join screen,
	-- and a player who dismissed it would be left looking at an empty world
	-- with no way back except another server event -- which, when the server
	-- has already said everything it is going to say, never comes.
	if covered() then return end
	if gui.Enabled then
		if syncMode() == "join" then return end
		close()
	else
		open(syncMode())
	end
end

for _, name in ipairs({ "Covered", "Front" }) do
	gui:GetAttributeChangedSignal(name):Connect(function()
		panel.Visible = drawn()
		syncBackdrop()
	end)
end

if Input then
	-- The bind (f1 by default) resolves to this command through the console
	-- dispatcher, exactly like toggleconsole. Registered here rather than in
	-- Input because the menu, not the input system, is what knows how to open.
	Input.ActionPressed.Event:Connect(function(command)
		if command == "togglemenu" then toggle() end
	end)
else
	warn("[menuresume] client modules not found -- F1 will not open the menu")
end

-- `togglemenu` in the console is Input's command, which fires the same
-- ActionPressed as the key does -- so typing it and binding it to anything
-- else both arrive above, with nothing registered here.
