-- ModuleScript: FriendsMenu (client)
-- YOUR FRIENDS (docs/HUB.md, Friends), over whatever main menu is up: F, or
-- Triangle / Y, there and back.
--
-- Who is online, those in this game first, each with what they are doing.
-- Picking one in a match goes in with them; anybody else is asked in, by
-- Roblox's own window. The rest of your friends are a line away.
--
--   Glacier.OpenFriends(theme)   theme.look, as Glacier.OpenClasses'
--   Glacier.FriendsOpen()

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService  = game:GetService("UserInputService")

local Modules    = ReplicatedStorage:WaitForChild("GlacierModules")
local ButtonIcons = require(Modules:WaitForChild("ButtonIcons"))
local Friends    = require(Modules:WaitForChild("Friends"))
local MenuScreen = require(Modules:WaitForChild("MenuScreen"))
local G          = require(ReplicatedStorage:WaitForChild("Glacier"))
local Input      = require(script.Parent:WaitForChild("Input"))
local MyFriends  = require(script.Parent:WaitForChild("MyFriends"))

local FriendsMenu = {}
FriendsMenu.KEYS = { [Enum.KeyCode.F] = true, [Enum.KeyCode.ButtonY] = true }

local plr = Players.LocalPlayer
local screen, theme, live = nil, nil, nil
local OWNER = "GlacierFriendsMenu"
local offline = false          -- the ones who are not online, listed too
local turned = -math.huge      -- when it last opened or shut
local GOOD, QUIET = MenuScreen.GOOD, Color3.fromRGB(120, 124, 130)

local function upper(s) return string.upper(tostring(s or "")) end
local function face(id) return ("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150"):format(id) end
local function inMatch() return ReplicatedStorage:GetAttribute("GlacierMatch") ~= nil and ReplicatedStorage:GetAttribute("GlacierRole") == "match" end

local function follow(row)
	local remotes = ReplicatedStorage:FindFirstChild("GlacierRemotes")
	local hub = remotes and remotes:FindFirstChild("GlacierHub")
	if not hub then return end
	FriendsMenu.Close()
	hub:FireServer("with", row.id)
end

local function invite(row)
	screen:Say("OPENING ROBLOX'S INVITES")
	MyFriends.Invite(row and row.id, function(ok)
		if not ok and screen.showing then screen:Say(row and ("ROBLOX WILL NOT LET YOU INVITE %s"):format(upper(row.name)) or "ROBLOX WILL NOT LET YOU INVITE ANYONE HERE", true) end
	end)
end

local pages = {}

local function lineFor(row)
	local w, joins = row.where, row.state == "match" and row.where.may == true
	local lines = { { row.words } }
	if row.user and row.user ~= row.name then table.insert(lines, { "Username", "@" .. row.user }) end
	if w and w.n then table.insert(lines, { "Players", ("%d / %d"):format(w.n, w.x or 0) }) end
	if w and w.kind == "custom" then table.insert(lines, { "Game", "Custom" }) end
	return {
		id = "f" .. row.id, text = row.name, value = row.words, small = true,
		valueColor = (row.state == "here" or row.state == "match" or row.state == "menu") and GOOD or QUIET,
		card = { title = row.name, image = face(row.id), whole = true, lines = lines },
		disabled = row.state == "here",
		desc = row.state == "here" and "Here with you." or joins and "Join them." or row.state == "match" and (row.where.why or "You cannot join them there.") .. " Pick them to ask them over here."
			or "Ask them to come and play.",
		press = function()
			if not joins then return invite(row) end
			if inMatch() then screen:Open("leave", row) else follow(row) end
		end,
	}
end

