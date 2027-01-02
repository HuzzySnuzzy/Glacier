-- tools/test_cards.lua: the cards' rules (GlacierModules.Cards) outside
-- Roblox, on the game's own cards, odds and prices. Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_cards.lua <repo root>

local root = arg[1] or "."
local packAt = dofile((arg[1] or ".") .. "/tools/pack_there.lua")
local at = root .. "/src/ReplicatedStorage/GlacierModules/"
local Cards = dofile(at .. "Cards.luau")
local S = dofile(at .. "CardSettings.luau")
Cards.Use(S)

local fails, checks = 0, 0
local function check(cond, what)
	checks = checks + 1
	if not cond then fails = fails + 1 print("FAIL: " .. what) end
end
local function read(p) local f = io.open(p) if not f then return nil end local t = f:read("*a") f:close() return t end
math.randomseed(20260)
local roll = math.random

-- ---- the cards ----
check(#Cards.All() == #S.cards and #S.cards >= 20, "twenty cards at least, each with a rarity there is: " .. #Cards.All())
local names, perRarity = {}, {}
for _, c in ipairs(S.cards) do
	check(not names[c.name:lower()], c.name .. " is one card")
	names[c.name:lower()] = true
	perRarity[c.rarity] = (perRarity[c.rarity] or 0) + 1
	check(#c.text > 8 and #c.text <= 80 and c.text:sub(-1) == ".", c.name .. " says what it does, shortly")
	check(#c.name <= 16, c.name .. " fits its plate")
end
for i, r in ipairs(S.rarities) do
	check((perRarity[r.id] or 0) > 0, "there are " .. r.name .. " cards")
	if r.endless or r.earned then
		check(not r.odds and not r.price and not r.melt, r.name .. ": not drawn, chosen or melted")
	else
		check(r.melt < r.price, r.name .. ": melting one gives less than it costs")
	end
	local p = S.rarities[i - 1]
	if r.odds and p and p.odds then
		check(r.odds < p.odds and r.price > p.price and r.melt > p.melt, r.name .. " is rarer and dearer than " .. p.name)
	end
end
check(Cards.Find("dead of winter") == "DeadOfWinter" and Cards.Find("THEWORKS") == "TheWorks" and Cards.Find("x") == nil, "found by name")

-- ---- never for money, nothing in going round ----
check(S.paid == false, "nothing about them is paid for")
local sum = 0
for _, r in ipairs(S.rarities) do sum = sum + (r.odds or 0) end
check(sum == 100, "the odds are out of a hundred: " .. sum)
local back = 0
for _, o in ipairs(Cards.Odds()) do back = back + o.share * Cards.Rarity(o.id).melt end
local sureBack = 0
for _, o in ipairs(Cards.Odds(S.distil.sure.rarity)) do sureBack = sureBack + o.share * Cards.Rarity(o.id).melt end
local mean = (back * (S.distil.sure.within - 1) + sureBack) / S.distil.sure.within
check(mean < S.distil.cost * 0.8, ("distil and melt, over and over, always loses: %.1f back of %d"):format(mean, S.distil.cost))

-- ---- a new player ----
local p = Cards.Clean({})
check(p.essence == S.startEssence and Cards.Has(p, "SlickMags") == 2, "a new player has a few cards and some Essence")
check(Cards.Has(p, "LooseChange") == math.huge and p.have.LooseChange == nil, "and every common, for ever, not in the save")
check(Cards.Has(p, "Haymaker") == 0, "but no Exotic")
for id in pairs(S.start) do check(Cards.Counted(id), id .. " is one that is counted") end
check(p.essence >= S.distil.cost, "enough to distil one")
local again = Cards.Clean(p)
check(again == p and p.essence == S.startEssence, "read again, nothing is given twice")
for id in pairs(p.have) do p.have[id] = nil end
Cards.Clean(p)
check(next(p.have) == nil and Cards.Found(p) == perRarity.common, "all used up is not a new player")
local odd = Cards.Clean({ have = { Haggle = 2.7, Nothing = 3, Payday = -1, Whiteout = 500, Tailwind = 4, Helium = 3 }, essence = "12", dry = -4, missions = { melee = 1e9, nothing = 3, revive = "4" } })
check(odd.have.Haggle == 2 and odd.have.Nothing == nil and odd.have.Payday == nil and odd.have.Whiteout == S.most, "a save is put right")
check(odd.have.Tailwind == nil and odd.have.Helium == 1 and odd.essence == 12 and odd.dry == 0, "commons are not counted, and one Exotic is all there is")
check(odd.missions.melee == 250 and odd.missions.nothing == nil and odd.missions.revive == 4, "its missions too")
local five = Cards.DeckOf(odd, { "Tailwind", "Tailwind", "Nothing", "Payday", "Haggle", "Helium", "LooseChange", "ThickCoat", "BoardedIn" })
check(table.concat(five, " ") == "Tailwind Haggle Helium LooseChange ThickCoat", "the five to go in with: one of each, only what they have: " .. table.concat(five, " "))

-- ---- distilling: the odds are what they say, the sure one sure ----
local d = Cards.Clean({})
local got, longest, dry, n = {}, 0, 0, 60000
local sureRank = Cards.Rank(S.distil.sure.rarity)
for _ = 1, n do
	d.essence = S.distil.cost
	local left = Cards.SureIn(d)
	local id = Cards.Distil(d, roll)
	got[Cards.Rarity(id).id] = (got[Cards.Rarity(id).id] or 0) + 1
	if Cards.Rank(id) >= sureRank then dry = 0 else dry = dry + 1 end
	check(left > 1 or Cards.Rank(id) >= sureRank, "the sure one is")
	longest = math.max(longest, dry)
end
check(longest == S.distil.sure.within - 1, "never longer without one than it says: " .. longest)
check(got.common == nil and got.exotic == nil, "never a common or an Exotic")
check(got.uncommon / n > 0.5 and got.uncommon / n <= 0.565, ("uncommon a little over half: %.3f"):format(got.uncommon / n))
check(got.legendary / n >= 0.038 and got.legendary / n < 0.07, ("legendary four in a hundred at least: %.4f"):format(got.legendary / n))
local plain, cardsSeen = {}, {}
for _ = 1, n do
	local id = Cards.Draw(roll)
	plain[Cards.Get(id).rarity] = (plain[Cards.Get(id).rarity] or 0) + 1
	cardsSeen[id] = (cardsSeen[id] or 0) + 1
end
for _, r in ipairs(S.rarities) do
	local share = (plain[r.id] or 0) / n
	check(math.abs(share - (r.odds or 0) / 100) < 0.01, ("%s comes as often as it says: %.3f"):format(r.name, share))
end
for _, id in ipairs(Cards.All()) do
	local want = (Cards.Rarity(id).odds or 0) / 100 / perRarity[Cards.Get(id).rarity]
	check(math.abs((cardsSeen[id] or 0) / n - want) < want * 0.25 + 0.001, id .. " as often as the others of its rarity")
end
check(Cards.Draw(function() return 0 end) and Cards.Draw(function() return 0.9999999 end), "the ends of the roll are cards")
check(Cards.Rarity(Cards.Draw(function() return 0.9999999 end)).id == "legendary", "the top of it is legendary")
d.essence = S.distil.cost - 1
local no, why = Cards.Distil(d, roll)
check(no == nil and why:find(tostring(S.distil.cost)) and d.essence == S.distil.cost - 1, "not without the Essence")

-- ---- choosing and melting ----
local c = Cards.Clean({})
c.essence = 1800
check(Cards.Choose(c, "TheWorks") and Cards.Has(c, "TheWorks") == 1 and c.essence == 0, "the very card, for its price")
check(not Cards.Choose(c, "TheWorks") and not Cards.Choose(c, "Nothing"), "not for nothing, nor one there is not")
check(c.new.TheWorks, "it is marked new")
local ok, essence = Cards.Melt(c, "TheWorks")
check(ok and essence == 300 and c.essence == 300 and Cards.Has(c, "TheWorks") == 0, "melted: some of it back")
c.essence = 5000
check(not Cards.Choose(c, "Tailwind") and not Cards.Choose(c, "Helium") and c.essence == 5000, "no common or Exotic is chosen")
Cards.Add(c, "Helium")
check(not Cards.Melt(c, "Tailwind") and not Cards.Melt(c, "Helium") and Cards.Has(c, "Helium") == 1, "nor melted")
check(not Cards.Add(c, "Helium") and not Cards.Add(c, "Tailwind"), "nor had twice")
c.essence = 300
check(not Cards.Melt(c, "TheWorks"), "none left to melt")

-- ---- for playing ----
check(Cards.Award(4) == 0 and Cards.Award(5) == 1, "five rounds is the first card")
local before = 0
for r = 0, 60 do
	local cards = Cards.Award(r)
	check(cards >= before, "never fewer for lasting longer")
	before = cards
end
local cards, least = Cards.Award(100)
check(cards == 5 and least == "epic", "a long one: five, one epic or better")
cards, least = Cards.Award(30, 0.5)
check(cards == 2 and least == nil, "half in a custom game, and nothing promised")
check(Cards.Award(5, 0.5) == 1 and Cards.Award(5, 0) == 0, "one is still one; none where nothing is paid")
for _ = 1, 300 do
	local w = Cards.Clean({})
	local list = Cards.Win(w, roll, 5, "epic")
	check(#list == 5 and Cards.Rank(list[5]) >= Cards.Rank("epic") and w.count.won == 5, "five won, the best last, one as promised")
end
check(Cards.Pay(c, "match") == 30 and Cards.Pay(c, "win", 0.5) == 8 and Cards.Pay(c, "kill") == 0 and c.essence == 338, "Essence for a match, half in a custom game, none for a kill")

-- ---- a class's five, and a game ----
local g = Cards.Clean({})
local deck = { "Haggle", "LooseChange", "SlickMags", "Whiteout", "ThickCoat" }
check(not Cards.Toggle(g, deck, "Payday"), "not one you have not got")
Cards.Add(g, "Payday")
local full, whyFull = Cards.Toggle(g, deck, "Payday")
check(not full and whyFull:find("5 cards"), "a full class takes no more")
local fewer, isIn = Cards.Toggle(g, deck, "LooseChange")
check(#fewer == 4 and isIn == false and #deck == 5, "one out, and the list as it was left alone")
deck, isIn = Cards.Toggle(g, fewer, "Payday")
check(isIn and deck[5] == "Payday", "and another in, last")
local gone = Cards.Toggle(g, { "TheWorks", "Haggle", "SlickMags", "Whiteout", "ThickCoat" }, "Payday")
check(#gone == 5 and gone[1] == "Haggle" and gone[5] == "Payday", "one they have run out of makes way")
deck = { "Haggle", "SlickMags", "ThickCoat" }
Cards.Add(g, "Helium")
table.insert(deck, "Helium")
check(#Cards.DeckOf(g, deck) == 4, "a class's, all there")
local before = Cards.Has(g, "SlickMags")
check(Cards.Pull(g, "SlickMags") and Cards.Has(g, "SlickMags") == before - 1, "in a hand: one fewer")
for _ = 1, 40 do check(Cards.Pull(g, "ThickCoat") and Cards.Pull(g, "Helium"), "a common and an Exotic stay, however often") end
check(g.have.Helium == 1 and Cards.Pull(g, "Haggle") and g.have.Haggle == nil, "the last of one is gone")
check(not Cards.Pull(g, "Haggle") and not Cards.Pull(g, "Nothing") and not Cards.Pull(g, nil), "and there is no more of it")
check(#Cards.DeckOf(g, deck) == 3 and (g.count.burnt or 0) == 0, "nor in what is drawn from; none burnt yet")
Cards.Burnt(g)
check(g.count.burnt == 1, "burnt, and counted")

-- ---- missions ----
local paid, mine = {}, Cards.Clean({})
for _, one in ipairs(S.missions) do
	check(Cards.Earned(one.card) and not paid[one.card] and one.n >= 1 and one.text:sub(-1) == ".", one.id .. " earns an Exotic of its own")
	paid[one.card] = true
end
for _, one in ipairs(S.cards) do
	if one.rarity == "exotic" then check(paid[one.id] or type(one.from) == "string", one.name .. " says where it comes from") end
end
check(#Cards.Did(mine, "melee", 249) == 0 and mine.missions.melee == 249, "nearly")
check(Cards.Did(mine, "melee")[1] == "Haymaker" and Cards.Has(mine, "Haymaker") == 1 and mine.new.Haymaker, "and there it is")
check(#Cards.Did(mine, "melee", 400) == 0, "once")
check(#Cards.Did(mine, "round", 24) == 0 and #Cards.Did(mine, "round", 3) == 0 and mine.missions.round == 24, "the best round, not all of them together")
check(Cards.Did(mine, "round", 26)[1] == "PartyPopper", "reached")
local one, how = Cards.Mission(mine, "Porcelain")
check(one.n == 1000 and how == 0 and Cards.Mission(mine, "Helium") == nil, "how far, for the menu")

-- ---- every class starts with five commons ----
local Loadouts = dofile(at .. "Loadouts.luau")
for i, d in ipairs(Loadouts.DefaultsFor("zombies")) do
	local class = Loadouts.CleanOne(nil, i, "zombies")
	check(#d.cards == S.deck and #class.cards == S.deck, d.name .. " comes with five")
	for _, id in ipairs(d.cards) do check(Cards.Endless(id), id .. " is one everyone has") end
end
check(#Loadouts.CleanOne({ cards = {} }, 1, "zombies").cards == 0, "none on purpose stays none")
check(#Loadouts.CleanOne({ cards = { "A", "A", 4, "B", "C", "D", "E", "F" } }, 1, "zombies").cards == 5, "no more than five, each once")
check(Loadouts.CleanOne({ cards = { "A" } }, 1, "mp").cards == nil, "a multiplayer class has none")

-- ---- every card does something: the mode has each ----
local effects = packAt("Zombies") and read(root .. "/" .. packAt("Zombies") .. "/Gamemodes/Zombies/Cards.luau")
if effects then
	for _, id in ipairs(Cards.All()) do check(effects:find("DO%." .. id .. " = ") ~= nil, "Zombies has an effect for " .. id) end
end

print(("cards: %d checks, %d failures; %.1f Essence back of %d a time"):format(checks, fails, mean, S.distil.cost))
