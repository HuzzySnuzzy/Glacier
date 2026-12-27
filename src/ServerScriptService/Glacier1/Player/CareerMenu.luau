-- ModuleScript: CareerMenu (client)
-- THE STORE AND THE BARRACKS (docs/CAREER.md), over whatever menu is up, for
-- a mouse, keys, a pad or a finger.
--
-- STORE: every weapon there is a class for, by its sort, and every camo that
-- is for sale, with what each costs. Pick one to see it closer, and buy it.
--
-- BARRACKS: your emblem and rank and how far it is to the next; what you
-- have done; PRESTIGE; the clan tag; every emblem there is; and ACCOUNT
-- RESET, asked twice.
--
--   Glacier.OpenCareer("store" or "barracks", theme)   theme.look, as
--                                                      Glacier.OpenClasses'
--   Glacier.CareerOpen()

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules      = ReplicatedStorage:WaitForChild("GlacierModules")
local Config       = require(Modules:WaitForChild("Config"))
local Career       = require(Modules:WaitForChild("Career"))
local Emblems      = require(Modules:WaitForChild("Emblems"))
local Gunsmith     = require(Modules:WaitForChild("Gunsmith"))
local ItemRegistry = require(Modules:WaitForChild("ItemRegistry"))
local Loadouts     = require(Modules:WaitForChild("Loadouts"))
local MenuScreen   = require(Modules:WaitForChild("MenuScreen"))
local OnlyFor      = require(Modules:WaitForChild("OnlyFor"))
local WeaponBars   = require(Modules:WaitForChild("WeaponBars"))
local G            = require(ReplicatedStorage:WaitForChild("Glacier"))
local Goods        = require(script.Parent:WaitForChild("Goods"))
local Input        = require(script.Parent:WaitForChild("Input"))
local MyCareer     = require(script.Parent:WaitForChild("MyCareer"))

local CareerMenu = {}

local plr = Players.LocalPlayer
local screen = nil
local theme = nil
local typing = nil                 -- the box a clan tag is typed in
local typedAt = -math.huge
local OWNER = "GlacierCareerMenu"
local GAP = Goods.GAP
local THINK = 5                    -- seconds before the last button of an account reset does anything
local LAPSE = 80                   -- and until it has to be asked for again

local function upper(s) return string.upper(tostring(s or "")) end
local words = Career.Words

local function dress(page, title, subtitle)
	page.title, page.subtitle = title, subtitle
	page.accent, page.backdrop = MenuScreen.Accent(theme and theme.look or "glacier"), "world"
end

-- The menu's own card: the emblem, the name as others see it, how far along.
function CareerMenu.Card()
	local r = MyCareer.Rank()
	if not r then return nil end
	return {
		mark = r, title = Emblems.Name(plr.DisplayName or plr.Name, r), bar = r.full and 1 or r.into / r.need,
		lines = {
			{ "Rank", r.name }, { "Prestige", r.prestige > 0 and tostring(r.prestige) or "None" },
			{ "XP", r.full and "Full" or ("%s / %s"):format(words(r.into), words(r.need)) },
			{ "K/D", Career.Ratio(MyCareer.Get().vs.k, MyCareer.Get().vs.d) },
			{ "Credits", words(MyCareer.Credits()) },
		},
	}
end

local pages = { buy = Goods.BuyPage }

--=====================================================================
-- THE STORE
--=====================================================================

