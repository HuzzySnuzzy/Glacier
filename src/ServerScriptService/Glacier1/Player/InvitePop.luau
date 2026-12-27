-- ModuleScript: Player/InvitePop
--
-- A FRIEND HAS ASKED YOU IN (docs/HUB.md, Friends): who, and to what, up at the top
-- of the screen for a while, whatever you are doing -- in a match, at a menu, in
-- Zombies' lobby. Hold F (Triangle, Y on Xbox) and you are on your way; JOIN and X
-- on it do the same for a mouse or a finger. Gone from here it is still first in the
-- friends list, for as long as it is good (HubServer: two minutes).
--
-- INTO A PARTY the same way (Parties): you are in it, and off to where it is.
--
-- The same place says that a friend wants you along once they are in a match, who
-- has come into your party or left it, and, with no menu up to say it, why you could
-- not be taken there.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local TweenService      = game:GetService("TweenService")
local UserInputService  = game:GetService("UserInputService")

local Modules     = ReplicatedStorage:WaitForChild("GlacierModules")
local ButtonIcons = require(Modules:WaitForChild("ButtonIcons"))
local Typing      = require(Modules:WaitForChild("Typing"))
local HudImages   = require(Modules:WaitForChild("HudImages"))
local TouchHud    = require(Modules:WaitForChild("TouchHud"))
local UiSound     = require(Modules:WaitForChild("UiSound"))
local G           = require(ReplicatedStorage:WaitForChild("Glacier"))
local Input       = require(script.Parent:WaitForChild("Input"))
local MyFriends   = require(script.Parent:WaitForChild("MyFriends"))
local MyParty     = require(script.Parent:WaitForChild("MyParty"))

local InvitePop = {}

InvitePop.STAYS = 20       -- seconds an invite is up
InvitePop.SAYS = 6         -- and what is only said
InvitePop.HOLD = 0.7       -- seconds the key is held
local KEYS = { [Enum.KeyCode.F] = true, [Enum.KeyCode.ButtonY] = true }
local W, H = 460, 96
local LOOK = HudImages.Look
-- (In a match already, saying yes is leaving it.)
local function playing(from)
	return ReplicatedStorage:GetAttribute("GlacierRole") == "match" and not Players:GetPlayerByUserId(from)
end
local GOOD, BAD = Color3.fromRGB(70, 232, 112), Color3.fromRGB(255, 96, 84)

local plr = Players.LocalPlayer
local gui, root, scale, ui
local up = nil             -- the invite on it ({ from, till, of = who has it: MyFriends or MyParty }), or { says = true }
local token = 0
local held = nil           -- { from, at }: the key is down, since when

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props) do inst[k] = v end
	inst.Parent = parent
	return inst
end

