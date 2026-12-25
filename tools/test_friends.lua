-- tools/test_friends.lua: friends, as rules (GlacierModules/Friends): who a bot
-- may be, and the friends list. Run by tools/check_place.py.
--   lua5.1 tools/test_friends.lua <repo root>
local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
local F = dofile(root .. "/src/ReplicatedStorage/GlacierModules/Friends.luau")

-- Ids, as a client may say them.
local ids = F.Ids({ 5, 5, -1, 0, 1.5, "7", 0 / 0, 2 ^ 60, 9 })
check(#ids == 2 and ids[1] == 5 and ids[2] == 9, "whole ones above 0, once each")
check(#F.Ids(nil) == 0 and #F.Ids("x") == 0, "not a list")
local many = {} for i = 1, 500 do many[i] = i end
check(#F.Ids(many) == F.MOST and #F.Ids(many, 25) == 25, "no more than so many")

-- Who a bot may be.
local a = { friends = { { id = 1, name = "Ann" }, { id = 2, name = "Bo" }, { id = 3, name = "Cy" } }, online = { [2] = true } }
local b = { friends = { { id = 4, name = "Di" }, { id = 1, name = "Ann" } }, online = {} }
local got = {}
for i = 0, 99 do
	local r = i / 100
	local f = F.Offline({ a, b }, { [4] = true }, {}, function() r = (r * 7.13 + 0.37) % 1 return r end)
	got[f and f.id or "none"] = (got[f and f.id or "none"] or 0) + 1
end
check(got[1] and got[3] and not got[2] and not got[4] and not got.none, "offline, and not in this server")
check(F.Offline({ a, b }, {}, { [1] = true, Cy = true, [4] = true }, math.random) == nil, "nobody left: nobody")
check(F.Offline({}, {}, {}, math.random) == nil and F.Offline({ { friends = {} } }, {}, {}, math.random) == nil, "no friends at all")
-- One player's friend is another's who is online, by their word.
check(F.Offline({ { friends = { { id = 2, name = "Bo" } }, online = {} }, a }, {}, { [1] = true, [3] = true }, math.random) == nil, "online for anybody is online")
check(F.Offline({ a }, {}, {}, function() return 0.9999999 end) and F.Offline({ a }, {}, {}, function() return 1 end), "a roll at the end")
-- Each player's as likely, however many friends they have.
local big = { friends = {}, online = {} } for i = 100, 299 do table.insert(big.friends, { id = i, name = "n" .. i }) end
local small, mine = { friends = { { id = 7, name = "Solo" } }, online = {} }, 0
math.randomseed(4)
for _ = 1, 4000 do if F.Offline({ big, small }, {}, {}, math.random).id == 7 then mine = mine + 1 end end
check(mine > 1800 and mine < 2200, "one player's friends as likely as the next's: " .. mine)

-- The list.
local PLACE = 99
local online = {
	{ VisitorId = 10, UserName = "zed", DisplayName = "Zed", LocationType = 4, PlaceId = 5, LastLocation = "Playing Bee Swarm" },
	{ VisitorId = 11, UserName = "amy", DisplayName = "Amy", LocationType = 2 },
	{ VisitorId = 12, UserName = "max", DisplayName = "Max", LocationType = 4, PlaceId = PLACE },
	{ VisitorId = 13, UserName = "kit", DisplayName = "", LocationType = 4, PlaceId = PLACE },
	{ VisitorId = 14, UserName = "lou", DisplayName = "Lou", LocationType = 4, PlaceId = PLACE },
	{ VisitorId = 15, UserName = "ivy", DisplayName = "Ivy", LocationType = 6, PlaceId = 5 },
}
local all = { { id = 20, name = "bert", user = "bert1" }, { id = 10, name = "Zed", user = "zed" }, { id = 21, name = "Abe", user = "abe" } }
local rows = F.Rows(all, online, { [14] = true }, { [13] = { text = "HARDPOINT  /  FOUNDRY", may = true } }, PLACE)
local order = {} for i, r in ipairs(rows) do order[i] = r.name .. ":" .. r.state end
check(table.concat(order, " ") == "Lou:here kit:match Max:menu Zed:playing Amy:online Ivy:online Abe:offline bert:offline", table.concat(order, " "))
check(rows[2].words == "HARDPOINT  /  FOUNDRY" and rows[4].words == "PLAYING BEE SWARM" and rows[3].words == "AT THE MAIN MENU", "what each is doing")
local count, inGame = F.Count(rows)
check(count == 6 and inGame == 3, "how many online, and in this game")
check(#F.Rows(all, online, {}, {}, PLACE, false) == 6, "only those online")
check(#F.Rows(nil, {}, nil, nil, PLACE) == 0, "nobody")
check(F.Words("playing", { LocationType = 4 }) == "PLAYING SOMETHING ELSE", "where, unsaid")

-- An invite.
check(F.InvitedBy(F.Invite(3987654321)) == 3987654321, "who asked, there and back")
check(F.InvitedBy("with:0") == nil and F.InvitedBy("with:12;x") == nil and F.InvitedBy(nil) == nil and F.InvitedBy("other") == nil, "anything else is nobody")
print(("friends: %d checks, %d failed"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
