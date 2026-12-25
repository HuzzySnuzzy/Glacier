-- ModuleScript: ReplicatedStorage/GlacierModules/Cards
--
-- CARDS, AS RULES: what a player has of them, how one is drawn, what one
-- costs, and the order they are pulled in a game. The cards, the odds and
-- the prices are GlacierModules.CardSettings; CardServer keeps each player's
-- in their own save; docs/CARDS.md has it all. WHICH FIVE they go in with is
-- in their class (GlacierModules.Loadouts: a Zombies class's `cards`).
--
-- THREE SORTS, by what a rarity says of itself (CardSettings.rarities):
--   endless  everyone has them and they never run out: none are drawn, won,
--            chosen or melted (commons)
--   earned   one is theirs for good, however often it is pulled, and comes
--            only by what it is `from`: an easter egg, a mission, or the
--            developers (Exotics)
--   neither  counted, and one is gone each time it is pulled (the rest)
--
-- A PLAYER'S (plain data, saved as it is):
--   have     { [id] = how many } (an earned one: 1; an endless one is not in it)
--   essence  what distilling costs
--   dry      cards distilled since one of `distil.sure` or better
--   count    { distilled, burnt, won, chosen, melted }
--   new      { [id] = true }: come by and not looked at yet
--   missions { [id] = how far they are }
--
-- Plain Lua (tools/test_cards.lua).

local Cards = {}

local S = nil              -- the settings
local byId, order, rank, rarityOf = {}, {}, {}, {}

local function whole(n) return math.max(math.floor(tonumber(n) or 0), 0) end

-- The settings, once (CardSettings; a test's own).
function Cards.Use(settings)
	S = settings
	byId, order, rank, rarityOf = {}, {}, {}, {}
	for i, r in ipairs(S.rarities) do
		rank[r.id], rarityOf[r.id] = i, r
	end
	for i, c in ipairs(S.cards) do
		if rank[c.rarity] and not byId[c.id] then
			byId[c.id] = c
			c.index = i        -- its place on the picture sheets (CardImages)
			table.insert(order, c.id)
		end
	end
	return Cards
end

function Cards.Settings() return S end
function Cards.Get(id) return type(id) == "string" and byId[id] or nil end
function Cards.All() return order end                     -- ids, commonest first
function Cards.Rarity(id) return rarityOf[id] or (byId[id] and rarityOf[byId[id].rarity]) or nil end
function Cards.Rank(id) return rank[id] or (byId[id] and rank[byId[id].rarity]) or 0 end
function Cards.Endless(id) local r = Cards.Rarity(id) return r ~= nil and r.endless == true end
function Cards.Earned(id) local r = Cards.Rarity(id) return r ~= nil and r.earned == true end
-- One that is counted, drawn and used up.
local function counted(id) return byId[id] ~= nil and not Cards.Endless(id) and not Cards.Earned(id) end
Cards.Counted = counted

-- By a name as someone types it: "dead of winter", "DeadOfWinter".
function Cards.Find(name)
	local want = string.lower((string.gsub(tostring(name or ""), "[^%w]", "")))
	for _, id in ipairs(order) do
		if string.lower(id) == want or string.lower((string.gsub(byId[id].name, "[^%w]", ""))) == want then return id end
	end
	return nil
end

--=====================================================================
-- WHAT A PLAYER HAS
--=====================================================================

-- A save as it was read, put right: cards there no longer are dropped,
-- numbers made whole. A new one gets what everyone starts with.
function Cards.Clean(state)
	state = type(state) == "table" and state or {}
	local first = state.have == nil
	local have = {}
	for id, n in pairs(type(state.have) == "table" and state.have or (first and S.start) or {}) do
		if byId[id] and whole(n) > 0 and not Cards.Endless(id) then have[id] = Cards.Earned(id) and 1 or math.min(whole(n), S.most) end
	end
	state.have = have
	state.essence = whole(first and S.startEssence or state.essence)
	state.dry = whole(state.dry)
	local new, count = {}, {}
	for id in pairs(type(state.new) == "table" and state.new or {}) do if have[id] then new[id] = true end end
	for key, n in pairs(type(state.count) == "table" and state.count or {}) do count[key] = whole(n) end
	local missions = {}
	for _, one in ipairs(S.missions or {}) do
		local n = whole(type(state.missions) == "table" and state.missions[one.id])
		if n > 0 then missions[one.id] = math.min(n, whole(one.n)) end
	end
	state.new, state.count, state.missions = new, count, missions
	return state
end

-- How many of it: no end to an endless one (math.huge).
function Cards.Has(state, id)
	if Cards.Endless(id) then return math.huge end
	return state and state.have[id] or 0
end

-- How many different cards they have, and how many there are.
function Cards.Found(state)
	local n = 0
	for _, id in ipairs(order) do if Cards.Has(state, id) > 0 then n = n + 1 end end
	return n, #order
end

local function tally(state, key, n) state.count[key] = whole(state.count[key]) + (n or 1) end

-- One more of a card (no more than `most`; one is all there is of an earned
-- one). True when it is their first.
function Cards.Add(state, id)
	if not byId[id] or Cards.Endless(id) then return false end
	local had = Cards.Has(state, id)
	if Cards.Earned(id) and had > 0 then return false end
	state.have[id] = math.min(had + 1, S.most)
	state.new[id] = true
	return had == 0
end

-- One fewer. False when there is none. (Only of what is counted.)
function Cards.Take(state, id)
	local had = Cards.Has(state, id)
	if had < 1 or not counted(id) then return false end
	state.have[id] = had > 1 and had - 1 or nil
	if had == 1 then state.new[id] = nil end
	return true
end

-- One pulled: gone, if it is one that runs out.
function Cards.Burn(state, id)
	if not byId[id] or Cards.Has(state, id) < 1 then return false end
	if counted(id) then Cards.Take(state, id) end
	tally(state, "burnt")
	return true
end

--=====================================================================
-- THE DRAW
--=====================================================================

-- { { id, name, share }, ... }: what each rarity's share of the draws is,
-- 0 to 1, as it is shown to whoever is about to distil one: only those that
-- are drawn at all. `least`: only that rarity and better, each as likely
-- against the others as ever.
function Cards.Odds(least)
	local sum, out = 0, {}
	for i = rank[least] or 1, #S.rarities do
		local r = S.rarities[i]
		local odds = (r.endless or r.earned) and 0 or math.max(tonumber(r.odds) or 0, 0)
		if odds > 0 then
			sum = sum + odds
			table.insert(out, { id = r.id, name = r.name, share = odds })
		end
	end
	for _, o in ipairs(out) do o.share = o.share / sum end
	return out
end

-- One card, by the odds: its rarity, then any card of that rarity, each as
-- likely. `roll()` gives a number from 0 up to 1.
function Cards.Draw(roll, least)
	local at, pick = roll(), nil
	for _, o in ipairs(Cards.Odds(least)) do
		pick = pick or (o.share > 0 and o.id or nil)
		if at < o.share then pick = o.id break end
		at = at - o.share
	end
	local list = {}
	for _, id in ipairs(order) do if byId[id].rarity == pick then table.insert(list, id) end end
	return list[math.min(math.floor(roll() * #list) + 1, #list)]
end

-- How many more to go, at most, before one is sure to be `sure.rarity` or
-- better (1: the next).
function Cards.SureIn(state)
	local sure = S.distil.sure
	return math.max(whole(sure.within) - state.dry, 1), sure.rarity
end

function Cards.Distil(state, roll)
	local cost = whole(S.distil.cost)
	if state.essence < cost then return nil, ("you need %d Essence"):format(cost) end
	state.essence = state.essence - cost
	local left, rarity = Cards.SureIn(state)
	local id = Cards.Draw(roll, left <= 1 and rarity or nil)
	state.dry = Cards.Rank(id) >= rank[rarity] and 0 or state.dry + 1
	local first = Cards.Add(state, id)
	tally(state, "distilled")
	return id, first
end

-- The one you want, for its rarity's price.
function Cards.Choose(state, id)
	local r = Cards.Rarity(id)
	if not byId[id] then return false, "there is no such card" end
	if Cards.Endless(id) then return false, "it is yours already, and never runs out" end
	if Cards.Earned(id) then return false, "it has to be earned" end
	if Cards.Has(state, id) >= S.most then return false, "you have all of those you can hold" end
	if state.essence < r.price then return false, ("you need %d Essence"):format(r.price) end
	state.essence = state.essence - r.price
	Cards.Add(state, id)
	tally(state, "chosen")
	return true
end

-- One back into Essence. (Never gives back what one costs, so there is
-- nothing in going round and round.)
function Cards.Melt(state, id)
	if byId[id] and not counted(id) then return false, "that one does not melt" end
	if not byId[id] or not Cards.Take(state, id) then return false, "you have none of those" end
	local got = whole(Cards.Rarity(id).melt)
	state.essence = state.essence + got
	tally(state, "melted")
	return true, got
end

--=====================================================================
-- FOR PLAYING
--=====================================================================

-- What a game that lasted `rounds` gives: how many cards, and the rarity one
-- of them is at least. `share`: a custom game's (Hub.Pay), a part of the
-- cards, always one if there was one to have -- but no promise of a rarity.
function Cards.Award(rounds, share)
	rounds, share = whole(rounds), tonumber(share) or 1
	local got = nil
	for _, a in ipairs(S.awards) do
		if rounds >= a.rounds then got = a end
	end
	if not got or share <= 0 then return 0, nil end
	if share >= 1 then return got.cards, got.least end
	return math.max(math.floor(got.cards * share), 1), nil
end

-- That many, drawn and theirs. { id, ... }, the best last.
function Cards.Win(state, roll, n, least)
	local out = {}
	for i = 1, whole(n) do
		local id = Cards.Draw(roll, i == 1 and least or nil)
		Cards.Add(state, id)
		table.insert(out, id)
	end
	tally(state, "won", #out)
	table.sort(out, function(a, b)
		if Cards.Rank(a) ~= Cards.Rank(b) then return Cards.Rank(a) < Cards.Rank(b) end
		return a < b
	end)
	return out
end

-- Essence for something a mode pays for (settings.essence), whole.
function Cards.Pay(state, what, share)
	local n = whole((tonumber(S.essence[what]) or 0) * (tonumber(share) or 1) + 0.5)
	if n > 0 then state.essence = state.essence + n end
	return n
end

--=====================================================================
-- MISSIONS
--=====================================================================
-- CardSettings.missions: { id, card, text, what, n, best }: doing `what` n
-- times over -- or, `best`, reaching n at it once -- earns the card.

-- They have done `what`, `n` of it (1). Every mission of that sort moves on;
-- the cards now earned are theirs: { id, ... }.
function Cards.Did(state, what, n)
	n = whole(n or 1)
	local won = {}
	for _, one in ipairs(S.missions or {}) do
		if one.what == what and n > 0 and Cards.Has(state, one.card) < 1 then
			local at = whole(state.missions[one.id])
			at = one.best and math.max(at, n) or at + n
			state.missions[one.id] = math.min(at, whole(one.n))
			if at >= whole(one.n) and Cards.Add(state, one.card) then table.insert(won, one.card) end
		end
	end
	return won
end

-- What earns a card: its mission and how far they are, or nil for one that is
-- given (`from` says by whom).
function Cards.Mission(state, id)
	for _, one in ipairs(S.missions or {}) do
		if one.card == id then return one, Cards.Has(state, id) > 0 and whole(one.n) or whole(state.missions[one.id]) end
	end
	return nil
end

--=====================================================================
-- THE DECK
--=====================================================================

-- `list` as a deck of theirs: cards they have, each once, no more than fit.
function Cards.DeckOf(state, list)
	local out, seen = {}, {}
	for _, id in ipairs(type(list) == "table" and list or {}) do
		if #out < S.deck and byId[id] and not seen[id] and Cards.Has(state, id) > 0 then
			seen[id] = true
			table.insert(out, id)
		end
	end
	return out
end

-- `list` with a card in it, or out of it: the new list and whether it is in,
-- or nil and why: it is full, or not theirs.
function Cards.Toggle(state, list, id)
	local out, was = {}, false
	for _, have in ipairs(type(list) == "table" and list or {}) do
		if have == id then was = true else table.insert(out, have) end
	end
	if was then return out, false end
	if Cards.Has(state, id) < 1 then return nil, "you have none of those" end
	-- (One they have run out of makes way.)
	if #out >= S.deck then out = Cards.DeckOf(state, out) end
	if #out >= S.deck then return nil, ("this class has its %d cards"):format(S.deck) end
	table.insert(out, id)
	return out, true
end

-- The top one to the bottom. (With one card, or none, as it was.)
function Cards.Turn(hand)
	if #hand > 1 then table.insert(hand, table.remove(hand, 1)) end
	return hand[1]
end

-- IN A GAME the deck is held in the hand, first to be pulled first. The top
-- one pulled and burnt: it goes to the bottom, or -- the last of them -- out
-- of the hand. Its id, or nil.
function Cards.Pull(state, hand)
	local id = hand[1]
	if not id or not Cards.Burn(state, id) then
		if id then table.remove(hand, 1) end
		return nil
	end
	table.remove(hand, 1)
	if Cards.Has(state, id) > 0 then table.insert(hand, id) end
	return id
end

return Cards
