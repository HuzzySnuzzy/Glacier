-- ModuleScript: MyParty (client)
-- YOUR PARTY (docs/HUB.md, Parties): friends who go from game to game with you,
-- as HubServer tells of it. Player/FriendsMenu asks somebody in and shows who is
-- in it, Player/PartyPanel shows it on the main menu, Player/InvitePop brings up
-- what is asked of you and says what is new.
--
--   MyParty.On()             there are parties here (not in Studio)
--   MyParty.Now()            { lead, x = the most, m = { { id, name, w = the match
--                            they are in, away } } }, longest in it first; nil for
--                            none
--   MyParty.Has(id)          MyParty.Member(id)
--   MyParty.Leads()          you pick what is played: yours to lead, or no party
--   MyParty.Elsewhere()      the match its leader is in, when you are not in it
--   MyParty.Ask(id)          in to yours, one who is in this game
--   MyParty.Asked(id)        ...they were, a moment ago
--   MyParty.Do(what, id)     "leave", "join" (to where its leader is), "open"
--                            (before Roblox's own invite), "kick", "lead"
--   MyParty.Invites()        the ones to you: { { from, name, n, x, till } }
--   MyParty.Accept(from)     ...and MyParty.Refuse(from)
--   MyParty.Changed          a BindableEvent
--   MyParty.Came             a BindableEvent: "invite" and the invite; "news", who,
--                            what of them, their id

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Party = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Party"))

local MyParty = {}
MyParty.Changed = Instance.new("BindableEvent")
MyParty.Came = Instance.new("BindableEvent")

local plr = Players.LocalPlayer
local SAID = 45            -- seconds "INVITED" stands beside one
local SETTLE = 12          -- seconds, on coming to a server, in which being in one is no news

local hub, on, now = nil, false, nil
local invites, asked = {}, {}
local quiet = os.clock() + SETTLE

local function changed() MyParty.Changed:Fire() end

function MyParty.On() return on end
function MyParty.Now() return now end

function MyParty.Member(id)
	for _, one in ipairs(now and now.m or {}) do if one.id == id then return one end end
	return nil
end
function MyParty.Has(id) return MyParty.Member(id) ~= nil end
function MyParty.Leads() return now == nil or now.lead == plr.UserId end
function MyParty.Full() return now ~= nil and #now.m >= now.x end

function MyParty.Elsewhere()
	if MyParty.Leads() or Players:GetPlayerByUserId(now.lead) then return nil end
	local lead = MyParty.Member(now.lead)
	return lead and not lead.away and lead.w or nil
end

function MyParty.Do(what, id)
	if hub then hub:FireServer("party", what, id) end
end

function MyParty.Ask(id)
	asked[id] = os.clock()
	MyParty.Do("invite", id)
	changed()
end
function MyParty.Asked(id) return asked[id] ~= nil and os.clock() - asked[id] < SAID and not MyParty.Has(id) end

function MyParty.Invites()
	local list, t = {}, os.clock()
	for from, one in pairs(invites) do
		if one.till <= t then invites[from] = nil else table.insert(list, one) end
	end
	table.sort(list, function(a, b) return a.till > b.till end)
	return list
end

function MyParty.Accept(from)
	if not invites[from] then return false end
	invites[from] = nil
	quiet = 0
	MyParty.Do("accept", from)
	changed()
	return true
end

function MyParty.Refuse(from)
	if not invites[from] then return end
	invites[from] = nil
	MyParty.Do("refuse", from)
	changed()
end

-- What is new, said (nothing of what was so already on coming here).
local WORDS = { ["in"] = "joined your party", out = "left your party", lead = "leads your party now" }
local function news(was, is)
	for _, n in ipairs(Party.News(was, is, plr.UserId)) do
		local what, name, id = n[1], n[2], n[3]
		if what == "joined" then
			MyParty.Came:Fire("news", "YOUR PARTY", ("You are in a party of %d"):format(name), is.lead)
		elseif what == "over" then
			MyParty.Came:Fire("news", "YOUR PARTY", "You are not in a party any more", nil)
		elseif id == plr.UserId then
			MyParty.Came:Fire("news", "YOUR PARTY", "You lead it now", id)
		else
			MyParty.Came:Fire("news", name, WORDS[what], id)
		end
	end
end

local OPS = {}

function OPS.state(t)
	if type(t) == "table" then on = t.parties == true end
end

function OPS.party(p)
	local was = now
	now = type(p) == "table" and type(p.m) == "table" and p or nil
	if now then
		for _, one in ipairs(now.m) do asked[one.id], invites[one.id] = nil, nil end
	end
	if os.clock() >= quiet then news(was, now) end
end

function OPS.partyinvite(one)
	if type(one) ~= "table" or type(one.from) ~= "number" then return end
	local mine = { from = one.from, name = tostring(one.name), n = tonumber(one.n) or 1, x = tonumber(one.x) or 1, party = true, till = os.clock() + (tonumber(one.left) or 60) }
	invites[one.from] = mine
	MyParty.Came:Fire("invite", mine)
end

-- (What the server said of one of yours: Player/MyFriends tells of it.)
function OPS.invited(id, sent)
	if type(id) == "number" and not sent then asked[id] = nil end
end

function OPS.going(text)
	if text ~= nil then invites = {} end
end

function MyParty.Start()
	task.spawn(function()
		hub = ReplicatedStorage:WaitForChild("GlacierRemotes"):WaitForChild("GlacierHub", 30)
		if not hub then return end
		hub.OnClientEvent:Connect(function(op, a, b)
			if not OPS[op] then return end
			OPS[op](a, b)
			changed()
		end)
		-- (Asked for by the main menu too; whichever is first.)
		hub:FireServer("state")
	end)
end

return MyParty
