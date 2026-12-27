-- ModuleScript: Player/ClassMenu
--
-- CREATE A CLASS (GlacierModules.Loadouts; LoadoutServer keeps them): your
-- five classes down the left, and all that is in the one you are looking at
-- beside them, a box for each thing. On a class, A (Cross) or a click makes it
-- the one you go in with; X (Square), a right click or E goes into it, to
-- change it. Pick a box to change it:
--
--   a gun         the guns, by sort (rifles, SMGs, snipers..), with what each
--                 is like against the one you have
--   under it      its camo, and its three attachments
--   the rest      the blade, the grenade, the ability
--
-- In Zombies it is five of their own: the pistol you start with, its camo and
-- attachments, an ability, and the five cards a card machine can give you
-- (docs/CARDS.md).
--
-- SELECT A CLASS is the same five on the way into a game (Glacier.PickClass,
-- on the server), with the same two buttons: pick one, and in you go with it,
-- or change it first -- in multiplayer; Zombies' are changed in its lobby.
-- Dead, the second button puts it up, and you are not brought back until you
-- have picked.
--
--   Glacier.OpenClasses(theme)   theme.look: "glacier" (multiplayer's) or
--                                "zombies" (Zombies' classes, and colours)
--   Glacier.ClassesOpen()        so the menu under it can hide its own lines
--
-- It is one MenuScreen, over whatever menu is up, all of it done with the
-- D-pad or stick and A, the arrows and Enter, a mouse or a finger. A change
-- is sent as it is made, and is what you have the next time a mode gives you
-- the class: your next spawn. What you may have is checked again there.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")

local Modules      = ReplicatedStorage:WaitForChild("GlacierModules")
local ButtonIcons  = require(Modules:WaitForChild("ButtonIcons"))
local Config       = require(Modules:WaitForChild("Config"))
local ItemRegistry = require(Modules:WaitForChild("ItemRegistry"))
local OnlyFor      = require(Modules:WaitForChild("OnlyFor"))
local Gunsmith     = require(Modules:WaitForChild("Gunsmith"))
local Loadouts     = require(Modules:WaitForChild("Loadouts"))
local Abilities    = require(Modules:WaitForChild("Abilities"))
local CardImages   = require(Modules:WaitForChild("CardImages"))
local Cards        = require(Modules:WaitForChild("Cards"))
local WeaponBars   = require(Modules:WaitForChild("WeaponBars"))
local MenuScreen   = require(Modules:WaitForChild("MenuScreen"))
local Press        = require(Modules:WaitForChild("Press"))
local TouchHud     = require(Modules:WaitForChild("TouchHud"))
local G            = require(ReplicatedStorage:WaitForChild("Glacier"))
local Goods        = require(script.Parent:WaitForChild("Goods"))
local GunLevels    = require(script.Parent:WaitForChild("GunLevels"))
local GunsmithMenu = require(script.Parent:WaitForChild("GunsmithMenu"))
local Input        = require(script.Parent:WaitForChild("Input"))
local MyCards      = require(script.Parent:WaitForChild("MyCards"))
local MyCareer     = require(script.Parent:WaitForChild("MyCareer"))
local State        = require(script.Parent:WaitForChild("State"))

local ClassMenu = {}
ClassMenu.Changed = Instance.new("BindableEvent")   -- your classes, or the one chosen

local plr = Players.LocalPlayer

local mine = { mp = Loadouts.Clean(nil), zombies = Loadouts.Clean(nil, "zombies") }   -- { list, at } each
local presets = {}                 -- your guns as the gunsmith has them
local remote, smithRemote = nil, nil
local screen = nil
local theme = nil
local set = "mp"                   -- whose classes are up
local shown = 1                    -- and which of the five

-- SELECT A CLASS is up: { set, till = when they go in regardless, asked = the
-- server put it up, menu = the engine's menu is under it, at = since when,
-- dead = they have been, done = when they picked }.
local picking = nil
local LINGER = 2                   -- seconds it stays once picked, for the spawn
local OWNER = "GlacierClasses"

local GAP, BELOW = Goods.GAP, Goods.BELOW

local function upper(s) return string.upper(tostring(s or "")) end

local function send(...)
	if remote then remote:FireServer(...) end
end

--=====================================================================
-- WHAT THERE IS
--=====================================================================

-- What there is to pick from here, and of that what is theirs (the rest has
-- to be bought: Player/MyCareer). Made again when it is a second old.
local stock, stockAt = nil, -math.huge
local function stocked()
	if stock and os.clock() - stockAt < 1 then return stock end
	local banned = Loadouts.Banned(Config.sv_class_banned)
	local function not_(class, stats)
		return banned[string.lower(class)] == true or ItemRegistry.Hidden(class) or not OnlyFor.Allows(plr, stats)
	end
	local all = ItemRegistry.All()
	stock = {
		all = Loadouts.Available(all, not_),
		mine = Loadouts.Available(all, function(class, stats) return not_(class, stats) or not MyCareer.Owns("gun", class) end),
	}
	stockAt = os.clock()
	return stock
end
local function everything() return stocked().all end
local function available() return stocked().mine end

local nameOf, wordsFor = Goods.NameOf, Goods.WordsFor

local function thousands(n)
	local s = tostring(math.floor(n))
	repeat
		local more
		s, more = string.gsub(s, "^(%d+)(%d%d%d)", "%1,%2")
	until more == 0
	return s
end

local PART_NAMES = { primary = "PRIMARY", secondary = "SECONDARY", melee = "MELEE", grenade = "GRENADE" }
local function partName(part) return set == "zombies" and part == "secondary" and "STARTING PISTOL" or PART_NAMES[part] end

local function levelNote(gun)
	if not GunLevels.On() then return nil end
	local _, level, _, need = GunLevels.Get(gun)
	return need == math.huge and "LEVEL MAX" or "LEVEL " .. tostring(level)
end

--=====================================================================
-- ONE CLASS
--=====================================================================

local function classAt(i, of) return mine[of or set].list[i] or {} end

-- Class `i` as this server would give it.
function ClassMenu.Resolved(i, of)
	of = of or set
	return Loadouts.Resolve(classAt(i, of), i, available(), of)
end

-- How a gun comes in it: { attached, camo } (Loadouts.KitOf). One no longer
-- in the game, or that no longer goes on it, would take up one of its boxes,
-- unseen.
local function kitOf(i, part, gun, of)
	local kit = Loadouts.KitOf(classAt(i, of), part, gun, presets[gun])
	kit.attached = Gunsmith.Known(kit.attached, gun)
	return kit
end

local function changed(i)
	send("set", set, i, mine[set].list[i])
	ClassMenu.Changed:Fire()
end

local function setPart(i, part, value)
	local class = mine[set].list[i]
	local kit = class.kits and class.kits[part]
	class[part] = value
	-- (Its attachments go with the gun they were on.)
	if kit and kit.gun ~= value then class.kits[part] = nil end
	changed(i)
end

-- Its attachments and camo in this class: the gun with it, so that they are
-- still on that gun wherever another one would have been given.
local function setKit(i, part, gun, attached, camo)
	local class = mine[set].list[i]
	class[part] = gun
	class.kits = class.kits or {}
	class.kits[part] = { gun = gun, attached = attached, camo = camo }
	changed(i)
end

-- What is on it, in the order of its boxes: { { place, name, a }, ... }.
local function wornOn(kit)
	local out = {}
	for _, w in ipairs(Loadouts.Worn(kit.attached)) do
		local a = Gunsmith.Attachment(w.name)
		if a then table.insert(out, { place = w.place, name = w.name, a = a }) end
	end
	return out
end

-- Every attachment there is for a gun and for you, whatever its place.
local function attachmentsFor(gun)
	local options, out = Gunsmith.OptionsFor(gun), {}
	for _, place in ipairs(Loadouts.PLACES) do
		for _, a in ipairs(options[place] or {}) do
			if OnlyFor.Allows(plr, a.def) then table.insert(out, a) end
		end
	end
	return out
end

local function camosFor()
	local out = {}
	for _, c in ipairs(Gunsmith.Camos()) do
		if not Gunsmith.Hidden(c) and OnlyFor.Allows(plr, c.def) then table.insert(out, c) end
	end
	return out
end

local dressed, camoPicture = Goods.Dressed, Goods.CamoPicture

-- An attachment by itself.
local function piece(a)
	return a.model and function() return a.model:Clone() end or nil
end

local function abilityPicture(a, box)
	box.glyph = a and string.upper((string.gsub(a.name, "(%a)%a*%s*", "%1"))) or "+"
	box.glyphSize = 44
	if a and Abilities.SHEET ~= 0 and a.icon <= Abilities.DRAWN then
		local cell, at = Abilities.CELL, a.icon - 1
		box.image, box.fit = Abilities.SHEET, Enum.ScaleType.Fit
		box.rect = { Vector2.new(at % Abilities.ACROSS * cell, math.floor(at / Abilities.ACROSS) * cell), Vector2.new(cell, cell) }
	end
	return box
end

--=====================================================================
-- FOR THE MENUS THAT SHOW THEM ("mp" when they do not say whose)
--=====================================================================

function ClassMenu.Classes(of) return mine[of or "mp"].list end
function ClassMenu.Chosen(of) return mine[of or "mp"].at end

function ClassMenu.Choose(i, of)
	local all = mine[of or "mp"]
	if not all.list[i] or i == all.at then return end
	all.at = i
	send("choose", of or "mp", i)
	ClassMenu.Changed:Fire()
end

-- ITS CARDS: as picked, whether or not there are any
-- of them left (Zombies' classes only).
function ClassMenu.Cards(i)
	return mine.zombies.list[i or mine.zombies.at].cards or {}
end

function ClassMenu.SetCards(i, list)
	local all = mine.zombies
	i = i or all.at
	all.list[i].cards = list
	send("set", "zombies", i, all.list[i])
	ClassMenu.Changed:Fire()
end

function ClassMenu.CardFor(i, of)
	of = of or "mp"
	local r = ClassMenu.Resolved(i, of)
	local lines = {}
	for _, part in ipairs(Loadouts.SETS[of].parts) do
		table.insert(lines, { of == "zombies" and "Starting pistol" or string.sub(PART_NAMES[part], 1, 1) .. string.lower(string.sub(PART_NAMES[part], 2)), nameOf(r[part]) })
	end
	local ability = Abilities.Allowed(r.ability, of)
	table.insert(lines, { "Ability", ability and ability.name or "None" })
	if of == "zombies" and MyCards.Get() then
		local n = #Cards.DeckOf(MyCards.Get(), ClassMenu.Cards(i))
		table.insert(lines, { "Cards", n > 0 and tostring(n) or "None" })
	end
	local part = r.primary and "primary" or "secondary"
	local gun = r[part]
	local kit = gun and kitOf(i, part, gun, of) or {}
	return { title = upper(r.name), gun = gun, attached = kit.attached, camo = kit.camo,
		key = of .. i .. (gun and Gunsmith.ClassFor(gun, kit.attached, kit.camo) or ""), lines = lines }
end

--=====================================================================
-- THE CLASS: ITS BOXES
--=====================================================================

local pages = {}

-- A gun's boxes: itself, and under it its camo and three attachments.
local function gunBoxes(page, r, part, x, y, w, high, small)
	local i, gun = shown, r[part]
	local picked = classAt(i)[part]
	local missing = picked ~= nil and picked ~= "none" and picked ~= gun
	local price = missing and Goods.Price("gun", picked)
	local kit = gun and kitOf(i, part, gun) or { attached = {} }
	local label = partName(part)
	page:Box({ id = part, x = x, y = y, w = w, h = high, head = label, size = 28, text = gun and upper(nameOf(gun)) or "NONE",
		note = gun and levelNote(gun) or nil, model = gun and dressed(gun, kit.attached, kit.camo) or nil, glyph = "+",
		disabled = #everything()[part] == 0, why = "There is nothing for it here",
		desc = price and ("The %s has to be bought (%s), so you have the %s here."):format(nameOf(picked), price, nameOf(gun))
			or missing and ("Your %s is not in this game, so you have the %s here."):format(nameOf(picked), nameOf(gun))
			or ("Pick another %s."):format(string.lower(label)),
		press = function() screen:Open("gun", { part = part }) end })
	y += high + 6
	local cw = math.floor(w * 0.2)
	local aw = math.floor((w - cw - 6 * Loadouts.ATTACHMENTS) / Loadouts.ATTACHMENTS)
	local camo = kit.camo and Gunsmith.Camo(kit.camo)
	page:Box({ id = part .. "_camo", x = x, y = y, w = cw, h = small, head = "CAMO", image = camo and camoPicture(kit.camo), glyph = camo and camo.label or "+",
		glyphSize = camo and 15 or 30, disabled = gun == nil, why = "There is no gun to put it on",
		desc = camo and ("%s. Pick another."):format(camo.label) or "A camo for it.",
		press = function() screen:Open("camo", { part = part }) end })
	local worn, any = wornOn(kit), gun ~= nil and #attachmentsFor(gun) > 0
	for box = 1, Loadouts.ATTACHMENTS do
		local w1 = worn[box]
		page:Box({ id = part .. "_" .. box, x = x + cw + 6 + (box - 1) * (aw + 6), y = y, w = aw, h = small, size = 16,
			text = w1 and upper(w1.a.label) or nil, model = w1 and piece(w1.a) or nil, glyph = w1 and "" or "+",
			disabled = not any, why = gun and "Nothing here goes on it" or "There is no gun to put it on",
			desc = w1 and GunsmithMenu.Summary(w1.a.def) or any and "An attachment: three go on a gun." or "Nothing here goes on it.",
			press = function() screen:Open("attachment", { part = part, box = math.min(box, #worn + 1) }) end })
	end
end

local function abilityBox(page, r, x, y, w, h)
	local a = Abilities.Allowed(r.ability, set, GunLevels.ForAbilities())
	page:Box(abilityPicture(a, { id = "ability", x = x, y = y, w = w, h = h, head = "ABILITY", size = 22, text = a and upper(a.name) or "NONE",
		desc = a and a.desc or "Something extra, for as long as you have the class.",
		press = function() screen:Open("ability") end }))
end

-- Its five cards, a box each.
local function cardBoxes(page, x, y, w, h)
	local c, size = MyCards.Get(), Cards.Settings().deck
	local bw = math.floor((w - GAP * (size - 1)) / size)
	local list = ClassMenu.Cards(shown)
	for n = 1, size do
		local card = Cards.Get(list[n])
		local out = card and c and Cards.Has(c, card.id) < 1
		page:Box({ id = "card" .. n, x = x + (n - 1) * (bw + GAP), y = y, w = bw, h = h, head = n == 1 and "CARDS" or nil, size = 16,
			draw = card and CardImages.Draw(card.id, out and 0.72 or nil) or nil, glyph = not card and "+" or nil,
			note = out and "NONE LEFT" or nil, disabled = c == nil, why = "Your save has not loaded yet",
			desc = out and "You have run out of it. Pick another." or card and ("%s: %s"):format(card.name, card.text) or "A card for the machines in the game to draw.",
			press = function() screen:Open("card", { slot = n }) end })
	end
end

-- What is in the class looked at, from `x0` to the right edge, `high` in all.
local function contents(page, x0, high)
	local r = ClassMenu.Resolved(shown)
	local w = page.w - x0
	local gw = math.floor((w - GAP) / 2)
	if set == "zombies" then
		local small = 88
		local low = MyCards.On() and math.clamp(math.floor(high * 0.36), 150, 250) or 0
		local top = math.min(high - small - 6 - (low > 0 and low + GAP or 0), 460)
		gunBoxes(page, r, "secondary", x0, 0, gw, top, small)
		abilityBox(page, r, x0 + gw + GAP, 0, gw, top + small + 6)
		if low > 0 then cardBoxes(page, x0, top + small + 6 + GAP, w, low) end
		return
	end
	local small = 88
	local low = math.floor((high - small) * 0.36)
	local top = high - small - low - 6 - GAP
	gunBoxes(page, r, "primary", x0, 0, gw, top, small)
	gunBoxes(page, r, "secondary", x0 + gw + GAP, 0, gw, top, small)
	local y = top + small + 6 + GAP
	local bw = math.floor((w - GAP * 2) / 3)
	for n, part in ipairs({ "melee", "grenade" }) do
		local class = r[part]
		page:Box({ id = part, x = x0 + (n - 1) * (bw + GAP), y = y, w = bw, h = low, head = partName(part), size = 22, text = upper(nameOf(class)),
			model = class and dressed(class) or nil, glyph = class and "" or "+", disabled = #everything()[part] == 0, why = "There is nothing for it here",
			desc = ("Pick another %s."):format(part == "melee" and "blade" or "grenade"),
			press = function() screen:Open("item", { part = part }) end })
	end
	abilityBox(page, r, x0 + 2 * (bw + GAP), y, bw, low)
end

-- In with class `i`.
local function goIn(i)
	if not picking or picking.done then return end
	mine[set].at = i
	send("pick", set, i)
	picking.done = os.clock()
	-- (Dead and not due yet: back to watching. Else until they are in.)
	if picking.asked then screen:Refresh() else ClassMenu.Close() end
	ClassMenu.Changed:Fire()
end

-- To change what is in class `i`: into its boxes.
local function goInto(i)
	shown = i
	if screen:IsOpen("main") then screen:Refresh() else screen:Open("main") end
	screen:Focus(set == "zombies" and "secondary" or "primary")
end

-- One of the five, on either page. Two things can be done with it, the same
-- everywhere: `press` takes it, and `alt` goes into it (nil: not from here).
local function classLine(page, i, class, line)
	line.id, line.group, line.current, line.plain = "class" .. i, "classes", i == shown, true
	line.text = ("%d   %s"):format(i, upper(class.name))
	line.show = function()
		if shown == i then return end
		shown = i
		screen:Refresh()
	end
	line.keys = { pick = picking and "go in" or "use", alt = line.alt and "edit" or nil }
	page:Box(line)
end

pages.pick = function(page)
	page.title, page.accent = "SELECT A CLASS", MenuScreen.Accent(theme and theme.look or "glacier")
	page.subtitle = set == "zombies" and "ZOMBIES" or "MULTIPLAYER"
	page.backdrop = "world"
	local mayEdit = set ~= "zombies"
	page.heading = picking and (picking.menu or not picking.asked) and "<  BACK" or nil
	local all, lw, high = mine[set], 320, 72
	for i, class in ipairs(all.list) do
		classLine(page, i, class, { x = 0, y = (i - 1) * (high + 8), w = lw, h = high, size = 30, hovers = true,
			note = i == all.at and "LAST USED" or nil, picked = picking ~= nil and picking.done ~= nil and i == all.at,
			desc = mayEdit and "Go in with it, or change what is in it first." or "Go in with it.",
			press = function() goIn(i) end, alt = mayEdit and function() goInto(i) end or nil })
	end
	local x0, foot = lw + 28, mayEdit and 56 or 0
	local first = #page.items + 1
	contents(page, x0, page.h - foot)
	for n = first, #page.items do
		local item = page.items[n]
		item.still = true
		if item.glyph == "+" then item.glyph = "" end      -- (nothing to add from here)
	end
	-- (For a finger, and to be seen: nothing else says it can be done. Beside
	-- the classes, not under them: on the way down there, others go by.)
	if mayEdit then
		page:Box({ id = "edit", plain = true, x = x0, y = page.h - 46, w = 300, h = 46, size = 22, text = "EDIT THIS CLASS", desc = "Change what is in it, then go in.",
			press = function() goInto(shown) end })
	end
end

pages.main = function(page)
	page.title, page.accent = "CREATE A CLASS", MenuScreen.Accent(theme and theme.look or "glacier")
	page.subtitle = set == "zombies" and "ZOMBIES" or "MULTIPLAYER"
	page.backdrop, page.heading = "world", picking and "BACK" or "<  BACK"
	local all = mine[set]
	local lw = 250

	-- The five. (A mouse going over one does not show it: on its way from a
	-- class to what is in it, it crosses the others.)
	for i, class in ipairs(all.list) do
		local on = i == all.at
		classLine(page, i, class, { x = 0, y = (i - 1) * 52, w = lw, h = 46, note = on and (picking and "LAST USED" or "IN USE") or nil, picked = on and not picking,
			desc = picking and "Go in with it, or change what is in it first." or on and "The class you go in with. Edit it to change what is in it."
				or "Make it the one you go in with, or edit what is in it.",
			press = function()
				if picking then return goIn(i) end
				if on then screen:Say("You go in with this one already") end
				shown = i
				ClassMenu.Choose(i, set)
				screen:Refresh()
			end,
			alt = function() goInto(i) end })
	end
	local y = Loadouts.COUNT * 52 + 12
	if picking then
		page:Box({ id = "use", plain = true, x = 0, y = y, w = lw, h = 46, size = 22, text = "GO IN WITH IT", picked = true, desc = "Into the game, with this class.",
			press = function() goIn(shown) end })
	else
		page:Box({ id = "use", plain = true, x = 0, y = y, w = lw, h = 46, size = 22, text = shown == all.at and "IN USE" or "USE THIS CLASS",
			disabled = shown == all.at, why = "It is the one you go in with", desc = shown == all.at and "This is the class you go in with." or "Go in with this one, from your next spawn.",
			press = function()
				ClassMenu.Choose(shown, set)
				screen:Refresh()
			end })
	end
	page:Box({ id = "name", plain = true, x = 0, y = y + 52, w = lw, h = 46, size = 22, text = "NAME", note = upper(classAt(shown).name), desc = "What you call it.",
		press = function() screen:Open("name") end })

	contents(page, lw + 28, page.h)

	-- Back is first back to the list of classes; or to picking one.
	page.goBack = function()
		if picking then
			screen:Back()
			screen:Focus("class" .. shown)
			return true
		end
		local at = screen.items[screen.cursor]
		if at and at.group ~= "classes" then return screen:Focus("class" .. shown) end
		return false
	end
end

--=====================================================================
-- WHAT TO PUT IN IT
--=====================================================================

-- The top of a page of things to pick, and where each goes (Goods.Grid).
local function picker(page, title, across, high, x0)
	page.title, page.subtitle = title, ("CLASS %d  /  %s"):format(shown, upper(classAt(shown).name))
	page.heading, page.below = "BACK", BELOW
	return Goods.Grid(page, across, high, x0)
end

-- What not being theirs yet does to its box: the price on it, and picking it
-- is buying it -- and then it goes in the class (`with`).
local function forSale(box, kind, name, with, on)
	local price, colour = Goods.Price(kind, name)
	if not price then return box end
	box.locked, box.note, box.noteColor, box.disabled = true, price, colour, nil
	box.desc = "Pick it to buy it."
	box.press = function()
		screen:Open("buy", { kind = kind, name = name, on = on, done = function()
			with()
			screen:Back("main")
		end })
	end
	return box
end

-- Taken, and back to the class.
local function taking(fn, ...)
	local with = { ... }
	return function()
		fn(unpack(with))
		screen:Back()
	end
end

pages.gun = function(page)
	local part, r = page.arg.part, ClassMenu.Resolved(shown)
	local now = r[part]
	local bySort, other = {}, {}
	for _, gun in ipairs(everything()[part]) do
		local sort = Loadouts.SortOf(ItemRegistry.Stats(gun) or {})
		if not bySort[sort] then
			bySort[sort] = {}
			local known = false
			for _, s in ipairs(Loadouts.SORTS) do known = known or s.key == sort end
			if not known then table.insert(other, { key = sort, label = sort }) end
		end
		table.insert(bySort[sort], gun)
	end
	local sorts = {}
	for _, list in ipairs({ Loadouts.SORTS, other }) do
		for _, s in ipairs(list) do if bySort[s.key] then table.insert(sorts, s) end end
	end
	if not (page.arg.sort and bySort[page.arg.sort]) then
		page.arg.sort = now and Loadouts.SortOf(ItemRegistry.Stats(now) or {}) or sorts[1] and sorts[1].key
	end
	for n, s in ipairs(sorts) do
		local function look()
			if page.arg.sort == s.key then return end
			page.arg.sort = s.key
			screen:Refresh()
		end
		page:Box({ id = "sort_" .. s.key, group = "sorts", current = s.key == page.arg.sort, plain = true, x = 0, y = (n - 1) * 46, w = 200, h = 40, size = 22,
			text = upper(s.label), note = tostring(#bySort[s.key]), desc = "", show = look, press = function()
				look()
				if not screen:Focus("now") then screen:Focus("first") end
			end })
	end
	local put = picker(page, partName(part), 4, 118, 200 + 24)
	if not MyCareer.Open() then page.subtitle = page.subtitle .. "  /  " .. Goods.Credits() end
	local kitNow = now and kitOf(shown, part, now)
	local before = now and Gunsmith.PreviewStats(now, kitNow.attached, kitNow.camo) or nil
	for n, gun in ipairs(bySort[page.arg.sort] or {}) do
		local kit = kitOf(shown, part, gun)
		put(forSale({ id = gun == now and "now" or n == 1 and "first" or gun, text = upper(nameOf(gun)), note = levelNote(gun), picked = gun == now, size = 18,
			model = dressed(gun, kit.attached, kit.camo), desc = gun == now and "What this class has now." or "Put it in this class.",
			press = taking(setPart, shown, part, gun),
			facts = function()
				local after = Gunsmith.PreviewStats(gun, kit.attached, kit.camo)
				return { title = upper(nameOf(gun)), words = wordsFor(gun), bars = WeaponBars.Compare(before or after, after), model = dressed(gun, kit.attached, kit.camo),
					side = now and gun ~= now and { title = "AGAINST", lines = { upper(nameOf(now)) } } or nil }
			end }, "gun", gun, function() setPart(shown, part, gun) end))
	end
	if part ~= "primary" and set ~= "zombies" then
		put({ id = "none", text = "NONE", glyph = "-", picked = now == nil, size = 18, desc = "Go in without one.", press = taking(setPart, shown, part, "none") })
	end
end

pages.attachment = function(page)
	local part, box = page.arg.part, page.arg.box
	local gun = ClassMenu.Resolved(shown)[part]
	if not gun then return picker(page, "ATTACHMENTS", 6, 104) end
	local put = picker(page, upper(nameOf(gun)) .. " ATTACHMENTS", 6, 104)
	local kit = kitOf(shown, part, gun)
	local worn = wornOn(kit)
	local here = worn[box]
	local before = Gunsmith.PreviewStats(gun, kit.attached, kit.camo)
	local names = {}
	for n = 1, Loadouts.ATTACHMENTS do names[n] = worn[n] and worn[n].a.label or "-" end
	-- With `a` in this box, or out of it if it is on already.
	local function with(a)
		if not a then return Loadouts.PutOn(kit.attached, box, nil, nil) end
		for n, w in ipairs(worn) do
			if w.a.name == a.name then return Loadouts.PutOn(kit.attached, n, nil, nil) end
		end
		return Loadouts.PutOn(kit.attached, box, a.slot, a.name)
	end
	local function facts(a, title, words)
		return function()
			local attached = with(a)
			attached.charm = kit.attached.charm
			return { title = title, words = words, bars = WeaponBars.Compare(before, Gunsmith.PreviewStats(gun, attached, kit.camo)),
				model = dressed(gun, attached, kit.camo), side = { title = "EQUIPPED", lines = names } }
		end
	end
	put({ id = "none", text = "NONE", glyph = "-", size = 17, picked = here == nil, desc = here and "Leave this one empty." or "Nothing is in this one.",
		press = taking(function() setKit(shown, part, gun, with(nil), kit.camo) end), facts = facts(nil, "NONE", "Nothing in this one.") })
	for _, a in ipairs(attachmentsFor(gun)) do
		local on, clash = false, nil
		for n, w in ipairs(worn) do
			if w.a.name == a.name then on = true elseif w.place == a.slot and n ~= box then clash = w.a end
		end
		local open, need = GunLevels.Unlocked(gun, "attachment", a.name)
		local locked = not open and not on
		put({ id = here and here.a.name == a.name and "here" or a.name, text = upper(a.label), model = piece(a), glyph = a.label, glyphSize = 18, size = 17, picked = on, locked = locked,
			warn = clash ~= nil and not on, note = locked and (need and "LEVEL " .. need or "LOCKED") or nil, disabled = locked,
			why = need and ("It unlocks when the gun is level %d"):format(need) or "It is locked",
			desc = locked and (need and ("Unlocks at weapon level %d."):format(need) or "It is locked.") or on and "On it now: pick it to take it off."
				or clash and ("It goes where the %s is, which comes off."):format(clash.label) or "Put it on.",
			press = taking(function() setKit(shown, part, gun, with(a), kit.camo) end), facts = facts(a, upper(a.label), GunsmithMenu.Summary(a.def)) })
		if here and here.a.name == a.name then page.start = "here" end
	end
end

pages.camo = function(page)
	local part = page.arg.part
	local gun = ClassMenu.Resolved(shown)[part]
	if not gun then return picker(page, "CAMO", 6, 104) end
	local put = picker(page, upper(nameOf(gun)) .. " CAMO", 6, 104)
	local kit = kitOf(shown, part, gun)
	local now = kit.camo and Gunsmith.Camo(kit.camo)
	if not MyCareer.Open() then page.subtitle = page.subtitle .. "  /  " .. Goods.Credits() end
	local function on(camo) setKit(shown, part, gun, Loadouts.PutOn(kit.attached, 0, nil, nil), camo) end
	local function to(camo) return taking(on, camo) end
	put({ id = "none", text = "NONE", glyph = "-", size = 17, picked = now == nil, desc = "The gun as it was made.", press = to(nil),
		facts = function() return { title = "NONE", words = "The gun as it was made.", model = dressed(gun, kit.attached, nil) } end })
	for _, c in ipairs(camosFor()) do
		local open, need = GunLevels.Unlocked(gun, "camo", c.name)
		local worn = now ~= nil and now.name == c.name
		local locked = not open and not worn
		local moves = Goods.Moves(c.def)
		local box = { id = c.name, text = upper(c.label), image = camoPicture(c.name), glyph = c.label, glyphSize = 18, size = 17, picked = worn, locked = locked,
			note = locked and (need and "LEVEL " .. need or "LOCKED") or nil, disabled = locked,
			why = need and ("It unlocks when the gun is level %d"):format(need) or "It is locked",
			desc = locked and (need and ("Unlocks at weapon level %d, for this gun."):format(need) or "It is locked.") or worn and "On it now." or "Put it on.", press = to(c.name),
			facts = function()
				local for_ = MyCareer.Price("camo", c.name) and "For every weapon you have." or need and "For this gun, by its level." or ""
				return { title = upper(c.label), words = (moves and "It moves. " or "") .. for_, model = dressed(gun, kit.attached, c.name) }
			end }
		put(worn and box or forSale(box, "camo", c.name, function() on(c.name) end, gun))
	end
end

-- A blade or a grenade.
pages.item = function(page)
	local part = page.arg.part
	local now = ClassMenu.Resolved(shown)[part]
	local put = picker(page, partName(part), 5, 118)
	local before = now and ItemRegistry.Stats(now)
	if not MyCareer.Open() then page.subtitle = page.subtitle .. "  /  " .. Goods.Credits() end
	for _, class in ipairs(everything()[part]) do
		put(forSale({ id = class, text = upper(nameOf(class)), model = dressed(class), glyph = nameOf(class), glyphSize = 18, size = 18, picked = class == now,
			desc = class == now and "What this class has now." or "Put it in this class.", press = taking(setPart, shown, part, class),
			facts = function()
				local stats = ItemRegistry.Stats(class)
				return { title = upper(nameOf(class)), words = part == "grenade" and (stats.description or "") or wordsFor(class), bars = WeaponBars.Compare(before or stats, stats),
					model = dressed(class), side = now and class ~= now and part == "melee" and { title = "AGAINST", lines = { upper(nameOf(now)) } } or nil }
			end }, "gun", class, function() setPart(shown, part, class) end))
	end
	put({ id = "none", text = "NONE", glyph = "-", size = 18, picked = now == nil, desc = "Go in without one.", press = taking(setPart, shown, part, "none") })
end

pages.ability = function(page)
	local xp = GunLevels.ForAbilities()
	local put = picker(page, "ABILITIES", 4, 128)
	page.subtitle = page.subtitle .. (xp and ("  /  %s XP WITH ALL YOUR GUNS"):format(thousands(xp)) or "")
	local now = Abilities.Allowed(classAt(shown).ability, set, xp)
	for _, a in ipairs(Abilities.For(set)) do
		local locked = xp ~= nil and xp < a.xp
		put(abilityPicture(a, { id = a.key, text = upper(a.name), size = 18, picked = a == now, locked = locked, disabled = locked, note = locked and thousands(a.xp) .. " XP" or nil,
			why = ("It unlocks at %s XP: every kill, with any gun, counts"):format(thousands(a.xp)), press = taking(setPart, shown, "ability", a.key),
			desc = locked and ("Unlocks at %s XP, with all your guns together. You have %s."):format(thousands(a.xp), thousands(xp)) or a == now and "What this class has now." or "Put it in this class.",
			facts = function() return { title = upper(a.name), words = a.desc } end }))
	end
	put({ id = "none", text = "NONE", glyph = "-", size = 18, picked = now == nil, desc = "Go in without one.", press = taking(setPart, shown, "ability", nil) })
end

-- A card for one of the five places: any you have, those you have not dimmed,
-- with how they are come by.
pages.card = function(page)
	local c, slot = MyCards.Get(), page.arg.slot
	local across = math.max(math.floor((page.w + GAP) / 138), 4)
	local w = math.floor((page.w - GAP * (across - 1)) / across)
	local h = math.floor((w - 16) * CardImages.H / CardImages.W) + 42
	page.title, page.subtitle = "CARDS", ("CLASS %d  /  %s  /  CARD %d OF %d"):format(shown, upper(classAt(shown).name), slot, Cards.Settings().deck)
	page.heading, page.below = "BACK", BELOW
	if not c then return end
	local list = ClassMenu.Cards(shown)
	local now, n = list[slot], 0
	local function put(box)
		box.x, box.y, box.w, box.h = n % across * (w + GAP), math.floor(n / across) * (h + GAP), w, h
		n += 1
		if box.picked then page.start = box.id end
		page:Box(box)
	end
	-- Into this place (from another, where it was: they change over), or out.
	local function set_(id)
		local new = table.clone(list)
		local at = id and table.find(new, id)
		if not id then
			if now then table.remove(new, slot) end
		elseif at and now then
			new[at], new[slot] = now, id
		elseif not at then
			new[math.min(slot, #new + 1)] = id
		end
		ClassMenu.SetCards(shown, new)
	end
	put({ id = "none", text = "NONE", glyph = "-", size = 18, picked = now == nil, desc = "One card fewer.", press = taking(set_, nil) })
	for _, id in ipairs(Cards.All()) do
		local card, r, have = Cards.Get(id), Cards.Rarity(id), Cards.Has(c, id)
		local at = table.find(list, id)
		local job, far = Cards.Mission(c, id)
		local how = job and ("%s %s of %s."):format(job.text, thousands(far), thousands(job.n)) or card.from or "Distil it, or choose it, under CARDS."
		put({ id = id, draw = CardImages.Draw(id, have < 1 and 0.72 or nil), text = have == math.huge and "ALWAYS" or r.earned and have > 0 and "KEPT" or have > 0 and "x" .. have or " ", size = 16,
			picked = id == now, disabled = have < 1, why = "You have none of it", note = at and at ~= slot and "CARD " .. at or have < 1 and r.name or nil,
			noteColor = not at and CardImages.Colour(id) or nil,
			desc = have < 1 and how or id == now and "What is here now." or at and "In this class already: the two change places." or "Put it in this class.",
			press = taking(set_, id),
			facts = function()
				return { title = upper(card.name), words = card.text .. (card.seconds and ("  Lasts %d seconds."):format(card.seconds) or ""), side = { title = upper(r.name), lines = {
					have == math.huge and "Everyone's, and never runs out" or r.earned and (have > 0 and "Yours for good" or "Has to be earned") or ("You have %d: one is used up each time"):format(have),
				} } }
			end })
	end
end

pages.buy = Goods.BuyPage

pages.name = function(page)
	local put = picker(page, "NAME", 4, 52)
	page.below = 0
	for _, name in ipairs(Loadouts.NAMES) do
		put({ id = name, plain = true, text = upper(name), picked = name == classAt(shown).name, desc = "Call it that.", press = taking(setPart, shown, "name", name) })
	end
end

--=====================================================================
-- OPEN AND SHUT
--=====================================================================

function ClassMenu.IsOpen() return screen ~= nil and screen.showing end

-- Whether SELECT A CLASS is what is up.
function ClassMenu.Picking() return picking ~= nil end

function ClassMenu.Close()
	if not screen then return end
	local was = picking
	picking, State.pickingClass = nil, false
	screen:Hide()
	pcall(Input.SetModal, OWNER, false)
	if was then
		if not was.done then send("picking", was.set, false) end
		ClassMenu.Changed:Fire()
	end
end

local function up(name)
	send("get")
	if smithRemote then smithRemote:FireServer("presets") end
	screen:Corner("")
	screen:Show(name)
	screen:Focus("class" .. shown)
	pcall(Input.SetModal, OWNER, true)
end

function ClassMenu.Open(with)
	if with == false then
		-- (What it was over has gone. SELECT A CLASS is over the game.)
		if not picking then ClassMenu.Close() end
		return
	end
	if picking then ClassMenu.Close() end
	theme = type(with) == "table" and with or { look = "glacier" }
	set = theme.look == "zombies" and "zombies" or "mp"
	shown = mine[set].at
	up("main")
end

local menu = nil      -- the engine's (PlayerGui.menu)

-- `asked`: the server is waiting for it. `till`: until when.
function ClassMenu.Pick(of, till, asked)
	send("picking", of, true)
	if picking and picking.set == of and not picking.done then
		picking.till, picking.asked = till, picking.asked or asked
		return
	end
	picking = { set = of, till = till, asked = asked, menu = menu ~= nil and menu.Enabled, at = os.clock(), dead = not G.IsAlive(plr) }
	theme, set = { look = of == "zombies" and "zombies" or "glacier" }, of
	shown = mine[set].at
	State.pickingClass = true
	up("pick")
	ClassMenu.Changed:Fire()
end

local function loading()
	local gui = plr.PlayerGui:FindFirstChild("GlacierMapLoading")
	return gui ~= nil and gui.Enabled
end

-- Every frame it is up.
local function step()
	if not picking then return end
	local t = os.clock()
	if G.IsAlive(plr) then
		-- (Put back in, as a round starts. The body of before does not count.)
		if picking.dead then return ClassMenu.Close() end
	else
		picking.dead = true
	end
	if picking.done and t - picking.done > LINGER then return ClassMenu.Close() end
	local left = picking.till and picking.till - workspace:GetServerTimeNow()
	screen:Corner(picking.done and "GOING IN" or left and left < 100 and ("STARTS IN %d"):format(math.max(math.ceil(left), 0)) or "")
end

-- DEAD: the same button puts it up, and says so.
local function prompt(playerGui)
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.IgnoreGuiInset, gui.DisplayOrder, gui.Enabled = "GlacierClassPrompt", false, true, 7, false
	local button = Instance.new("TextButton")
	button.AnchorPoint, button.Position, button.Size = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0.66, 58), UDim2.fromOffset(320, 30)
	button.BackgroundTransparency, button.AutoButtonColor, button.Selectable = 1, false, false
	button.Font, button.TextSize, button.TextColor3 = Enum.Font.Oswald, 21, Color3.fromRGB(214, 214, 214)
	button.TextStrokeTransparency, button.Text = 0.6, ""
	button.Parent = gui
	gui.Parent = playerGui

	local function may()
		return plr:GetAttribute("ClassOn") ~= nil and not G.IsAlive(plr) and not screen.showing and not Input.IsModal() and not loading()
	end
	local function open()
		-- (After this press has been dealt with: on that screen the button is "edit".)
		task.defer(function()
			if may() then ClassMenu.Pick(plr:GetAttribute("ClassOn")) end
		end)
	end
	button.Activated:Connect(open)
	UserInputService.InputBegan:Connect(function(input, taken)
		if not taken and (input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.ButtonX) and may() and Press.Take(input) then open() end
	end)
	local last = 0
	RunService.Heartbeat:Connect(function()
		if os.clock() - last < 0.15 then return end
		last = os.clock()
		local on = may()
		if gui.Enabled ~= on then gui.Enabled = on end
		if not on then return end
		local touch = TouchHud.Using()
		local key = touch and "" or (Input.UsingPad() and ButtonIcons.Mark("buttonx") or "E") .. "   "
		ButtonIcons.Write(button, key .. "CHANGE CLASS")
	end)
end

local function alike(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return a == b end
	for k, v in pairs(a) do if not alike(v, b[k]) then return false end end
	for k in pairs(b) do if a[k] == nil then return false end end
	return true
end

function ClassMenu.Init()
	local playerGui = plr:WaitForChild("PlayerGui")
	screen = MenuScreen.new({
		-- Over the menus (49), under the gunsmith (60).
		name = "GlacierClassMenu", order = 52, pages = pages, step = step,
		onBack = function()
			-- (Between matches there is nothing behind it to go back to.)
			if picking and picking.asked and not picking.menu then return screen:Say("Pick a class to go in") end
			ClassMenu.Close()
		end,
		covered = function()
			-- (Nothing is picked by the press that brought it up, nor twice.)
			if picking and (picking.done or os.clock() - picking.at < 0.25 or loading()) then return true end
			local ok, smith = pcall(G.GunsmithOpen)
			return (ok and smith) or G.SettingsOpen()
		end,
	})
	local opener = Instance.new("BindableEvent")
	opener.Name = "Open"
	opener.Parent = screen.gui
	opener.Event:Connect(ClassMenu.Open)

	-- It goes when the menu it is over goes: but not one still to be picked
	-- from, which is over the game then. And the menu put up over that one is
	-- what they want instead.
	menu = playerGui:WaitForChild("menu")
	menu:GetPropertyChangedSignal("Enabled"):Connect(function()
		if menu.Enabled then
			if picking and not picking.menu then ClassMenu.Close() end
		elseif picking and picking.asked and not picking.done and not G.IsAlive(plr) then
			picking.menu = false
			screen:Refresh()
		else
			ClassMenu.Close()
		end
	end)
	prompt(playerGui)
	Config.OnChange("sv_class_banned", function() stock = nil end)
	MyCards.Changed.Event:Connect(function()
		if screen.showing and set == "zombies" then screen:Refresh() end
	end)
	-- (Bought, or their save has come in: what is theirs has changed.)
	local before = nil
	MyCareer.Changed.Event:Connect(function()
		stock = nil
		local now = #available().primary .. "." .. #available().secondary .. "." .. #available().melee .. "." .. #available().grenade .. "." .. MyCareer.Credits()
		if now == before then return end
		before = now
		if screen.showing then screen:Refresh() end
		ClassMenu.Changed:Fire()
	end)

	task.spawn(function()
		local remotes = ReplicatedStorage:WaitForChild("GlacierRemotes")
		remote = remotes:WaitForChild("GlacierClasses", 60)
		if not remote then return end
		remote.OnClientEvent:Connect(function(what, got, till)
			if what == "pick" then
				if got == "mp" or got == "zombies" then
					ClassMenu.Pick(got, till, true)
				elseif picking then
					picking.done = picking.done or os.clock()      -- (it knows)
					ClassMenu.Close()
				end
				return
			end
			if what ~= "classes" or type(got) ~= "table" then return end
			local fresh = { mp = Loadouts.Clean(got.mp), zombies = Loadouts.Clean(got.zombies, "zombies") }
			-- (An echo of a change of ours changes nothing on the screen.)
			if alike(fresh, mine) then return end
			mine = fresh
			if screen.showing then screen:Refresh() end
			ClassMenu.Changed:Fire()
		end)
		send("get")
	end)
	task.spawn(function()
		smithRemote = ReplicatedStorage:WaitForChild("GlacierRemotes"):WaitForChild("GunsmithRequest", 60)
		if not smithRemote then return end
		smithRemote.OnClientEvent:Connect(function(what, got)
			if what ~= "presets" or type(got) ~= "table" or alike(got, presets) then return end
			presets = got
			if screen.showing then screen:Refresh() end
			ClassMenu.Changed:Fire()
		end)
		smithRemote:FireServer("presets")
	end)
end

return ClassMenu
