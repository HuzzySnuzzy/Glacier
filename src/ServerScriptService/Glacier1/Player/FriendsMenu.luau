-- ModuleScript: FriendsMenu (client)
-- YOUR FRIENDS (docs/HUB.md, Friends), over whatever main menu is up: F, or
-- Triangle / Y, there and back.
--
-- Who has asked you in, first; then your party (Player/MyParty), and who is online,
-- those in this game first, each with their rank and what they are doing. Picking
-- one is what there is to do about them: join them, ask them into your party or in to
-- this match (on their own screen: Player/InvitePop), or, for one who is not in
-- this game, Roblox's own invite. The rest of your friends are a line away. In a game
-- of your own: who can join it.
--
--   Glacier.OpenFriends(theme)   theme.look, as Glacier.OpenClasses'
--   Glacier.FriendsOpen()

local HttpService       = game:GetService("HttpService")
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService  = game:GetService("UserInputService")

local Modules    = ReplicatedStorage:WaitForChild("GlacierModules")
local ButtonIcons = require(Modules:WaitForChild("ButtonIcons"))
local Typing     = require(Modules:WaitForChild("Typing"))
local Press      = require(Modules:WaitForChild("Press"))
local Friends    = require(Modules:WaitForChild("Friends"))
local Career     = require(Modules:WaitForChild("Career"))
local HubLogic   = require(Modules:WaitForChild("HubLogic"))
local MenuScreen = require(Modules:WaitForChild("MenuScreen"))
local PackMenu   = require(Modules:WaitForChild("PackMenu"))
local G          = require(ReplicatedStorage:WaitForChild("Glacier"))
local Input      = require(script.Parent:WaitForChild("Input"))
local MyFriends  = require(script.Parent:WaitForChild("MyFriends"))
local MyParty    = require(script.Parent:WaitForChild("MyParty"))
local Standing   = require(script.Parent:WaitForChild("Standing"))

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

-- The match this is, as everyone is told of it (HubServer), or nil.
local function match()
	if not inMatch() then return nil end
	local ok, m = pcall(function() return HttpService:JSONDecode(ReplicatedStorage:GetAttribute("GlacierMatch")) end)
	return ok and type(m) == "table" and m or nil
end

local function tell(...)
	local remotes = ReplicatedStorage:FindFirstChild("GlacierRemotes")
	local hub = remotes and remotes:FindFirstChild("GlacierHub")
	if not hub then return false end
	hub:FireServer(...)
	return true
end

local function follow(row)
	FriendsMenu.Close()
	tell("with", row.id)
end

-- Roblox's own window. (At the menu it is into your party that they come.)
local function invite(row)
	screen:Say("OPENING ROBLOX'S INVITES")
	if not inMatch() then MyParty.Do("open") end
	MyFriends.Invite(row and row.id, function(ok)
		if not ok and screen.showing then screen:Say(row and ("ROBLOX WILL NOT LET YOU INVITE %s"):format(upper(row.name)) or "ROBLOX WILL NOT LET YOU INVITE ANYONE HERE", true) end
	end)
end

local pages = {}

local function inGame(row) return row.state == "match" or row.state == "menu" end

-- How far they are, before their name; and beside their picture.
local function markOf(id)
	local far = Standing.Of(id)
	return far and { rank = far.rank, prestige = far.prestige } or nil
end
local function cardOf(row)
	local w, far, mate = row.where, Standing.Of(row.id), MyParty.Has(row.id)
	local lines = {}
	if far then
		table.insert(lines, { "Rank", Career.RankName(far.prestige, far.rank) })
		table.insert(lines, { "Prestige", far.prestige > 0 and tostring(far.prestige) or "None" })
		table.insert(lines, { "K/D", Career.Ratio(far.k, far.d) })
	end
	if row.words then table.insert(lines, { "Now", row.words }) end
	if w and w.n then table.insert(lines, { "Players", ("%d / %d"):format(w.n, w.x or 0) }) end
	if w and w.kind == "custom" then table.insert(lines, { "Game", "Custom" }) end
	if mate then table.insert(lines, { "Party", MyParty.Now().lead == row.id and "Leads yours" or "In yours" }) end
	if row.user and row.user ~= row.name then table.insert(lines, { "Username", "@" .. row.user }) end
	return { title = row.name, image = face(row.id), whole = true, lines = lines }
