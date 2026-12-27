-- ModuleScript: HubParty
-- Parent: Glacier1
--
-- PARTIES (docs/HUB.md): friends who go from game to game together, whatever
-- the mode and whichever servers they are on. GlacierModules.Party has the rules;
-- this keeps each party and tells everyone in it. HubServer makes one, asks it who
-- goes along with somebody, and does the sending itself.
--
-- KEPT IN MEMORY STORES, for no longer than anybody is in one:
--   GlacierParties    [party id] = the party, as Party describes it
--   GlacierPartyOf    [user id] = the id of the party they are in
--
-- Each server says who of a party is there and which match that is, as they come
-- and every Party.BEAT seconds; whoever goes quiet is taken out by the others'
-- servers. A change is told to those on other servers by the message that invites
-- go by (HubServer, post): only that there is one, and they read it.
--
-- `Party` on a Player is the same number for those of one party in this server:
-- how a mode keeps them on one side (Glacier.PartyOf); `PartyLead` on the one who
-- leads it (Glacier.LeadsParty).

local HttpService        = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local Players            = game:GetService("Players")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Config  = require(Modules:WaitForChild("Config"))
local Party   = require(Modules:WaitForChild("Party"))

local HubParty = {}

local OF_LIFE = 4 * 60 * 60     -- what says which party somebody is in (checked against it)
local INVITE_FOR = Party.ASKED

