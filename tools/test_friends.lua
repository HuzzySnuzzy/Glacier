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
check(rows[2].words == "HARDPOINT  /  FOUNDRY" and rows[4].words == "PLAYING BEE SWARM" and rows[3].words == "IN THIS GAME", "what each is doing")
-- What the server knows goes before what Roblox says: at the menu, though Roblox has them offline.
local late = F.Rows(all, {}, {}, { [21] = { menu = true }, [20] = { text = "ZOMBIES  /  DEPOT", may = true } }, PLACE)
check(late[1].id == 20 and late[1].state == "match" and late[2].id == 21 and late[2].state == "menu" and late[2].words == "AT THE MAIN MENU" and late[3].state == "offline", "seen here, whatever Roblox says")

-- Whom to ask the server about.
local function asks(...) local ids, turn = F.Ask(...) return table.concat(ids, " "), turn end
local got1, turn1 = asks(all, online, { [15] = {} }, PLACE, 1, 25)
check(got1 == "15 12 13 14 11 10 20 21", "seen, in this place, no place said, elsewhere, the rest: " .. got1)
local lots = {} for i = 1, 60 do lots[i] = { id = 100 + i } end
local a1, t1 = asks(lots, online, {}, PLACE, 1, 10)
local a2, t2 = asks(lots, online, {}, PLACE, t1, 10)
check(a1 == "12 13 14 11 10 15 101 102 103 104" and a2 == "12 13 14 11 10 15 105 106 107 108" and t2 == 9, "a few more of the rest each time: " .. a1 .. " / " .. a2)
local _, t3 = asks(lots, {}, {}, PLACE, 58, 10)
check(t3 == 8, "round again: " .. tostring(t3))
check(asks(nil, nil, nil, PLACE, nil, 5) == "" and asks({}, online, {}, PLACE, 4, 2) == "12 13", "nobody; no more than there is room for")
local short = asks({ { id = 1 }, { id = 2 } }, {}, {}, PLACE, 2, 25)
check(short == "2 1", "each once: " .. short)
local count, inGame = F.Count(rows)
check(count == 6 and inGame == 3, "how many online, and in this game")
check(#F.Rows(all, online, {}, {}, PLACE, false) == 6, "only those online")
check(#F.Rows(nil, {}, nil, nil, PLACE) == 0, "nobody")
check(F.Words("playing", { LocationType = 4 }) == "PLAYING SOMETHING ELSE", "where, unsaid")

-- An invite.
check(F.InvitedBy(F.Invite(3987654321)) == 3987654321, "who asked, there and back")
local by, pass = F.InvitedBy(F.Invite(12, "A1b2C3d4"))
check(by == 12 and pass == "A1b2C3d4" and select(2, F.InvitedBy(F.Invite(12))) == nil, "with the word that opens a closed game, or without")
check(F.InvitedBy("") == nil and F.InvitedBy("with:12:a;b") == nil, "nor a broken one")
check(F.InvitedBy("with:0") == nil and F.InvitedBy("with:12;x") == nil and F.InvitedBy(nil) == nil and F.InvitedBy("other") == nil, "anything else is nobody")
print(("friends: %d checks, %d failed"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