local function label(name, x, y, w, h, size, props)
	local l = make("TextLabel", root, {
		Name = name, BackgroundTransparency = 1, Font = LOOK.font, TextSize = size, TextColor3 = LOOK.text, Text = "",
		TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), ZIndex = 3,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	for k, v in pairs(props or {}) do l[k] = v end
	return l
end

local function button(name, text, x, w, colour)
	return make("TextButton", root, {
		Name = name, Text = text, Font = LOOK.font, TextSize = 18, TextColor3 = Color3.fromRGB(12, 16, 20), BackgroundColor3 = colour,
		BorderSizePixel = 0, AutoButtonColor = true, Position = UDim2.fromOffset(x, 58), Size = UDim2.fromOffset(w, 28), ZIndex = 4, Selectable = false,
	})
end

local function relayout()
	local plan = TouchHud.Now()
	-- (To a finger there is no key to hold, only the two buttons: large ones.)
	local asks, thumbs = not (up and up.says), TouchHud.Using()
	local high = thumbs and 54 or 28
	root.Size = UDim2.fromOffset(W, asks and thumbs and H + 26 or H)
	ui.join.Size, ui.no.Size = UDim2.fromOffset(thumbs and 170 or 92, high), UDim2.fromOffset(thumbs and 170 or 92, high)
	ui.no.Position = UDim2.fromOffset(thumbs and 280 or 200, 58)
	if plan then
		-- (Up between what is at either side, under a medal, as Zombies' cards are.)
		TouchHud.Put(root, nil, plan.banner)
		scale.Scale = math.min(plan.banner.room * plan.banner.scale / W, 0.8 * plan.k)
	else
		local tall = gui.AbsoluteSize.Y > 0 and gui.AbsoluteSize.Y or 1080
		scale.Scale = math.clamp(tall / 940, 0.65, 1.6)
		root.AnchorPoint, root.Position = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0.16, 0)
	end
end

local function build()
	gui = make("ScreenGui", plr:WaitForChild("PlayerGui"), {
		Name = "GlacierInvite", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 58, Enabled = false,
	})
	pcall(function() gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets end)
	root = make("Frame", gui, { Name = "Invite", BackgroundColor3 = Color3.fromRGB(8, 11, 15), BackgroundTransparency = 0.12, BorderSizePixel = 0, Size = UDim2.fromOffset(W, H), Active = true })
	scale = make("UIScale", root, {})
	ui = {}
	ui.edge = make("Frame", root, { Name = "Edge", BorderSizePixel = 0, BackgroundColor3 = GOOD, Size = UDim2.new(0, 4, 1, 0), ZIndex = 3 })
	ui.face = make("ImageLabel", root, { Name = "Face", BackgroundColor3 = Color3.fromRGB(30, 36, 44), BorderSizePixel = 0, Position = UDim2.fromOffset(14, 10), Size = UDim2.fromOffset(76, 76), ZIndex = 3 })
	ui.name = label("Who", 102, 7, W - 114, 26, 23)
	ui.what = label("What", 102, 32, W - 114, 22, 17, { TextColor3 = LOOK.dim })
	ui.join = button("Join", "JOIN", 102, 92, GOOD)
	ui.no = button("No", "NOT NOW", 200, 92, Color3.fromRGB(150, 158, 168))
	ui.key = label("Key", 304, 58, W - 316, 28, 17, { TextColor3 = LOOK.dim, TextTruncate = Enum.TextTruncate.None })
	-- How long the key has been held, along the bottom.
	ui.bar = make("Frame", root, { Name = "Held", BorderSizePixel = 0, BackgroundColor3 = GOOD, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(0, 0, 0, 4), ZIndex = 5 })
	ui.join.Activated:Connect(function() InvitePop.Take() end)
	ui.no.Activated:Connect(function()
		local from, of = up and up.from, up and up.of
		InvitePop.Hide()
		if from then of.Refuse(from) end
	end)
end

-- What to hold; on a phone there is only the button.
local function keyLine()
	if not up or up.says or TouchHud.Using() then return "" end
	return "Hold " .. (Input.UsingPad() and ButtonIcons.Mark("buttony") or "F") .. " to join"
end

local function put(face, name, what, colour, stays)
	token = token + 1
	local mine = token
	ui.face.Image = face and ("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150"):format(face) or ""
	ui.name.Text, ui.what.Text = name, what
	ui.edge.BackgroundColor3 = colour
	local asks = not up.says
	ui.join.Visible, ui.no.Visible, ui.key.Visible = asks, asks, asks
	ui.name.Position = UDim2.fromOffset(102, asks and 7 or 20)
	ui.what.Position = UDim2.fromOffset(102, asks and 32 or 46)
	ButtonIcons.Write(ui.key, keyLine())
	ui.bar.Size = UDim2.new(0, 0, 0, 4)
	relayout()
	gui.Enabled = true
	local at = scale.Scale
	scale.Scale = at * 0.9
	TweenService:Create(scale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = at }):Play()
	task.delay(stays, function()
		if token == mine then InvitePop.Hide() end
	end)
end

function InvitePop.Hide()
	token = token + 1
	up, held = nil, nil
	gui.Enabled = false