-- o, from HubServer:
--   attempt(what, fn)      say(plr, op, ...)       post(user id, letter)
--   isFriend(plr, id)      match()                 the match this is, in words, or nil
function HubParty.new(o)
	local api = {}
	local known, of = {}, {}       -- [party id] = it, as last heard; [plr] = the id of theirs
	local reading = {}             -- [party id] = true: being read again
	local numbers, nextNumber = {}, 0

	local function parties() return MemoryStoreService:GetHashMap("GlacierParties") end
	local function belongs() return MemoryStoreService:GetHashMap("GlacierPartyOf") end

	local function most() return math.floor(tonumber(Config.Values.sv_party_max) or Party.MOST) end
	function api.On() return most() >= 2 end
	local function who(plr) return { id = plr.UserId, name = plr.DisplayName, w = o.match() } end

	local function mark(plr, pid)
		of[plr] = pid
		if pid and not numbers[pid] then
			nextNumber += 1
			numbers[pid] = nextNumber
		end
		local p = pid and known[pid]
		local real = p ~= nil and Party.Real(p)
		plr:SetAttribute("Party", real and numbers[pid] or nil)
		plr:SetAttribute("PartyLead", real and p.lead == plr.UserId or nil)
	end

	-- Which party somebody is in, kept for whatever server they come to next.
	local function remember(id, pid)
		task.spawn(function()
			o.attempt("whose party", function()
				if pid then belongs():SetAsync(tostring(id), pid, OF_LIFE) else belongs():RemoveAsync(tostring(id)) end
			end)
		end)
	end

	local function show(plr)
		o.say(plr, "party", Party.Shown(of[plr] and known[of[plr]], plr.UserId, most()))
	end

	-- IT IS LIKE THIS NOW: everybody of it here shown; and, when `tell`, those on
	-- other servers told to look.
	local function settle(pid, after, tell, before)
		before = before or known[pid]
		if after and after.over then after = nil end
		-- (Two changes at once can come back the other way round: the newer stays.)
		local have = known[pid]
		if after and have and (tonumber(have.rev) or 0) > (tonumber(after.rev) or 0) then after = have end
		known[pid] = after
		for _, plr in ipairs(Players:GetPlayers()) do
			-- (One who has gone over to another party is still in this one for a moment.)
			local inIt = Party.Has(after, plr.UserId) and (of[plr] == nil or of[plr] == pid)
			if inIt or of[plr] == pid then
				if inIt then
					mark(plr, pid)
				else
					mark(plr, nil)
					remember(plr.UserId, nil)
				end
				show(plr)
			end
		end
		if not after then numbers[pid] = nil end
		if not tell or Party.Same(before, after) then return end
		local told = {}
		for _, p in ipairs({ before or { m = {} }, after or { m = {} } }) do
			for _, one in ipairs(p.m) do
				if not told[one.id] and not one.away and not Players:GetPlayerByUserId(one.id) then
					told[one.id] = true
					task.spawn(o.post, one.id, { party = pid, rev = after and after.rev or 1e12 })
				end
			end
		end
	end

	-- `fn(party, now)` on it: what it is after, or nil and why not ("gone", "store",
	-- or fn's own word). Whoever has gone quiet goes with it.
	local function change(pid, fn)
		local before, after, why = nil, nil, "gone"
		local ok = o.attempt("a party", function()
			before, after, why = nil, nil, "gone"
			parties():UpdateAsync(pid, function(old)
				before, after, why = nil, nil, "gone"
				if type(old) ~= "table" or old.over then return nil end
				local now = os.time()
				local new, whyNot = fn(old, now)
				if not new then
					why = whyNot
					return nil
				end
				new = Party.Tidy(new, now)
				new.rev = (tonumber(old.rev) or 0) + 1
				before, after = old, new
				return new
			end, Party.LIFE)
		end)
		if not ok then return nil, "store" end
		if after then
			settle(pid, after, true, before)
			if after.over then task.spawn(function() pcall(function() parties():RemoveAsync(pid) end) end) end
		elseif why == "gone" then
			settle(pid, nil, false)
		end
		return after, why
	end

	-- Read again, once however many of it are here.
	local function look(pid)
		if reading[pid] then
			while reading[pid] do task.wait(0.1) end
			return known[pid]
		end
		reading[pid] = true
		local ok, p = pcall(function() return parties():GetAsync(pid) end)
		reading[pid] = nil
		if not ok then return known[pid] end
		p = type(p) == "table" and not p.over and p or nil
		settle(pid, p, false)
		return known[pid]
	end

	--=================================================================
	-- WHAT HUBSERVER ASKS
	--=================================================================

	-- Theirs, if there is more than them in it.
	function api.Of(plr)
		local p = of[plr] and known[of[plr]]
		return p and Party.Real(p) and p or nil
	end
	function api.Leader(plr)
		local p = api.Of(plr)
		return p and p.lead or nil
	end
	function api.Together(plr, id) return Party.Has(api.Of(plr), id) end
	-- Whether they may pick a game: nobody else leads them.
	function api.MayPick(plr) return Party.MayPick(api.Of(plr), plr.UserId) end
	-- Who goes when they do: the user ids, theirs first.
	function api.Going(plr) return Party.Going(api.Of(plr), plr.UserId) end

	-- Those who go along and are here; and the ids of those who are not.
	function api.Others(plr)
		local here, away = {}, {}
		for i, id in ipairs(api.Going(plr)) do
			if i > 1 then
				local p = Players:GetPlayerByUserId(id)
				if p then table.insert(here, p) else table.insert(away, id) end
			end
		end
		return here, away
	end

	-- Off to a game: told to those on other servers. letter: where (HubServer).
	function api.Call(plr, letter)
		local _, away = api.Others(plr)
		for _, id in ipairs(away) do task.spawn(o.post, id, letter) end
	end

	-- A message about it (settle) has come.
	function api.Heard(plr, news)
		local pid = news.party
		if type(pid) ~= "string" then return end
		local p = known[pid]
		if p and (tonumber(p.rev) or 0) >= (tonumber(news.rev) or 0) then return end
		look(pid)
	end

	--=================================================================
	-- COMING AND GOING
	--=================================================================

	-- On this server: whatever party they were in, they are in it here too.
	function api.Came(plr)
		local ok, pid = pcall(function() return belongs():GetAsync(tostring(plr.UserId)) end)
		if not ok or type(pid) ~= "string" or plr.Parent ~= Players or of[plr] then return end
		local p = look(pid)
		if not Party.Has(p, plr.UserId) then
			if of[plr] == nil then remember(plr.UserId, nil) end
			return
		end
		change(pid, function(old, now) return Party.Seen(old, { [plr.UserId] = o.match() or false }, now) end)
	end

	-- Gone from this server: `sent`, to another one; else out of the game.
	function api.Gone(plr, sent)
		local pid = of[plr]
		of[plr] = nil
		if not pid then return end
		local id = plr.UserId
		if not sent then
			task.spawn(change, pid, function(old, now) return Party.Away(old, id, now) end)
		end
		for _, other in pairs(of) do if other == pid then return end end
		-- (Nobody of it left here: not kept.)
		task.delay(5, function()
			for _, other in pairs(of) do if other == pid then return end end
			known[pid], numbers[pid] = nil, nil
		end)
	end

	-- A party of their own to ask people to, if they are in none. Its id.
	local function mine(plr, seconds)
		local pid = of[plr]
		if pid then
			local p, why = change(pid, function(old, now) return Party.Asked(old, now, seconds) end)
			if p then return pid, p end
			if why ~= "gone" then return nil, why end
		end
		pid = HttpService:GenerateGUID(false)
		local p = Party.New(pid, who(plr), os.time())
		if seconds then p = Party.Asked(p, os.time(), seconds) end
		if not o.attempt("a new party", function() parties():SetAsync(pid, p, Party.LIFE) end) then return nil, "store" end
		if plr.Parent ~= Players then return nil, "gone" end
		known[pid] = p
		mark(plr, pid)
		remember(plr.UserId, pid)
		return pid, p
	end

	-- Somebody will be asked by Roblox's own invite: there is one for them to come to.
	function api.Open(plr) return mine(plr, 600) end

	local WHY = {
		full = "Your party is full", store = "Parties cannot be reached just now: try again in a moment", gone = "That party is over",
	}

	-- True, or false and why not.
	function api.Invite(plr, id)
		if not api.On() then return false, "There are no parties here" end
		if not o.isFriend(plr, id) then return false, "They are not on your friends list" end
		local before = api.Of(plr)
		if Party.Has(before, id) then return false, "They are in your party" end
		if Party.Count(before) >= most() then return false, WHY.full end
		local pid, p = mine(plr)
		if not pid then return false, WHY[p] or "Try again in a moment" end
		if not o.post(id, api.Letter(p, plr.UserId, plr.DisplayName)) then return false, "The invite did not go: try again in a moment" end
		return "party"
	end

	function api.Letter(p, from, name)
		return { inparty = p.id, from = from, name = name, n = Party.Count(p), x = most(), till = os.time() + INVITE_FOR }
	end

	-- A letter of theirs, for somebody who came by their invite: nil if they have no
	-- party with room.
	function api.LetterFrom(id, name)
		if not api.On() then return nil end
		local ok, p = pcall(function()
			local pid = belongs():GetAsync(tostring(id))
			return type(pid) == "string" and parties():GetAsync(pid) or nil
		end)
		if not ok or type(p) ~= "table" or p.over or Party.Count(p) >= most() then return nil end
		local one = Party.Find(p, id)
		if not one or one.away then return nil end
		return api.Letter(p, id, name)
	end

	-- In, by a letter: the party; or nil and why not.
	function api.Join(plr, letter)
		local pid = letter.inparty
		if of[plr] == pid and Party.Has(known[pid], plr.UserId) then return known[pid] end
		local p, why = change(pid, function(old, now)
			if not Party.Has(old, letter.from) then return nil, "gone" end
			return Party.Join(old, who(plr), now, most())
		end)
		if not p then return nil, why == "full" and "That party is full" or WHY[why] or "Try again in a moment" end
		if plr.Parent ~= Players then
			api.Gone(plr)
			return nil, "gone"
		end
		local was = of[plr]
		known[pid] = p
		mark(plr, pid)
		remember(plr.UserId, pid)
		show(plr)
		if was and was ~= pid then
			task.spawn(change, was, function(old) return Party.Leave(old, plr.UserId) end)
		end
		-- (The rest of it here: its number is known only now.)
		for _, other in ipairs(Players:GetPlayers()) do if of[other] == pid then mark(other, pid) end end
		return p
	end

	function api.Leave(plr)
		local pid = of[plr]
		if not pid then return end
		local p, why = change(pid, function(old) return Party.Leave(old, plr.UserId) end)
		if not p and why == "store" then return WHY.store end
		if of[plr] == pid then
			mark(plr, nil)
			remember(plr.UserId, nil)
			show(plr)
		end
	end

	-- The leader's. nil, or why not.
	local function lead(rule)
		return function(plr, id)
			local pid = of[plr]
			if not pid then return "You are in no party" end
			local p, why = change(pid, function(old) return rule(old, plr.UserId, id) end)
			if p then return nil end
			return why == "leader" and "Only the party's leader can do that" or why == "away" and "They are not here just now" or WHY[why]
		end
	end
	api.Kick = lead(Party.Kick)
	api.Lead = lead(Party.Lead)

	function api.Show(plr) show(plr) end

	-- As long as this server runs.
	function api.Run()
		while true do
			task.wait(Party.BEAT + math.random() * 5)
			local there = {}
			for plr, pid in pairs(of) do
				if plr.Parent == Players then
					there[pid] = there[pid] or {}
					there[pid][plr.UserId] = o.match() or false
				end
			end
			for pid, ids in pairs(there) do
				task.spawn(change, pid, function(old, now) return Party.Seen(old, ids, now) end)
			end
		end
	end

	-- Where this server is changed (a match got its map): said now.
	function api.Moved()
		local there = {}
		for plr, pid in pairs(of) do
			there[pid] = there[pid] or {}
			there[pid][plr.UserId] = o.match() or false
		end
		for pid, ids in pairs(there) do
			local p, differs = known[pid], false
			for id, w in pairs(ids) do
				local one = Party.Find(p, id)
				if one and one.w ~= (w or nil) then differs = true end
			end
			if differs then task.spawn(change, pid, function(old, now) return Party.Seen(old, ids, now) end) end
		end
	end

	return api
end

return HubParty
