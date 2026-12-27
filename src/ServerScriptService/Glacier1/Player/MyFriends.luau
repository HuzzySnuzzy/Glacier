-- ModuleScript: MyFriends (client)
-- YOUR FRIENDS (docs/HUB.md, Friends): who is online, which only your own
-- client can ask Roblox; the rest of them; and, from HubServer, which match
-- those in this game are in. The server hears who is online too, so a bot is
-- never a friend who is playing (FriendsServer). Player/FriendsMenu shows them.
--
--   MyFriends.Rows(offline)   GlacierModules.Friends.Rows; nil until in
--   MyFriends.Look()          asked again (Roblox keeps an answer 30 s)
--   MyFriends.Where()         only which match they are in, asked again
--   MyFriends.Changed         a BindableEvent
--   MyFriends.Ask(id)         asked in, in the game itself: for one who is in it
--                             (HubServer brings it up on their screen)
--   MyFriends.Asked(id)       ...they were, a moment ago
--   MyFriends.Invite(id?)     Roblox's own invite window, for one or any
--   MyFriends.Invites()       the ones to you: { { from, name, text, kind, game,
--                             map, till, party } }, newest first (till: os.clock;
--                             party: it is where your party is going)
--   MyFriends.Accept(from)    ...and MyFriends.Refuse(from)
--   MyFriends.Came            a BindableEvent: "invite", or "soon", and the invite;
--                             "answer", what the server said of one of yours
--   MyFriends.Problem()       why there is no list, or nil

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService     = game:GetService("SocialService")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Friends = require(Modules:WaitForChild("Friends"))

local MyFriends = {}
MyFriends.Changed = Instance.new("BindableEvent")
MyFriends.Came = Instance.new("BindableEvent")

local plr = Players.LocalPlayer
local EVERY, AGAIN = 90, 30     -- seconds: by itself; no sooner than, asked
local WHERE_AGAIN = 12          -- and for where they are
local MOST = 25                 -- asked about at once
local SAID = 45                 -- seconds "INVITED" stands beside one

local online, all, where = nil, nil, {}
local looked, looking, problem = -math.huge, false, nil
local told, hub = nil, nil
local pass = nil                -- the host's word, for a game of yours (HubServer)
local turn, askedAbout, askedAt = 1, {}, -math.huge
local invites, asked = {}, {}   -- [from] = the invite; [id] = when you asked them

local function changed() MyFriends.Changed:Fire() end

-- Which match they are in: of those online, and a few of the others each time
-- (Friends.Ask says why). `more`: with those.
local function askWhere(more)
	if not hub or not online then return end
	local ids, after = Friends.Ask(more and all or nil, online, where, game.PlaceId, turn, MOST)
	if more then turn = after end
	if #ids == 0 then return end
	askedAbout, askedAt = ids, os.clock()
	hub:FireServer("friends", ids)
end

function MyFriends.Where()
	if os.clock() - askedAt >= WHERE_AGAIN then askWhere(false) end
end

local function readAll()
	local list = {}
	local pages = Players:GetFriendsAsync(plr.UserId)
	while true do
		for _, item in ipairs(pages:GetCurrentPage()) do
			if type(item.Id) == "number" and item.Id > 0 then table.insert(list, { id = item.Id, name = item.DisplayName, user = item.Username }) end
		end
		if pages.IsFinished or #list >= Friends.MOST then break end
		pages:AdvanceToNextPageAsync()
	end
	return list
end