end

function InvitePop.Take()
	local from, of = up and up.from, up and up.of
	if not from then return end
	InvitePop.Hide()
	UiSound.Menu("click")
	pcall(G.CloseFriends)
	of.Accept(from)
end

-- An invite: to a match, or into a party (MyParty's have `party`, and no text).
function InvitePop.Show(one)
	local what = one.text and (one.party and "your party is off to:  " or "asks you in:  ") .. one.text or ("asks you into their party  (%d / %d)%s"):format(one.n, one.x, playing(one.from) and ".  You leave this match" or "")
	up = { from = one.from, till = one.till, of = one.text and MyFriends or MyParty }
	put(one.from, one.name, what, GOOD, math.min(InvitePop.STAYS, math.max(one.till - os.clock(), 1)))
	UiSound.Notify("asks")
end

-- Only said: `bad`, that something did not work.
function InvitePop.Say(name, what, face, bad)
	if up and not up.says then return end
	up = { says = true }
	put(face, name, what, bad and BAD or GOOD, InvitePop.SAYS)
	if bad then UiSound.Menu("error") else UiSound.Notify("tells") end
end

-- One of the engine's menus, or a mode's own, which says such things itself.
local function menuUp()
	local gui_ = plr.PlayerGui:FindFirstChild("menu")
	return gui_ ~= nil and gui_.Enabled == true
end

function InvitePop.Init()
	build()
	TouchHud.Connect(relayout)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)
	MyFriends.Came.Event:Connect(function(what, one)
		if what == "invite" then
			-- (With the friends list up it is there already, at the top.)
			if G.FriendsOpen() then UiSound.Notify("asks") else InvitePop.Show(one) end
		elseif what == "soon" then
			InvitePop.Say(one.name, "wants you along: you are asked in once they are in a match", one.from)
		end
	end)
	MyParty.Came.Event:Connect(function(what, a, words, id)
		if what == "invite" then
			if G.FriendsOpen() then UiSound.Notify("asks") else InvitePop.Show(a) end
		elseif what == "news" then
			InvitePop.Say(a, words, id)
		end
	end)
	-- Taken, refused or run out in the friends list.
	for _, of in ipairs({ MyFriends, MyParty }) do
		of.Changed.Event:Connect(function()
			if not up or up.of ~= of then return end
			for _, one in ipairs(of.Invites()) do if one.from == up.from then return end end
			InvitePop.Hide()
		end)
	end
	Input.DeviceChanged:Connect(function() if up then ButtonIcons.Write(ui.key, keyLine()) end end)

	UserInputService.InputBegan:Connect(function(input)
		if not KEYS[input.KeyCode] or not (up and up.from) or Typing.Now() then return end
		held = { from = up.from, at = os.clock(), key = input.KeyCode }
	end)
	UserInputService.InputEnded:Connect(function(input)
		if held and input.KeyCode == held.key then
			held = nil
			ui.bar.Size = UDim2.new(0, 0, 0, 4)
		end
	end)
	RunService.RenderStepped:Connect(function()
		if not held then
			-- (The friends list has it at the top.)
			if up and up.from and G.FriendsOpen() then InvitePop.Hide() end
			return
		end
		local share = (os.clock() - held.at) / InvitePop.HOLD
		ui.bar.Size = UDim2.new(math.min(share, 1), 0, 0, 4)
		if share >= 1 then InvitePop.Take() end
	end)

	-- Why not, when there is no menu up to say it.
	task.spawn(function()
		local remotes = ReplicatedStorage:WaitForChild("GlacierRemotes")
		local hub = remotes:WaitForChild("GlacierHub", 30)
		if not hub then return end
		hub.OnClientEvent:Connect(function(op, a, bad)
			if op == "notice" and not menuUp() then InvitePop.Say(bad and "NOT THIS TIME" or "FRIENDS", tostring(a), nil, bad) end
		end)
	end)
end

return InvitePop