end

local function lineFor(row)
	local mate = MyParty.Has(row.id)
	local sent = MyParty.Asked(row.id) or MyFriends.Asked(row.id)
	return {
		id = "f" .. row.id, text = row.name, value = sent and "INVITED" or mate and "IN YOUR PARTY" or row.words, small = true, mark = markOf(row.id),
		valueColor = (row.state == "here" or inGame(row)) and GOOD or QUIET, card = cardOf(row),
		desc = mate and "In your party." or row.state == "here" and "Here with you." or row.state == "match" and row.where.may == true and "In a match you can join."
			or inGame(row) and "In this game. Ask them along." or "Ask them to come and play.",
		press = function() screen:Open("friend", row.id) end,
	}
end

-- Who has asked you in: to a match, or into their party.
local function addInvites(page)
	local n = 0
	for _, one in ipairs(MyParty.Invites()) do
		n += 1
		page:Add({
			id = "p" .. one.from, text = ("JOIN %s'S PARTY"):format(upper(one.name)), value = ("%d / %d"):format(one.n, one.x), valueColor = GOOD,
			card = { title = one.name, image = face(one.from), whole = true, lines = { { "HAS ASKED YOU INTO THEIR PARTY" } } },
			desc = (MyParty.Now() and "You leave yours for it. " or "") .. (inMatch() and not Players:GetPlayerByUserId(one.from) and "You leave this match, to go where they are." or "You go from game to game together."),
			press = function()
				FriendsMenu.Close()
				MyParty.Accept(one.from)
			end,
		})
	end
	for _, one in ipairs(MyFriends.Invites()) do
		n += 1
		page:Add({
			id = "i" .. one.from, text = "JOIN " .. upper(one.name), value = one.text, valueColor = GOOD,
			card = { title = one.name, image = face(one.from), whole = true, lines = { { one.party and "HAS TAKEN YOUR PARTY THERE" or "HAS ASKED YOU IN" }, { one.text } } },
			desc = inMatch() and "They have asked you in. You leave this match for theirs." or "They have asked you in.",
			press = function()
				FriendsMenu.Close()
				MyFriends.Accept(one.from)
			end,
		})
	end
	return n
end