-- What is on its shelves: { { key, label, goods = { { kind, name, cost, owned } } } }.
local function shelves()
	local out, by = {}, {}
	local function shelf(key, label)
		if not by[key] then
			by[key] = { key = key, label = label, goods = {} }
			table.insert(out, by[key])
		end
		return by[key].goods
	end
	local banned = Loadouts.Banned(Config.sv_class_banned)
	local all = Loadouts.Available(ItemRegistry.All(), function(class, stats)
		return banned[string.lower(class)] == true or ItemRegistry.Hidden(class) or not OnlyFor.Allows(plr, stats)
	end)
	local function add(goods, kind, name)
		local owned, cost = MyCareer.Owns(kind, name)
		table.insert(goods, { kind = kind, name = name, cost = cost or 0, owned = owned })
	end
	local guns, labels = {}, {}
	for _, part in ipairs({ "primary", "secondary" }) do
		for _, class in ipairs(all[part]) do
			local sort = Loadouts.SortOf(ItemRegistry.Stats(class) or {})
			guns[sort] = guns[sort] or {}
			table.insert(guns[sort], class)
		end
	end
	for _, s in ipairs(Loadouts.SORTS) do
		labels[s.key] = true
		if guns[s.key] then
			local goods = shelf(s.key, s.label)
			for _, class in ipairs(guns[s.key]) do add(goods, "gun", class) end
		end
	end
	for sort, list in pairs(guns) do
		if not labels[sort] then
			for _, class in ipairs(list) do add(shelf(sort, sort), "gun", class) end
		end
	end
	for _, part in ipairs({ { "melee", "Melee" }, { "grenade", "Grenades" } }) do
		for _, class in ipairs(all[part[1]]) do add(shelf(part[1], part[2]), "gun", class) end
	end
	for _, c in ipairs(Gunsmith.Camos()) do
		if Career.CamoPrice(c.def) and not Gunsmith.Hidden(c) and OnlyFor.Allows(plr, c.def) then add(shelf("camos", "Camos"), "camo", c.name) end
	end
	for _, s in ipairs(out) do
		-- (In the order they were in, where they cost the same.)
		for n, g in ipairs(s.goods) do g.at = n end
		table.sort(s.goods, function(a, b)
			if a.cost ~= b.cost then return a.cost < b.cost end
			return a.at < b.at
		end)
	end
	return out
end

-- The gun a camo is shown on.
local function rack()
	for _, class in ipairs({ "M4A1", "ak47" }) do
		if ItemRegistry.Stats(class) then return class end
	end
	return Loadouts.Available(ItemRegistry.All(), function(class) return ItemRegistry.Hidden(class) end).primary[1]
end

pages.store = function(page)
	dress(page, "STORE", "YOURS FOR GOOD, IN EVERY MODE")
	page.heading, page.below = "<  BACK", Goods.BELOW
	local all = shelves()
	local arg = page.arg
	local shelf = nil
	for _, s in ipairs(all) do if s.key == arg.shelf then shelf = s end end
	shelf = shelf or all[1]
	if not shelf then return end
	arg.shelf = shelf.key
	for n, s in ipairs(all) do
		local left = 0
		for _, g in ipairs(s.goods) do left += g.owned and 0 or 1 end
		local function look()
			if arg.shelf == s.key then return end
			arg.shelf = s.key
			screen:Refresh()
		end
		page:Box({ id = "shelf_" .. s.key, group = "shelves", current = s == shelf, plain = true, x = 0, y = (n - 1) * 46, w = 220, h = 40, size = 22,
			text = upper(s.label), note = left > 0 and tostring(left) or nil, desc = left > 0 and ("%d here to buy."):format(left) or "All of these are yours.", show = look, press = function()
				look()
				screen:Focus("first")
			end })
	end
	page.start = "shelf_" .. shelf.key
	local start = page.start
	local put = Goods.Grid(page, 4, 118, 220 + 24)
	local on = shelf.key == "camos" and rack() or nil
	for n, g in ipairs(shelf.goods) do
		local camo = g.kind == "camo" and Gunsmith.Camo(g.name)
		local label = camo and camo.label or Goods.NameOf(g.name)
		local price, colour = Goods.Price(g.kind, g.name)
		put({ id = n == 1 and "first" or g.kind .. "_" .. g.name, text = upper(label), size = 18, note = price or "YOURS", noteColor = colour,
			model = not camo and Goods.Dressed(g.name) or nil, image = camo and Goods.CamoPicture(g.name) or nil, glyph = label, glyphSize = 18,
			desc = not price and "It is yours." or "Pick it to buy it.",
			press = function()
				if not price then return screen:Say(upper(label) .. " is yours already") end
				screen:Open("buy", { kind = g.kind, name = g.name, on = on })
			end,
			facts = function()
				if camo then
					return { title = upper(label), words = (Goods.Moves(camo.def) and "It moves. " or "") .. "For every weapon you have.", model = on and Goods.Dressed(on, nil, g.name) or nil }
				end
				local stats = ItemRegistry.Stats(g.name)
				return { title = upper(label), words = Goods.WordsFor(g.name), bars = WeaponBars.Compare(stats, stats), model = Goods.Dressed(g.name) }
			end })
	end
	page.start = start
	page.goBack = function()
		local at = screen.items[screen.cursor]
		if at and at.group ~= "shelves" then return screen:Focus("shelf_" .. arg.shelf) end
		return false
	end