pages.friends = function(page)
	page.title, page.heading = "FRIENDS", "<  BACK"
	page.accent, page.backdrop = MenuScreen.Accent(theme and theme.look or "glacier"), "world"
	local rows = MyFriends.Rows(true)
	if not rows then
		local why = MyFriends.Problem()
		page.subtitle = why and "ROBLOX DID NOT ANSWER" or "ASKING ROBLOX"
		page:Add({ text = why and "TRY AGAIN" or "ONE MOMENT", desc = why or "Who is online.", disabled = not why, press = MyFriends.Look })
		return page:Back("BACK", "Back to the menu.")
	end
	local online, playing = Friends.Count(rows)
	page.subtitle = online == 0 and "NOBODY IS ONLINE" or ("%d ONLINE%s"):format(online, playing > 0 and ("  /  %d IN THIS GAME"):format(playing) or "")
	for i = 1, online do page:Add(lineFor(rows[i])) end
	page:Add({ text = "INVITE FRIENDS", small = online > 0, gap = true, desc = "Pick who to ask in Roblox's own window. They come straight in to the match you are in.", press = function() invite(nil) end })
	if #rows > online then
		page:Add({ text = offline and "HIDE OFFLINE" or "SHOW OFFLINE", value = tostring(#rows - online), small = online > 0, desc = "Your friends who are not online.", press = function()
			offline = not offline
			screen:Refresh()
		end })
		if offline then
			for i = online + 1, #rows do page:Add(lineFor(rows[i])) end
		end
	end
	page:Back("BACK", "Back to the menu.")
end

-- From inside a match: it is left for theirs.
pages.leave = function(page)
	local row = page.arg
	page.heading = "JOIN " .. upper(row.name)
	page:Add({ text = "LEAVE AND JOIN", desc = "Out of this match, and into theirs.", press = function() follow(row) end })
	page:Back("STAY")
end

--=====================================================================
-- OPEN AND SHUT
--=====================================================================

function FriendsMenu.IsOpen() return screen ~= nil and screen.showing end

function FriendsMenu.Close()
	if not FriendsMenu.IsOpen() then return end
	turned = os.clock()
	screen:Hide()
	pcall(Input.SetModal, OWNER, false)
end

function FriendsMenu.Open(with)
	if with == false then return FriendsMenu.Close() end
	-- (One press is heard by the menu under it and by this: only once.)
	if FriendsMenu.IsOpen() or os.clock() - turned < 0.15 then return end
	turned = os.clock()
	theme = type(with) == "table" and with or { look = "glacier" }
	offline = false
	MyFriends.Look()
	screen:Show("friends", {})
	pcall(Input.SetModal, OWNER, true)
end

-- The line for it in a menu.
function FriendsMenu.Line()
	local rows = MyFriends.Rows(false)
	local online, playing = 0, 0
	if rows then online, playing = Friends.Count(rows) end
	return { text = "FRIENDS", value = online > 0 and online .. " ONLINE" or nil,
		desc = playing > 0 and ("%d of your friends %s in this game now: see where, and join them."):format(playing, playing == 1 and "is" or "are") or "Who is online. Join them, or ask them in." }
end

-- `when()`: whether the engine's own main menu is what is up, and its look.
function FriendsMenu.Init(when)
	live = when
	screen = MenuScreen.new({
		name = "GlacierFriendsMenu", order = 53, pages = pages, onBack = FriendsMenu.Close,
		hint = function(pad) return pad and ButtonIcons.Mark("buttony") .. "  close" or "F  close" end,
		covered = function() return G.SettingsOpen() end,
	})
	local opener = Instance.new("BindableEvent")
	opener.Name = "Open"
	opener.Parent = screen.gui
	opener.Event:Connect(FriendsMenu.Open)
	local menu = plr:WaitForChild("PlayerGui"):WaitForChild("menu")
	menu:GetPropertyChangedSignal("Enabled"):Connect(FriendsMenu.Close)
	UserInputService.InputBegan:Connect(function(input)
		if not FriendsMenu.KEYS[input.KeyCode] or UserInputService:GetFocusedTextBox() then return end
		if FriendsMenu.IsOpen() then
			if os.clock() - turned > 0.15 and screen:Live() then FriendsMenu.Close() end
			return
		end
		local look = live and live()
		if look then FriendsMenu.Open({ look = look }) end
	end)
	MyFriends.Start()
	MyFriends.Changed.Event:Connect(function()
		if FriendsMenu.IsOpen() then screen:Refresh() end
	end)
end

return FriendsMenu
