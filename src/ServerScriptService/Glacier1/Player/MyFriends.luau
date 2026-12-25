-- ModuleScript: MyFriends (client)
-- YOUR FRIENDS (docs/HUB.md, Friends): who is online, which only your own
-- client can ask Roblox; the rest of them; and, from HubServer, which match
-- those in this game are in. The server hears who is online too, so a bot is
-- never a friend who is playing (FriendsServer). Player/FriendsMenu shows them.
--
--   MyFriends.Rows(offline)   GlacierModules.Friends.Rows; nil until in
--   MyFriends.Look()          asked again (Roblox keeps an answer 30 s)
--   MyFriends.Changed         a BindableEvent
--   MyFriends.Invite(id?)     Roblox's own invite window, for one or any
--   MyFriends.Problem()       why there is no list, or nil

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService     = game:GetService("SocialService")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Friends = require(Modules:WaitForChild("Friends"))

local MyFriends = {}
MyFriends.Changed = Instance.new("BindableEvent")

local plr = Players.LocalPlayer
local EVERY, AGAIN = 90, 30     -- seconds: by itself; no sooner than, asked

local online, all, where = nil, nil, {}
local looked, looking, problem = -math.huge, false, nil
local told, hub = nil, nil

local function changed() MyFriends.Changed:Fire() end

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
			local ids, here = {}, {}
			for _, o in ipairs(got) do
				if type(o.VisitorId) == "number" then
					table.insert(ids, o.VisitorId)
					if o.PlaceId == game.PlaceId then table.insert(here, o.VisitorId) end
				end
			end
			if told then told:FireServer("online", ids) end
			-- Those in this game: what match they are in (HubServer).
			if hub and #here > 0 then hub:FireServer("friends", here) else where = {} end
		else
			problem = tostring(got)
			looked -= AGAIN - 5
		end
		if not all then
			local okAll, list = pcall(readAll)
			if okAll then all = list end
		end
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

-- Roblox's own window, over the menu. What it carries says who asked, so the
-- friend comes in to the match you are in (HubServer).
function MyFriends.Invite(id, done)
	task.spawn(function()
		local ok, may = pcall(function()
			return SocialService:CanSendGameInviteAsync(plr, id)
		end)
		if ok and may then
			ok = pcall(function()
				local options = Instance.new("ExperienceInviteOptions")
				if id then options.InviteUser = id end
				options.LaunchData = Friends.Invite(plr.UserId)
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
			hub.OnClientEvent:Connect(function(op, a)
				if op ~= "friends" or type(a) ~= "table" then return end
				where = {}
				for _, w in ipairs(a) do
					if type(w) == "table" and type(w.id) == "number" then where[w.id] = w end
				end
				changed()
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