end

--=====================================================================
-- THE BARRACKS
--=====================================================================

local RECORD = {
	{ "PLAYERS KILLED", "kill" }, { "HEADSHOTS", "headshot", "npcHead" }, { "BOTS KILLED", "bot" }, { "ZOMBIES AND OTHER NPCS", "npc" }, { "ASSISTS", "assist" },
	{ "MATCHES PLAYED", "match" }, { "MATCHES WON", "win" }, { "ROUNDS SURVIVED", "round" },
}

local function count(list)
	local n = 0
	for _ in pairs(list or {}) do n += 1 end
	return n
end

pages.barracks = function(page)
	dress(page, "BARRACKS", upper(Emblems.Name(plr.DisplayName or plr.Name, MyCareer.Rank())))
	page.heading = "<  BACK"
	local c, r = MyCareer.Get(), MyCareer.Rank()
	if not r then
		page:Box({ id = "wait", plain = true, x = 0, y = 0, w = 420, h = 46, size = 22, text = "YOUR SAVE IS LOADING", desc = "It is here in a moment.", press = function() end })
		return
	end
	local lw = math.floor(math.min(page.w * 0.3, 420))
	local high = math.min(page.h, 560)
	page:Box({ id = "rank", still = true, x = 0, y = 0, w = lw, h = high - 100, head = r.prestige > 0 and "PRESTIGE " .. r.prestige or "NO PRESTIGE YET", mark = r, text = upper(r.name), size = 34,
		note = ("RANK %d OF %d"):format(r.rank, Career.Ranks()), bar = r.full and 1 or r.into / r.need })
	page:Box({ id = "xp", still = true, plain = true, x = 0, y = high - 92, w = lw, h = 42, size = 22, text = "XP", noteSize = 22,
		note = r.full and "FULL" or ("%s / %s"):format(words(r.into), words(r.need)) })
	page:Box({ id = "credits", still = true, plain = true, x = 0, y = high - 42, w = lw, h = 42, size = 22, text = "CREDITS", note = words(c.credits), noteSize = 22, noteColor = Goods.PRICE })

	local x, w = lw + 28, math.floor((page.w - lw - 28 * 2) * 0.46)
	local last = r.prestige >= Career.Prestiges()
	local lines = {
		{ "prestige", "PRESTIGE", r.full and not last and "READY" or last and "THE LAST" or nil, "Start the ranks again, one prestige up, with a new set of emblems.", function() screen:Open("prestige") end },
		{ "store", "STORE", nil, "Weapons and camos, for credits.", function() screen:Open("store", {}) end },
		{ "tag", "CLAN TAG", r.tag and "[" .. r.tag .. "]" or "NONE", "Up to four letters before your name.", function()
			local t = r.tag or ""
			screen:Open("tag", { letters = { string.sub(t, 1, 1), string.sub(t, 2, 2), string.sub(t, 3, 3), string.sub(t, 4, 4) } })
		end },
		{ "emblems", "EMBLEMS", ("%d OF %d"):format(r.prestige * Career.Ranks() + r.rank, (Career.Prestiges() + 1) * Career.Ranks()), "Every rank of every prestige.",
			function() screen:Open("emblems") end },
		{ "reset", "ACCOUNT RESET", nil, "Wipe all of it, and start as a new player. It asks you twice.", function() screen:Open("reset") end },
	}
	for n, l in ipairs(lines) do
		page:Box({ id = l[1], plain = true, x = x, y = (n - 1) * 62 + (n == #lines and 20 or 0), w = w, h = 54, size = 26, text = l[2], note = l[3], noteSize = 17,
			picked = l[1] == "prestige" and r.full and not last, desc = l[4], press = l[5] })
	end
	page.start = "prestige"

	local x1 = x + w + 28
	page:Box({ id = "record", still = true, plain = true, x = x1, y = 0, w = page.w - x1, h = 42, size = 20, text = "SERVICE RECORD", note = words(c.total) .. " XP IN ALL", noteSize = 17 })
	-- (K/D: against players and a match's bots, counted by CareerServer.)
	local record = { { "K/D RATIO", Career.Ratio(c.vs.k, c.vs.d) }, { "KILLS / DEATHS", ("%s / %s"):format(words(c.vs.k), words(c.vs.d)) } }
	for _, l in ipairs(RECORD) do table.insert(record, { l[1], words((c.count[l[2]] or 0) + (l[3] and c.count[l[3]] or 0)) }) end
	table.insert(record, { "WEAPONS BOUGHT", words(count(c.guns)) })
	table.insert(record, { "CAMOS BOUGHT", words(count(c.camos)) })
	for n, l in ipairs(record) do
		page:Box({ id = "record" .. n, still = true, plain = true, x = x1, y = 48 + (n - 1) * 39, w = page.w - x1, h = 34, size = 19, text = l[1], noteSize = 20, note = l[2] })
	end
end

-- Every emblem, a prestige a row.
pages.emblems = function(page)
	local r = MyCareer.Rank()
	page.title, page.heading, page.below = "EMBLEMS", "BACK", 74
	page.subtitle = "A ROW FOR EACH PRESTIGE"
	if not r then return end
	local across = Career.Ranks()
	local side = math.floor((page.w - 8 * (across - 1)) / across)
	for prestige = 0, Career.Prestiges() do
		for rank = 1, across do
			local mine = prestige == r.prestige and rank == r.rank
			local ahead = prestige > r.prestige or prestige == r.prestige and rank > r.rank
			local name = Career.RankName(prestige, rank)
			page:Box({ id = mine and "mine" or ("e%d_%d"):format(prestige, rank), x = (rank - 1) * (side + 8), y = prestige * (side + 8), w = side, h = side,
				mark = { rank = rank, prestige = prestige }, picked = mine, locked = ahead, desc = "",
				facts = function()
					return { title = upper(name), words = ("%s, rank %d.  %s XP to fill it.%s"):format(prestige > 0 and "Prestige " .. prestige or "No prestige", rank,
						words(Career.Need(prestige, rank)), mine and "  This is yours." or ahead and "" or "  Behind you.") }
				end })
		end
	end
	page.start = "mine"
end

pages.prestige = function(page)
	local r = MyCareer.Rank()
	page.title, page.heading = "PRESTIGE", "BACK"
	page.subtitle = "START THE RANKS AGAIN, ONE PRESTIGE UP"
	if not r then return end
	local top = r.prestige >= Career.Prestiges()
	local ready = r.full and not top
	local lw = math.floor((page.w * 0.5 - GAP) / 2)
	local high = math.min(page.h, 420)
	page:Box({ id = "now", still = true, x = 0, y = 0, w = lw, h = high, head = "NOW", mark = r, text = upper(r.name), size = 28 })
	if not top then
		page:Box({ id = "next", still = true, x = lw + GAP, y = 0, w = lw, h = high, head = "THEN", mark = { rank = 1, prestige = r.prestige + 1 }, text = "PRESTIGE " .. r.prestige + 1, size = 28 })
	end
	local x = lw * 2 + GAP + 28
	local w = page.w - x
	local about = top and { "THERE IS NOTHING ABOVE THIS ONE" } or {
		"YOUR RANK STARTS AGAIN AT " .. upper(Career.RankName(r.prestige + 1, 1)), "WEAPONS AND CAMOS YOU BOUGHT STAY YOURS", "WEAPON LEVELS STAY AS THEY ARE",
		("+%s CREDITS"):format(words(Career.Settings().prestige)),
	}
	for n, line in ipairs(about) do
		page:Box({ id = "about" .. n, still = true, plain = true, x = x, y = (n - 1) * 44, w = w, h = 38, size = 19, text = line })
	end
	local y = #about * 44 + 20
	local asking = MyCareer.Asking() == "prestige"
	page:Box({ id = "go", plain = true, x = x, y = y, w = w, h = 56, size = 26, picked = ready, disabled = not ready or asking,
		text = top and "THE LAST PRESTIGE" or asking and "ONE MOMENT" or "PRESTIGE", note = not r.full and not top and "RANK " .. r.rank .. " OF " .. Career.Ranks() or nil,
		why = top and "There is no prestige after this" or not r.full and ("Fill %s first"):format(Career.RankName(r.prestige, Career.Ranks())) or nil,
		desc = ready and "Your rank goes back to the first. This cannot be undone." or top and "" or ("When %s, the last rank, is full."):format(Career.RankName(r.prestige, Career.Ranks())),
		press = function()
			MyCareer.Prestige(function(ok, why)
				if not ok then screen:Say(upper(why), true) elseif screen:Current() == "prestige" then return screen:Back() end
				if screen.showing then screen:Refresh() end
			end)
			screen:Refresh()
		end })
	page:Box({ id = "no", plain = true, x = x, y = y + 64, w = w, h = 46, size = 22, text = "NOT NOW", desc = "Back to the barracks.", press = function() screen:Back() end })
	page.start = "no"
end

--=====================================================================
-- THE CLAN TAG: letter by letter, or typed
--=====================================================================

local LETTERS = { "" }
for c in string.gmatch("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789", ".") do table.insert(LETTERS, c) end

local function type_(arg)
	if typing then return end
	local box = Instance.new("TextBox")
	box.Name, box.AnchorPoint, box.Position, box.Size = "Tag", Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(360, 72)
	box.BackgroundColor3, box.BackgroundTransparency, box.BorderSizePixel = Color3.fromRGB(8, 8, 10), 0.05, 0
	box.TextColor3, box.TextSize, box.Font = Color3.fromRGB(240, 240, 240), 40, Enum.Font.Oswald
	box.PlaceholderText, box.Text, box.ClearTextOnFocus, box.ZIndex, box.Selectable = "FOUR LETTERS", table.concat(arg.letters), false, 9, false
	local line = Instance.new("UIStroke")
	line.Color, line.Thickness, line.ApplyStrokeMode = screen.accent, 2, Enum.ApplyStrokeMode.Border
	line.Parent = box
	box.Parent = screen.gui
	typing = box
	box:GetPropertyChangedSignal("Text"):Connect(function()
		local short = string.sub(string.gsub(box.Text, "[^%w]", ""), 1, Career.TAG)
		if short ~= box.Text then box.Text = short end
	end)
	box.FocusLost:Connect(function()
		if typing ~= box then return end
		for n = 1, Career.TAG do arg.letters[n] = string.sub(box.Text, n, n) end
		typing, typedAt = nil, os.clock()
		box:Destroy()
		if screen.showing then screen:Refresh() end
	end)
	-- (After the press that asked for it.)
	task.defer(function()
		if typing == box then box:CaptureFocus() end
	end)
end

local function wear(tag)
	MyCareer.SetTag(tag, function(ok, why)
		if ok then
			if screen:Current() == "tag" then screen:Back() end
			screen:Say(tag == "" and "No tag" or "Your tag is [" .. tag .. "]")
		else
			screen:Say("Not that one: " .. tostring(why), true)
		end
	end)
end

pages.tag = function(page)
	local letters = page.arg.letters
	page.title, page.heading, page.subtitle = "CLAN TAG", "BACK", "BEFORE YOUR NAME, FOR EVERYONE TO SEE"
	for n = 1, Career.TAG do
		page:Add({ text = "LETTER " .. n, value = letters[n] == "" and "-" or letters[n], desc = "Left and Right for another.", step = function(by)
			local at = table.find(LETTERS, string.upper(letters[n])) or 1
			letters[n] = LETTERS[(at - 1 + by) % #LETTERS + 1]
			screen:Refresh()
		end })
	end
	page:Add({ text = "TYPE IT", gap = true, desc = "With a keyboard, or the one on the screen.", press = function() type_(page.arg) end })
	local tag = table.concat(letters)
	page:Add({ text = "WEAR IT", value = tag ~= "" and "[" .. tag .. "]" or nil, disabled = tag == "", why = "It has no letters yet",
		desc = "Roblox's text filter has a look at it first.", press = function() wear(tag) end })
	page:Add({ text = "NO TAG", desc = "Only your name.", press = function() wear("") end })
	page:Back()
	local r = MyCareer.Rank()
	page.card = r and { mark = r, title = Emblems.Name(plr.DisplayName or plr.Name, { tag = tag ~= "" and tag or nil }), lines = { { "How your name looks to others." } } } or nil
end

--=====================================================================
-- ACCOUNT RESET
--=====================================================================

local GOES = {
	title = "WHAT GOES", lines = {
		{ "Rank, prestige and emblem", "Gone" }, { "Credits", "Gone" }, { "Weapons and camos bought", "Gone" }, { "Weapon levels", "Gone" },
		{ "Classes and gunsmith presets", "Gone" }, { "Clan tag and settings", "Gone" }, { "Progress in every pack", "Gone" },
		{ "It cannot be undone, by you or by anyone. You are taken out of the game, and come back as a new player." },
	},
}

pages.reset = function(page)
	page.title, page.heading, page.subtitle, page.card = "ACCOUNT RESET", "BACK", "EVERYTHING YOU HAVE HERE, WIPED", GOES
	page:Add({ text = "KEEP MY ACCOUNT", desc = "Nothing changes.", press = function() screen:Back() end })
	page:Add({ text = "RESET IT", gap = true, desc = "It asks once more before anything goes.", press = function()
		MyCareer.AskReset(function(code, seconds)
			if screen:Current() ~= "reset" then return end
			if not code then return screen:Say("Not now: " .. tostring(seconds), true) end
			screen:Open("sure", { code = code, from = os.clock() + math.max(tonumber(seconds) or 0, THINK), till = os.clock() + LAPSE })
		end)
	end })
end

pages.sure = function(page)
	local a = page.arg
	page.title, page.heading, page.subtitle, page.card = "ARE YOU SURE?", "BACK", "THIS WIPES EVERYTHING, FOR GOOD", GOES
	page:Add({ text = "NO, KEEP IT ALL", desc = "Nothing changes.", press = function() screen:Back("barracks") end })
	local left = math.ceil(a.from - os.clock())
	a.left = left
	page:Add({ text = a.sent and "WIPING" or "YES, WIPE IT ALL", value = left > 0 and tostring(left) or nil, gap = true, disabled = left > 0 or a.sent, why = not a.sent and "Read what goes first" or nil,
		desc = "Your account here starts again from nothing.", press = function()
			a.sent = true
			screen:Refresh()
			MyCareer.Reset(a.code, function(_, why)
				-- (Done, there is nobody here to be told.)
				if screen:Current() == "sure" then screen:Back("barracks") end
				screen:Say("Not reset: " .. tostring(why), true)
			end)
		end })
end

--=====================================================================
-- OPEN AND SHUT
--=====================================================================

function CareerMenu.IsOpen() return screen ~= nil and screen.showing end

function CareerMenu.Close()
	if not CareerMenu.IsOpen() then return end
	if typing then
		local box = typing
		typing = nil
		box:Destroy()
	end
	screen:Hide()
	pcall(Input.SetModal, OWNER, false)
end

function CareerMenu.Open(page, with)
	if page == false then return CareerMenu.Close() end
	if not MyCareer.On() then return end
	theme = type(with) == "table" and with or { look = "glacier" }
	screen:Show(page == "store" and "store" or "barracks", {})
	pcall(Input.SetModal, OWNER, true)
end

-- Every frame it is up.
local function step()
	screen:Corner(Goods.Credits())
	local name, arg = screen:Current()
	if name ~= "sure" then return end
	if os.clock() > arg.till and not arg.sent then
		screen:Back("barracks")
		screen:Say("Ask for it again", true)
	elseif arg.left ~= math.ceil(arg.from - os.clock()) and arg.left > 0 then
		screen:Refresh()
	end
end

function CareerMenu.Init()
	local playerGui = plr:WaitForChild("PlayerGui")
	screen = MenuScreen.new({
		-- With the class editor, which it is never up with.
		name = "GlacierCareerMenu", order = 52, pages = pages, step = step, onBack = CareerMenu.Close,
		covered = function()
			-- (Nor by the Enter that ended the typing.)
			return typing ~= nil or os.clock() - typedAt < 0.25 or G.SettingsOpen()
		end,
	})
	local opener = Instance.new("BindableEvent")
	opener.Name = "Open"
	opener.Parent = screen.gui
	opener.Event:Connect(CareerMenu.Open)
	-- It goes when the menu it is over goes.
	local menu = playerGui:WaitForChild("menu")
	menu:GetPropertyChangedSignal("Enabled"):Connect(CareerMenu.Close)
	MyCareer.Changed.Event:Connect(function()
		if not CareerMenu.IsOpen() then return end
		if not MyCareer.On() then return CareerMenu.Close() end
		screen:Refresh()
	end)
end

return CareerMenu