-- Now, if the last answer is old enough to be worth it.
function MyFriends.Look()
	-- (A Studio test's extra players are nobody Roblox knows.)
	if plr.UserId <= 0 then problem = "a test player has no friends" return end
	if looking or os.clock() - looked < AGAIN then return end
	looking = true
	if not online and problem then
		problem = nil
		changed()
	end
	task.spawn(function()
		local ok, got = pcall(function() return plr:GetFriendsOnlineAsync(Friends.MOST) end)
		looked, looking = os.clock(), false
		if ok and type(got) == "table" then
			online, problem = got, nil
			local ids = {}
			for _, o in ipairs(got) do
				if type(o.VisitorId) == "number" then table.insert(ids, o.VisitorId) end
			end
			if told then told:FireServer("online", ids) end
		else
			problem = tostring(got)
			looked -= AGAIN - 5
		end
		if not all then
			local okAll, list = pcall(readAll)
			if okAll then all = list end
		end
		askWhere(true)
		changed()
	end)
end

function MyFriends.Problem() return online == nil and problem or nil end

function MyFriends.Rows(offline)
	if not online then return nil end
	local here = {}
	for _, p in ipairs(Players:GetPlayers()) do if p ~= plr then here[p.UserId] = true end end
	return Friends.Rows(all, online, here, where, game.PlaceId, offline)
end

function MyFriends.Ask(id)
	if not hub then return end
	asked[id] = os.clock()
	hub:FireServer("invite", id)
	changed()
end

function MyFriends.Asked(id) return asked[id] ~= nil and os.clock() - asked[id] < SAID end

function MyFriends.Invites()
	local list, now = {}, os.clock()
	for from, one in pairs(invites) do
		if one.till <= now then invites[from] = nil else table.insert(list, one) end
	end
	table.sort(list, function(a, b) return a.till > b.till end)
	return list
end

function MyFriends.Accept(from)
	if not invites[from] or not hub then return false end
	invites[from] = nil
	hub:FireServer("accept", from)
	changed()
	return true
end

function MyFriends.Refuse(from)
	if not invites[from] or not hub then return end
	invites[from] = nil
	hub:FireServer("refuse", from)
	changed()
end

-- Roblox's own window, over the menu. What it carries says who asked, so the
-- friend comes in to the match you are in (HubServer).
function MyFriends.Invite(id, done)
	task.spawn(function()
		local ok, may = pcall(function()
			if id == nil then return SocialService:CanSendGameInviteAsync(plr) end
			return SocialService:CanSendGameInviteAsync(plr, id)
		end)
		if ok and may then
			ok = pcall(function()
				local options = Instance.new("ExperienceInviteOptions")
				if id then options.InviteUser = id end
				options.LaunchData = Friends.Invite(plr.UserId, pass)
				SocialService:PromptGameInvite(plr, options)
			end)
		end
		if done then done(ok and may == true) end
	end)
end

function MyFriends.Start()
	task.spawn(function()
		local remotes = ReplicatedStorage:WaitForChild("GlacierRemotes")
		told = remotes:WaitForChild("GlacierFriends", 30)
		hub = remotes:WaitForChild("GlacierHub", 30)
		if hub then
			hub.OnClientEvent:Connect(function(op, a, b, c)
				if op == "friends" and type(a) == "table" then
					for _, id in ipairs(askedAbout) do where[id] = nil end
					for _, w in ipairs(a) do
						if type(w) == "table" and type(w.id) == "number" then where[w.id] = w end
					end
					changed()
				elseif op == "state" and type(a) == "table" then
					pass = type(a.pass) == "string" and a.pass or nil
				elseif op == "invite" and type(a) == "table" and type(a.from) == "number" then
					local one = { from = a.from, name = tostring(a.name), text = tostring(a.text or ""), kind = a.kind, game = a.game, map = a.map, party = a.party == true,
						till = os.clock() + (tonumber(a.left) or 60) }
					invites[a.from] = one
					changed()
					MyFriends.Came:Fire("invite", one)
				elseif op == "invitesoon" and type(a) == "number" then
					MyFriends.Came:Fire("soon", { from = a, name = tostring(b) })
				elseif op == "invited" and type(a) == "number" then
					if not b then asked[a] = nil end
					changed()
					MyFriends.Came:Fire("answer", { to = a, sent = b, why = c })
				elseif op == "going" and a ~= nil then
					invites = {}
				end
			end)
		end
		while true do
			MyFriends.Look()
			task.wait(EVERY)
		end
	end)
	-- (Somebody of theirs came or went: the list says so at once.)
	Players.PlayerAdded:Connect(changed)
	Players.PlayerRemoving:Connect(function() task.defer(changed) end)
end

return MyFriends