-- YOUR PARTY, and in to the match it is in without you.
local function addParty(page)
	local party = MyParty.Now()
	if not party then return end
	local names = {}
	for _, one in ipairs(party.m) do if one.id ~= plr.UserId then table.insert(names, one.name) end end
	page:Add({ id = "party", text = "YOUR PARTY", value = ("%d / %d"):format(#party.m, party.x), valueColor = GOOD, small = true,
		desc = "With " .. table.concat(names, ", ") .. ".", press = function() screen:Open("party") end })
end
local function addJoinParty(page)
	local where = MyParty.Elsewhere()
	if not where then return end
	page:Add({ text = "JOIN YOUR PARTY", value = where, valueColor = GOOD, desc = inMatch() and "Out of this match, and in to the one your party is in." or "In to the match they are in.",
		press = function()
			FriendsMenu.Close()
			MyParty.Do("join")
		end })
end

-- WHO CAN JOIN a game of your own, while it goes on.
local function addDoor(page)
	local m = match()
	if not m or m.kind ~= "custom" then return end
	local mine = m.hid == plr.UserId
	local join = HubLogic.JOIN_NAMES[m.join] and m.join or "all"
	page:Add({ text = "WHO CAN JOIN", small = true, value = HubLogic.JOIN_NAMES[join], disabled = not mine,
		desc = (join == "all" and "Anyone, from the server browser." or join == "friends" and "Your friends, without being asked." or "Only those you invite.")
			.. (mine and "" or " Only the host changes it."),
		step = mine and function(by)
			local at = table.find(HubLogic.JOIN, join) or 1
			tell("door", HubLogic.JOIN[(at - 1 + by) % #HubLogic.JOIN + 1])
		end or nil })
end

pages.friends = function(page)
	page.title, page.heading = "FRIENDS", "<  BACK"
	-- (Over a pack's own menu: in its colour, on its pictures.)
	local own = PackMenu.Now()
	page.accent, page.backdrop = own and own.accent or MenuScreen.Accent(theme and theme.look or "glacier"), "world"
	page.skin = own and own.skin or nil
	local asking = addInvites(page)
	addParty(page)
	local rows = MyFriends.Rows(true)
	if not rows then
		local why = MyFriends.Problem()
		page.subtitle = why and "ROBLOX DID NOT ANSWER" or "ASKING ROBLOX"
		page:Add({ text = why and "TRY AGAIN" or "ONE MOMENT", desc = why or "Who is online.", disabled = not why, press = MyFriends.Look })
		return page:Back("BACK", "Back to the menu.")
	end
	local online, playing = Friends.Count(rows)
	page.subtitle = online == 0 and "NOBODY IS ONLINE" or ("%d ONLINE%s"):format(online, playing > 0 and ("  /  %d IN THIS GAME"):format(playing) or "")
	local ids = {}
	for i, row in ipairs(rows) do
		if i <= online or offline then table.insert(ids, row.id) end
	end
	Standing.Want(ids)
	for i = 1, online do
		local line = lineFor(rows[i])
		line.gap = i == 1 and (asking > 0 or MyParty.Now() ~= nil)
		page:Add(line)
	end
	page:Add({ text = "INVITE FRIENDS", small = online > 0, gap = true, desc = "Anybody, in Roblox's own window. " .. (inMatch() and "They come straight in to the match you are in." or MyParty.On() and "They come into your party." or "They come to where you are."), press = function() invite(nil) end })
	addDoor(page)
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

-- ONE OF THEM, by id: a friend, or somebody of your party who is not one.
local function rowOf(id)
	for _, row in ipairs(MyFriends.Rows(true) or {}) do if row.id == id then return row end end
	local one = MyParty.Member(id)
	if not one then return nil end
	local here = Players:GetPlayerByUserId(id) ~= nil
	local state = one.away and "offline" or here and "here" or one.w and "match" or "menu"
	return { id = id, name = one.name, state = state, where = { text = one.w }, words = one.away and "AWAY" or here and "WITH YOU" or one.w or "AT THE MAIN MENU" }
end

pages.friend = function(page)
	local row = rowOf(page.arg)
	page.heading = row and upper(row.name) or "FRIENDS"
	if not row then
		page:Add({ text = "THEY ARE GONE", disabled = true })
		return page:Back()
	end
	page.card = cardOf(row)
	local mate, party, leads = MyParty.Has(row.id), MyParty.Now(), MyParty.Leads()
	if row.state == "match" then
		local may = row.where.may == true
		page:Add({ text = inMatch() and "LEAVE AND JOIN" or "JOIN", value = row.words, disabled = not may, why = row.where.why,
			desc = not may and (row.where.why or "You cannot join them there.") or (inMatch() and "Out of this match, and into theirs." or "Into the match they are in.")
				.. (party and (leads and " Your party comes too." or " Without your party.") or ""),
			press = function() follow(row) end })
	end
	if MyParty.On() and not mate and (inGame(row) or row.state == "here") then
		local sent, full = MyParty.Asked(row.id), MyParty.Full()
		page:Add({ text = "INVITE TO PARTY", value = sent and "INVITED" or nil, valueColor = GOOD, disabled = full, why = "Your party is full",
			desc = full and "Your party is full." or "They go with you from then on, whatever you play.",
			press = function() MyParty.Ask(row.id) end })
	end
	if inGame(row) and (inMatch() or not mate and not MyParty.On()) then
		local sent = MyFriends.Asked(row.id)
		page:Add({ text = inMatch() and "INVITE TO THIS MATCH" or "ASK ALONG", value = sent and "INVITED" or nil, valueColor = GOOD,
			desc = inMatch() and "It comes up on their screen, and one press brings them." or "They are asked in as soon as you are in a match.",
			press = function() MyFriends.Ask(row.id) end })
	end
	if not inGame(row) and row.state ~= "here" and not mate then
		page:Add({ text = "INVITE TO THE GAME", desc = "With an invite from Roblox. " .. (inMatch() and "They come straight in to this match." or MyParty.On() and "They come into your party." or "They come to where you are."),
			press = function() invite(row) end })
	end
	if mate and leads then
		page:Add({ text = "MAKE LEADER", desc = "They pick what the party plays, in your place.", press = function()
			MyParty.Do("lead", row.id)
			screen:Back()
		end })
		page:Add({ text = "REMOVE FROM PARTY", desc = "They stay where they are, but do not come along any more.", press = function()
			MyParty.Do("kick", row.id)
			screen:Back()
		end })
	end
	page:Back("BACK")
end

pages.party = function(page)
	page.heading = "YOUR PARTY"
	local party = MyParty.Now()
	if not party then
		page:Add({ text = "NOBODY IN IT", disabled = true, desc = "Pick a friend, and ask them in." })
		return page:Back()
	end
	page.subtitle = ("%d / %d"):format(#party.m, party.x)
	addJoinParty(page)
	local ids = {}
	for i, one in ipairs(party.m) do
		table.insert(ids, one.id)
		local me, row = one.id == plr.UserId, rowOf(one.id)
		local where = one.away and "AWAY" or not me and row.state ~= "here" and (one.w or "AT THE MAIN MENU") or nil
		page:Add({ id = "m" .. one.id, text = one.name, small = true, gap = i == 1 and #page.items > 0, mark = markOf(one.id), card = row and cardOf(row) or nil,
			value = where or one.id == party.lead and "LEADER" or me and "YOU" or "WITH YOU", valueColor = one.id == party.lead and not where and GOOD or QUIET,
			desc = one.away and "Out of the game for now. Their place is kept a minute." or one.id == party.lead and (me and "You pick what the party plays." or "They pick what the party plays.") or "",
			disabled = me, press = function() screen:Open("friend", one.id) end })
	end
	page:Add({ text = "LEAVE THE PARTY", gap = true, small = true, desc = "You stay where you are, and go your own way from here.", press = function()
		MyParty.Do("leave")
		screen:Back()
	end })
	page:Back()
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
	MyFriends.Where()
	screen:Show("friends", {})
	pcall(Input.SetModal, OWNER, true)
	-- Where they are, kept up to date while it is up.
	local mine = turned
	task.spawn(function()
		while true do
			task.wait(13)
			if turned ~= mine or not FriendsMenu.IsOpen() then return end
			MyFriends.Where()
		end
	end)
end

-- The line for it in a menu.
function FriendsMenu.Line()
	local rows = MyFriends.Rows(false)
	local online, playing = 0, 0
	if rows then online, playing = Friends.Count(rows) end
	local asks = MyParty.Invites()[1]
	if asks then return { text = "FRIENDS", value = "INVITE", valueColor = GOOD, desc = ("%s has asked you into their party."):format(asks.name) } end
	local first = MyFriends.Invites()[1]
	if first then return { text = "FRIENDS", value = "INVITE", valueColor = GOOD, desc = ("%s has asked you in: %s."):format(first.name, first.text) } end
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
		if not FriendsMenu.KEYS[input.KeyCode] or Typing.Now() then return end
		if FriendsMenu.IsOpen() then
			if os.clock() - turned > 0.15 and screen:Live() and Press.Take(input) then FriendsMenu.Close() end
			return
		end
		local look = live and live()
		if look and Press.Take(input) then FriendsMenu.Open({ look = look }) end
	end)
	MyFriends.Start()
	MyParty.Start()
	Standing.Init()
	for _, of in ipairs({ MyFriends, MyParty, Standing }) do
		of.Changed.Event:Connect(function()
			if FriendsMenu.IsOpen() then screen:Refresh() end
		end)
	end
	ReplicatedStorage:GetAttributeChangedSignal("GlacierMatch"):Connect(function()
		if FriendsMenu.IsOpen() then screen:Refresh() end
	end)
	-- What became of one of yours.
	MyFriends.Came.Event:Connect(function(what, one)
		if what ~= "answer" or not FriendsMenu.IsOpen() then return end
		if one.sent == "party" then
			screen:Say("ASKED INTO YOUR PARTY")
		elseif one.sent == "later" then
			screen:Say("THEY ARE ASKED IN AS SOON AS YOU ARE IN A MATCH")
		elseif one.sent then
			screen:Say("INVITED")
		else
			screen:Say(upper(one.why), true)
		end
	end)
end

return FriendsMenu
