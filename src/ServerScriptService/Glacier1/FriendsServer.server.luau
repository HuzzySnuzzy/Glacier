-- Script: FriendsServer
-- WHOSE FRIENDS ARE OFFLINE, for the bots to be (GlacierModules.Friends has the
-- rules; docs/HUB.md, Friends). Each player's friends are read as they join;
-- which of them are online only their own client can ask, and it says so (the
-- GlacierFriends remote), now and then. Until it has, or cannot, nobody of
-- theirs is used: a bot is never somebody who is playing.
--
-- Glacier.OfflineFriend(taken) -> { id, name } or nil. sv_bot_friends 0: none.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules  = ReplicatedStorage:WaitForChild("GlacierModules")
local Config   = require(Modules:WaitForChild("Config"))
local Friends  = require(Modules:WaitForChild("Friends"))
local Glacier  = require(ReplicatedStorage:WaitForChild("Glacier"))
local Registry = require(script.Parent:WaitForChild("Registry"))

local remote = Glacier.EnsureRemote("GlacierFriends", "RemoteEvent")

local theirs = {}        -- [plr] = { friends = { {id, name} }, online = { [id] = true } | nil, isFriend = {} }
local TRIES = 3

local function on() return Config.Values.sv_bot_friends ~= false end

local function read(plr)
	local mine = { friends = {}, isFriend = {}, reading = true }
	theirs[plr] = mine
	for try = 1, TRIES do
		local ok, why = pcall(function()
			local list, is = {}, {}
			local pages = Players:GetFriendsAsync(plr.UserId)
			while true do
				for _, item in ipairs(pages:GetCurrentPage()) do
					local name = type(item.DisplayName) == "string" and item.DisplayName ~= "" and item.DisplayName or item.Username
					if type(item.Id) == "number" and item.Id > 0 and type(name) == "string" and name ~= "" and #list < Friends.MOST then
						table.insert(list, { id = item.Id, name = name })
						is[item.Id] = true
					end
				end
				if pages.IsFinished or #list >= Friends.MOST then break end
				pages:AdvanceToNextPageAsync()
			end
			mine.friends, mine.isFriend = list, is
		end)
		if ok then break end
		if try == TRIES then warn(("[Friends] %s's could not be read: %s"):format(plr.Name, tostring(why))) end
		task.wait(try * 2)
		if plr.Parent ~= Players then return end
	end
	mine.reading = nil
end

local function came(plr)
	if not theirs[plr] and plr.UserId > 0 then task.spawn(read, plr) end
end
Players.PlayerAdded:Connect(came)
for _, plr in ipairs(Players:GetPlayers()) do came(plr) end
Players.PlayerRemoving:Connect(function(plr) theirs[plr] = nil end)

local last = {}
remote.OnServerEvent:Connect(function(plr, op, ids)
	if op ~= "online" or not theirs[plr] then return end
	local now = os.clock()
	if last[plr] and now - last[plr] < 5 then return end
	last[plr] = now
	local set = {}
	for _, id in ipairs(Friends.Ids(ids)) do set[id] = true end
	theirs[plr].online = set
end)
Players.PlayerRemoving:Connect(function(plr) last[plr] = nil end)

Registry.Friends = {
	-- An offline friend of somebody here, nobody in `taken` ({ [id or name] =
	-- true }): { id, name }, or nil.
	Offline = function(taken)
		if not on() then return nil end
		local lists, here = {}, {}
		for _, plr in ipairs(Players:GetPlayers()) do
			here[plr.UserId] = true
			local mine = theirs[plr]
			if mine and mine.online and #mine.friends > 0 then table.insert(lists, mine) end
		end
		return Friends.Offline(lists, here, taken or {}, math.random)
	end,
	-- Still a friend of somebody here, and still not playing.
	StillOffline = function(id)
		if not on() then return false end
		local known = false
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr.UserId == id then return false end
			local mine = theirs[plr]
			if mine and mine.isFriend[id] then known = true end
			if mine and mine.online and mine.online[id] then return false end
		end
		return known
	end,
	-- Is that a friend of this player's, as far as is known here?
	Is = function(plr, id)
		local mine = theirs[plr]
		return mine ~= nil and mine.isFriend[id] == true
	end,
	-- What a friend of theirs is called, if that is known here.
	Name = function(plr, id)
		local mine = theirs[plr]
		for _, f in ipairs(mine and mine.friends or {}) do
			if f.id == id then return f.name end
		end
		return nil
	end,
	-- Whether every player here has had theirs looked up; waits up to so many
	-- seconds for it.
	Wait = function(seconds)
		local till = os.clock() + (seconds or 0)
		while true do
			local all = true
			for _, plr in ipairs(Players:GetPlayers()) do
				local mine = theirs[plr]
				if on() and plr.UserId > 0 and not (mine and mine.online and not mine.reading) then all = false end
			end
			if all or os.clock() >= till then return all end
			task.wait(0.1)
		end
	end,
}
