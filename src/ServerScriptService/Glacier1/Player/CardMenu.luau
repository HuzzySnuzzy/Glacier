-- ModuleScript: CardMenu (client)
-- THE CARDS (docs/CARDS.md), over whatever menu is up, for a mouse, keys, a
-- pad or a finger.
--
-- The five of the class you go into Zombies with across the top (Player/
-- ClassMenu, which changes any class's), any of which a card machine may give
-- you, and under them every card there is: picking one you have puts it in the class or takes
-- it out; the other button has more about it (choose one for its price, melt
-- one, how an Exotic is earned). DISTIL gives one at random for Essence, every
-- rarity's chance written beside the button before you press it.
--
--   Glacier.OpenCards(theme)   theme.look, as Glacier.OpenClasses'
--   Glacier.CardsOpen()

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules    = ReplicatedStorage:WaitForChild("GlacierModules")
local CardImages = require(Modules:WaitForChild("CardImages"))
local Cards      = require(Modules:WaitForChild("Cards"))
local Career     = require(Modules:WaitForChild("Career"))
local MenuScreen = require(Modules:WaitForChild("MenuScreen"))
local G          = require(ReplicatedStorage:WaitForChild("Glacier"))
local ClassMenu  = require(script.Parent:WaitForChild("ClassMenu"))
local Input      = require(script.Parent:WaitForChild("Input"))
local MyCards    = require(script.Parent:WaitForChild("MyCards"))

local CardMenu = {}

local plr = Players.LocalPlayer
local screen, theme = nil, nil
local OWNER = "GlacierCardMenu"
local GAP, BELOW = 10, 118
local SHAPE = CardImages.W / CardImages.H
local STEADY = 0.35            -- seconds before a page spends: the press that opened it does not
local PRICE, DEAR = Color3.fromRGB(150, 226, 255), Color3.fromRGB(214, 112, 84)

local function upper(s) return string.upper(tostring(s or "")) end
local words = Career.Words

local function essence() return words(MyCards.Get() and MyCards.Get().essence or 0) .. " ESSENCE" end

local drawn = CardImages.Draw

-- The class's five, as they are held: { id, ... }.
local function deckNow() return ClassMenu.Cards() end
local function className() return upper(ClassMenu.Classes("zombies")[ClassMenu.Chosen("zombies")].name) end

-- How many of it, in a word: every common, always; an Exotic, or not.
local function count(id)
	local have = Cards.Has(MyCards.Get(), id)
	return have == math.huge and "ALWAYS" or Cards.Earned(id) and have > 0 and "KEPT" or have > 0 and "x" .. have or " "
end
-- How it is come by, for one that is neither drawn nor chosen.
local function earnedBy(id)
	local job, far = Cards.Mission(MyCards.Get(), id)
	return job and ("%s %s of %s."):format(job.text, words(far), words(job.n)) or Cards.Get(id).from or "It has to be earned."
end

local function lasts(card)
	return card.seconds and ("  Lasts %d seconds."):format(card.seconds) or ""
end

-- What is said of a card under the board.
local function factsOf(id)
	return function()
		local have, card, r = Cards.Has(MyCards.Get(), id), Cards.Get(id), Cards.Rarity(id)
		return { title = upper(card.name), words = card.text .. lasts(card), side = { title = upper(r.name), lines = r.endless and { "Everyone's", "Never runs out" }
			or r.earned and { have > 0 and "Yours for good" or "Has to be earned", have < 1 and earnedBy(id) or nil }
			or { ("You have %d"):format(have), ("One you choose: %s Essence"):format(words(r.price)) } } }
	end
end

local function said(ok, why)
	if not ok then screen:Say(upper(why), true) end
	if screen.showing then screen:Refresh() end
end

local function dress(page, title, subtitle)
	page.title, page.subtitle = title, subtitle
	page.accent, page.backdrop = MenuScreen.Accent(theme and theme.look or "zombies"), "world"
end

-- In the class, or out of it.
local function toggle(id)
	local list, isIn = Cards.Toggle(MyCards.Get(), deckNow(), id)
	if list then
		ClassMenu.SetCards(nil, list)
		screen:Say(("%s is %s %s"):format(upper(Cards.Get(id).name), isIn and "in" or "out of", className()))
	end
	said(list ~= nil, isIn)
end

local pages = {}

local function waiting(page)
	if MyCards.Get() then return false end
	page:Box({ id = "wait", plain = true, x = 0, y = 0, w = 420, h = 46, size = 22, text = "YOUR SAVE IS LOADING", desc = "It is here in a moment.", press = function() end })
	return true
end

--=====================================================================
-- ALL OF THEM
--=====================================================================

pages.cards = function(page)
	dress(page, "CARDS", "FIVE FOR THE CARD MACHINES IN ZOMBIES TO DRAW FROM")
	page.heading, page.below = "<  BACK", BELOW
	if waiting(page) then return end
	local c, size, deck = MyCards.Get(), Cards.Settings().deck, deckNow()

	-- The class's five, and beside them what Essence is for.
	local dh = 196
	local dw = math.floor(dh * SHAPE) + 16
	for n = 1, size do
		local id = Cards.Get(deck[n]) and deck[n] or nil
		local out = id and Cards.Has(c, id) < 1
		page:Box({ id = "deck" .. n, x = (n - 1) * (dw + GAP), y = 0, w = dw, h = dh, group = "deck", head = n == 1 and className() or nil,
			draw = id and drawn(id, out and 0.72 or nil) or nil, glyph = not id and tostring(n) or nil, note = out and "NONE LEFT" or nil,
			desc = id and "Pick it to take it out of this class." or "Room for another: pick one of your cards below.",
			facts = id and factsOf(id) or nil, keys = id and { "take out", "more" } or nil,
			press = function()
				if id then toggle(id) else screen:Focus("first") end
			end,
			alt = id and function() screen:Open("card", { id = id }) end or nil })
	end
	local x = size * (dw + GAP) + 18
	local w = page.w - x
	local cost = Cards.Settings().distil.cost
	page:Box({ id = "distil", plain = true, x = x, y = 0, w = w, h = 58, size = 28, text = "DISTIL A CARD", note = words(cost) .. " ESSENCE", noteSize = 20,
		noteColor = c.essence >= cost and PRICE or DEAR, picked = c.essence >= cost, desc = "One card at random: any that runs out. The chances are on the next page.",
		press = function() screen:Open("distil", {}) end })
	local found, all = Cards.Found(c)
	local lines = {
		{ "FOUND", ("%d OF %d"):format(found, all) }, { "IN THIS CLASS", ("%d OF %d"):format(#Cards.DeckOf(c, deck), size) }, { "BURNT", words(c.count.burnt or 0) },
	}
	for n, l in ipairs(lines) do
		page:Box({ id = "sum" .. n, still = true, plain = true, x = x, y = 66 + (n - 1) * 44, w = w, h = 38, size = 20, text = l[1], note = l[2], noteSize = 20 })
	end

	-- The cards: as many across as there is room for.
	local cw = 128
	local across = math.max(math.floor((page.w + GAP) / (cw + GAP)), 4)
	cw = math.floor((page.w - GAP * (across - 1)) / across)
	local ch = math.floor((cw - 16) / SHAPE) + 42
	local top = dh + 18
	for n, id in ipairs(Cards.All()) do
		local have, r = Cards.Has(c, id), Cards.Rarity(id)
		local inDeck = table.find(deck, id) ~= nil
		page:Box({ id = n == 1 and "first" or "card_" .. id, x = (n - 1) % across * (cw + GAP), y = top + math.floor((n - 1) / across) * (ch + GAP), w = cw, h = ch,
			draw = drawn(id, have < 1 and 0.72 or nil), text = count(id), size = 18, note = c.new[id] and "NEW" or inDeck and "IN CLASS" or have < 1 and r.name or nil,
			noteColor = c.new[id] and MenuScreen.GOOD or not inDeck and CardImages.Colour(id) or nil, picked = inDeck,
			keys = { have > 0 and (inDeck and "take out" or "to the class") or r.earned and "how" or "choose it", "more" },
			desc = have < 1 and (r.earned and earnedBy(id) or "You have none. Pick it to see what it costs.") or inDeck and "It is in this class." or "Pick it to put it in this class.",
			facts = factsOf(id),
			press = function()
				if have > 0 then toggle(id) else screen:Open("card", { id = id }) end
			end,
			alt = function() screen:Open("card", { id = id }) end })
	end
	page.start = "distil"
end

--=====================================================================
-- ONE OF THEM
--=====================================================================

pages.card = function(page)
	local a = page.arg
	local id = a.id
	local card, r = Cards.Get(id), Cards.Rarity(id)
	a.at = a.at or os.clock()
	page.title, page.subtitle, page.heading = upper(card.name), upper(r.name), "BACK"
	if waiting(page) then return end
	local c = MyCards.Get()
	local high = math.min(page.h, 560)
	local pw = math.floor(high * SHAPE) + 16
	page:Box({ id = "it", still = true, x = 0, y = 0, w = pw, h = high, draw = drawn(id) })
	local x = pw + 28
	local w = math.min(page.w - x, 640)
	page:Box({ id = "text", still = true, plain = true, x = x, y = 0, w = w, h = 46, size = 22, text = card.text .. lasts(card) })
	local have, busy = Cards.Has(c, id), MyCards.Asking()
	for n, l in ipairs({ { r.endless and "EVERYONE'S" or r.earned and "AN EXOTIC" or "YOU HAVE", r.endless and "NEVER RUNS OUT" or r.earned and (have > 0 and "YOURS FOR GOOD" or "TO BE EARNED") or tostring(have) },
		{ "YOUR ESSENCE", words(c.essence) } }) do
		page:Box({ id = "sum" .. n, still = true, plain = true, x = x, y = 60 + (n - 1) * 46, w = w, h = 40, size = 22, text = l[1], note = l[2], noteSize = 22 })
	end
	local function spend(op, done)
		return function()
			if os.clock() - a.at < STEADY then return end
			MyCards.Do(op, id, function(ok, ...)
				if ok then screen:Say(done(...)) end
				said(ok, ...)
			end)
			screen:Refresh()
		end
	end
	local deck = deckNow()
	local short, inDeck = (r.price or 0) - c.essence, table.find(deck, id) ~= nil
	local full = #Cards.DeckOf(c, deck) >= Cards.Settings().deck
	local lines = {
		{ id = "choose", text = "CHOOSE ONE", note = words(r.price) .. " ESSENCE", noteColor = short <= 0 and PRICE or DEAR, picked = short <= 0,
			disabled = busy or short > 0, why = short > 0 and ("You need %s more Essence"):format(words(short)) or nil,
			desc = "This card, no luck in it. Essence comes from playing.", press = spend("choose", function() return "One more " .. card.name end) },
		{ id = "deck", text = inDeck and "TAKE IT OUT OF YOUR CLASS" or "PUT IT IN YOUR CLASS", note = className(), disabled = busy or not inDeck and (have < 1 or full),
			why = have < 1 and "You have none of those" or "Your class has its five", desc = "What a card machine can give you in your next game.", press = function() toggle(id) end },
		{ id = "melt", text = "MELT ONE", note = "+" .. words(r.melt) .. " ESSENCE", disabled = busy or have < 1, why = "You have none of those",
			desc = "One of these, back into Essence.", press = spend("melt", function(got) return "+" .. words(got) .. " Essence" end) },
	}
	if not Cards.Counted(id) then
		-- One that never runs out is not bought, nor melted: it goes in the
		-- class, and one still to be earned says how.
		lines = { lines[2] }
		if have < 1 then
			local job, far = Cards.Mission(c, id)
			lines = { { id = "job", still = true, text = job and job.text or Cards.Get(id).from or "It has to be earned.", note = job and ("%s OF %s"):format(words(far), words(job.n)) or nil } }
		end
	end
	for n, l in ipairs(lines) do
		l.plain, l.x, l.y, l.w, l.h, l.size, l.noteSize = true, x, 168 + (n - 1) * 64, w, 56, 25, 18
		page:Box(l)
	end
	page.start = (have > 0 or not Cards.Counted(id)) and "deck" or "choose"
end

--=====================================================================
-- DISTIL
--=====================================================================

pages.distil = function(page)
	local a = page.arg
	a.at = a.at or os.clock()
	local s = Cards.Settings()
	local cost = s.distil.cost
	page.title, page.heading = "DISTIL", "BACK"
	page.subtitle = "ESSENCE INTO ONE CARD, ANY THAT RUNS OUT"
	if waiting(page) then return end
	local c = MyCards.Get()
	local high = math.min(page.h, 560)
	local pw = math.floor(high * SHAPE) + 16
	local card = a.got and Cards.Get(a.got)
	page:Box({ id = "it", still = true, x = 0, y = 0, w = pw, h = high, draw = drawn(a.got), warn = nil })

	local x = pw + 28
	local w = math.min(page.w - x, 640)
	-- What the chances are, before anything is spent: each rarity's, out of a
	-- hundred, together a hundred.
	page:Box({ id = "odds", still = true, plain = true, x = x, y = 0, w = w, h = 36, size = 19, text = "THE CHANCES", note = "each card of a rarity as likely as the next", noteSize = 16 })
	local y = 42
	for n, o in ipairs(Cards.Odds()) do
		local count = 0
		for _, id in ipairs(Cards.All()) do if Cards.Get(id).rarity == o.id then count += 1 end end
		page:Box({ id = "odds" .. n, still = true, plain = true, x = x, y = y, w = w, h = 34, size = 20, text = ("%s  (%d cards)"):format(upper(o.name), count),
			note = ("%.4g%%"):format(o.share * 100), noteSize = 20, noteColor = CardImages.Colour(o.id) })
		y += 38
	end
	local left, rarity = Cards.SureIn(c)
	local sure = Cards.Rarity(rarity)
	page:Box({ id = "sure", still = true, plain = true, x = x, y = y, w = w, h = 34, size = 19, noteSize = 19, noteColor = CardImages.Colour(rarity),
		text = left <= 1 and "THE NEXT ONE IS SURE TO BE" or ("AT LEAST ONE IN YOUR NEXT %d"):format(left), note = upper(sure.name) .. " OR BETTER" })
	y += 52
	local short, busy = cost - c.essence, MyCards.Asking()
	page:Box({ id = "go", plain = true, x = x, y = y, w = w, h = 58, size = 28, picked = short <= 0, disabled = busy or short > 0,
		text = busy and "ONE MOMENT" or a.got and "ANOTHER" or "DISTIL", note = words(cost) .. " ESSENCE", noteSize = 20, noteColor = short <= 0 and PRICE or DEAR,
		why = short > 0 and ("You need %s more Essence"):format(words(short)) or nil,
		desc = short > 0 and "Essence comes from playing: rounds survived, matches, and cards melted." or "Essence is only ever earned by playing. It is never sold, and neither are cards.",
		press = function()
			if os.clock() - a.at < STEADY then return end
			MyCards.Do("distil", nil, function(ok, id, first)
				if ok then
					a.got, a.first, a.at = id, first == true, os.clock()
					screen:Say(first and "A new card" or upper(Cards.Rarity(id).name))
				end
				said(ok, id)
			end)
			screen:Refresh()
		end })
	y += 66
	page:Box({ id = "pick", plain = true, x = x, y = y, w = w, h = 46, size = 22, text = card and "MORE ABOUT THIS CARD" or "OR CHOOSE THE ONE YOU WANT",
		desc = card and card.text or "Every card has a price: no luck in it.", press = function()
			if card then screen:Open("card", { id = a.got }) else screen:Back() end
		end })
	if card then
		page:Box({ id = "what", still = true, plain = true, x = x, y = y + 60, w = w, h = 42, size = 21, text = upper(card.name) .. (a.first and "  (NEW)" or ""), note = upper(Cards.Rarity(a.got).name),
			noteSize = 18, noteColor = CardImages.Colour(a.got) })
		page:Box({ id = "does", still = true, plain = true, x = x, y = y + 104, w = w, h = 38, size = 18, text = card.text .. lasts(card) })
	end
	page.start = "go"
end

--=====================================================================
-- OPEN AND SHUT
--=====================================================================

function CardMenu.IsOpen() return screen ~= nil and screen.showing end

function CardMenu.Close()
	if not CardMenu.IsOpen() then return end
	screen:Hide()
	pcall(Input.SetModal, OWNER, false)
	-- What was new has been seen.
	if MyCards.New() > 0 then MyCards.Do("seen") end
end

function CardMenu.Open(with)
	if with == false then return CardMenu.Close() end
	if not MyCards.On() then return end
	theme = type(with) == "table" and with or { look = "zombies" }
	screen:Show("cards", {})
	pcall(Input.SetModal, OWNER, true)
end

-- The line for it in a menu: { text, value, desc }, or nil with cards off.
function CardMenu.Line()
	if not MyCards.On() then return nil end
	local new = MyCards.New()
	return { text = "CARDS", value = new > 0 and new .. " NEW" or nil, desc = "Every card there is for Zombies, the five in your class, and Essence to get more. All of it from playing." }
end

function CardMenu.Init()
	local playerGui = plr:WaitForChild("PlayerGui")
	screen = MenuScreen.new({
		-- With the class editor and the store, which it is never up with.
		name = "GlacierCardMenu", order = 52, pages = pages, onBack = CardMenu.Close,
		step = function() screen:Corner(essence()) end,
		covered = function() return G.SettingsOpen() end,
	})
	local opener = Instance.new("BindableEvent")
	opener.Name = "Open"
	opener.Parent = screen.gui
	opener.Event:Connect(CardMenu.Open)
	-- It goes when the menu it is over goes.
	local menu = playerGui:WaitForChild("menu")
	menu:GetPropertyChangedSignal("Enabled"):Connect(CardMenu.Close)
	ClassMenu.Changed.Event:Connect(function()
		if CardMenu.IsOpen() then screen:Refresh() end
	end)
	MyCards.Changed.Event:Connect(function()
		if not CardMenu.IsOpen() then return end
		if not MyCards.On() then return CardMenu.Close() end
		screen:Refresh()
	end)
end

return CardMenu
