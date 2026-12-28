-- ModuleScript: Tycoon/Pages -- the pack's own screens, in the engine's menu (MenuScreen):
--
--   WORKSHOP     a level at a time, or ten, or as many as the money is there for
--   REBIRTH      what it costs, and the ten buffs to pick from; one more page asks, and says
--                what goes and what stays
--   TRAVEL       home, and every outpost of yours; what the others cost and where they are
--   COLLECTION   the kinds of ice, the relics, the places: what you have and what is left
--
-- One press opens the one it was on last (X, the d-pad's up), a row along the top goes
-- between them. Nothing is decided here: it asks the server (TycoonEvent), and what is on
-- the page follows from the player's attributes (Growing), by the same sums as there.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules    = ReplicatedStorage:WaitForChild("GlacierModules")
local MenuScreen = require(Modules:WaitForChild("MenuScreen"))
local Growth     = require(script.Parent:WaitForChild("Growth"))
local Growing    = require(script.Parent:WaitForChild("Growing"))
local Ice        = require(script.Parent:WaitForChild("Ice"))
local Look       = require(script.Parent:WaitForChild("Look"))
local Rules      = require(script.Parent:WaitForChild("Rules"))
local Shapes     = require(script.Parent:WaitForChild("Shapes"))

local Pages = {}
Pages.__index = Pages

local OWNER = "TycoonPages"
local TABS = { { "works", "WORKSHOP" }, { "rebirth", "REBIRTH" }, { "travel", "TRAVEL" }, { "book", "COLLECTION" } }
local GAP, TOP = 12, 62            -- between two boxes; how far down the first are
local AMOUNTS = { { 1, "x1" }, { 10, "x10" }, { 0, "MAX" } }
local STEADY = 0.35                -- seconds before a press does something: not the one that opened it
local WHITE = Color3.new(1, 1, 1)

local function money(n) return Rules.Money(n) end

-- kit: G, plr, fire(op, ...), clock, world() (GoalHud's map), hauling(), alive()
function Pages.New(kit)
	local self = setmetatable({ kit = kit, amount = 1, tab = "works", live = {}, opened = -math.huge, sig = nil, acc = 0 }, Pages)
	local pages = {}
	for _, tab in ipairs(TABS) do
		pages[tab[1]] = function(page)
			self.live = {}
			page.title, page.accent, page.backdrop, page.skin, page.heading = tab[2], Look.ACCENT, "world", Look.Skin(), "<  BACK"
			self:tabs(page, tab[1])
			self[tab[1]](self, page)
		end
	end
	pages.sure = function(page) self:sure(page) end
	self.screen = MenuScreen.new({
		name = OWNER, order = 50, pages = pages, accent = Look.ACCENT, onBack = function() self:Close() end,
		covered = function() return kit.G.SettingsOpen() end,
	})
	-- (Over the main menu, that one waits.)
	self.screen.gui:SetAttribute("OverMenu", true)
	self.screen.gui:SetAttribute("Covers", true)
	return self
end

function Pages:IsOpen() return self.screen.showing == true end

function Pages:cash() return tonumber(self.kit.plr:GetAttribute("TycoonCash")) or 0 end
function Pages:state() return Growing.Of(self.kit.plr) end

function Pages:Open(tab)
	self.opened = os.clock()
	self.tab = tab or self.tab
	if self:IsOpen() then
		self.screen:Swap(self.tab)
	else
		self.screen:Show(self.tab)
		pcall(function() self.kit.G.Input.SetModal(OWNER, true) end)
	end
	self.sig = self:mark()
	self:Step(1)
end

function Pages:Close()
	if not self:IsOpen() then return end
	self.screen:Hide()
	pcall(function() self.kit.G.Input.SetModal(OWNER, false) end)
end

function Pages:Say(text, bad) if self:IsOpen() then self.screen:Say(text, bad) end end

-- What a page is built from, but the money: another, and it is built again.
function Pages:mark()
	local plr, out = self.kit.plr, {}
	for _, name in ipairs({ "TycoonRebirths", "TycoonBuffs", "TycoonRelics", "TycoonPosts", "TycoonFound", "TycoonSoldOf" }) do table.insert(out, tostring(plr:GetAttribute(name))) end
	return table.concat(out, ";")
end

-- Every frame, while there is a game: the figures on it go on counting where they are.
-- (Built again under a finger, a box would lose the press.)
function Pages:Step(dt)
	if not self:IsOpen() then return end
	self.acc += dt
	if self.acc < 0.15 then return end
	self.acc = 0
	self.screen:Corner(money(self:cash()))
	local sig = self:mark()
	if sig ~= self.sig and self.tab ~= "works" then
		self.sig = sig
		return self.screen:Refresh()
	end
	for _, fn in ipairs(self.live) do fn() end
end

--=====================================================================
-- PIECES OF A PAGE
--=====================================================================

local function text(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency, l.BorderSizePixel, l.Text = 1, 0, ""
	l.FontFace = Font.new(MenuScreen.FONT, Enum.FontWeight.Medium)
	l.TextColor3, l.TextXAlignment = WHITE, Enum.TextXAlignment.Left
	for k, v in pairs(props) do l[k] = v end
	l.Parent = parent
	return l
end

local function icon(parent, name, colour, x, y, side, dim)
	local i = Instance.new("ImageLabel")
	i.BackgroundTransparency, i.BorderSizePixel = 1, 0
	i.Position, i.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(side, side)
	Look.Icon(i, name, colour)
	i.ImageTransparency = dim or 0
	i.Parent = parent
	return i
end

local function set(inst, key, value) if inst[key] ~= value then inst[key] = value end end

function Pages:tabs(page, on)
	local w = math.min(math.floor((page.w - GAP * 3) / 4), 260)
	for i, tab in ipairs(TABS) do
		page:Box({
			id = "tab_" .. tab[1], plain = true, x = (i - 1) * (w + GAP), y = 0, w = w, h = 46, size = 24, text = tab[2], picked = tab[1] == on, group = "tabs", current = tab[1] == on,
			desc = ({ works = "Better at all of it, a level at a time.", rebirth = "Start over, for something that stays.", travel = "Home, and to your outposts.", book = "What you have found, and what is left to find." })[tab[1]],
			press = function() if tab[1] ~= on then self:Open(tab[1]) end end,
		})
	end
	page.start = "first"
	return w
end

-- How many boxes at least `least` wide go across, and how wide they are then.
local function across(page, least, most)
	local n = math.clamp(math.floor((page.w + GAP) / (least + GAP)), 1, most)
	return n, math.floor((page.w - GAP * (n - 1)) / n)
end

--=====================================================================
-- THE WORKSHOP
--=====================================================================

-- { n, cost }: what a press buys of it now.
function Pages:deal(key)
	local s = self:state()
	if self.amount == 0 then
		local n, cost = Growth.Afford(s, key, self:cash())
		if n > 0 then return n, cost end
		cost, n = Growth.Cost(s, key, 1)
		return n, cost
	end
	local cost, n = Growth.Cost(s, key, self.amount)
	return n, cost
end

function Pages:works(page)
	page.subtitle = "EVERY LEVEL HELPS, AND EACH IS DEARER THAN THE LAST. THEY GO WITH A REBIRTH"
	local n, w = across(page, 330, 4)
	local h = 178
	for i, a in ipairs(AMOUNTS) do
		page:Box({
			id = "amount" .. i, plain = true, x = (i - 1) * (110 + GAP), y = TOP, w = 110, h = 40, size = 22, text = a[2], picked = self.amount == a[1], group = "amounts",
			desc = a[1] == 0 and "As many levels as you have the money for." or a[1] == 1 and "One level at a time." or "Ten levels at a time.",
			press = function()
				self.amount = a[1]
				self.screen:Refresh()
			end,
		})
	end
	for i, u in ipairs(Growth.LEVELS) do
		local key = u.key
		page:Box({
			id = i == 1 and "first" or key, x = (i - 1) % n * (w + GAP), y = TOP + 52 + math.floor((i - 1) / n) * (h + GAP), w = w, h = h,
			desc = u.desc .. (u.doubles and " At level 10, 25, 50, 75, 100, 150 and 200 all of it doubles." or ""), keys = { pick = "buy" },
			draw = function(button) self:upgrade(button, u, w, h) end,
			press = function()
				if os.clock() - self.opened < STEADY then return end
				local many, cost = self:deal(key)
				if many < 1 then return self.screen:Say("THAT IS AS GOOD AS IT GETS") end
				if cost > self:cash() then return self.screen:Say(money(cost - self:cash()) .. " MORE TO GO", true) end
				self.kit.fire("level", key, self.amount)
			end,
		})
	end
end

-- One of them: its icon and level, what it does now, what it would then, its price.
function Pages:upgrade(button, u, w, h)
	local mark = icon(button, u.icon, Look.ACCENT, 14, 14, 52)
	text(button, { Position = UDim2.fromOffset(78, 10), Size = UDim2.fromOffset(w - 90, 32), Text = u.label, TextSize = 28, TextTruncate = Enum.TextTruncate.AtEnd })
	local level = text(button, { Name = "Level", Position = UDim2.fromOffset(78, 42), Size = UDim2.fromOffset(w - 90, 22), TextSize = 19, TextColor3 = Look.ACCENT })
	local now = text(button, { Name = "Now", Position = UDim2.fromOffset(16, 76), Size = UDim2.fromOffset(w - 32, 26), TextSize = 23 })
	local next_ = text(button, { Name = "Next", Position = UDim2.fromOffset(16, 102), Size = UDim2.fromOffset(w - 32, 22), TextSize = 18, TextColor3 = Look.MONEY })
	local price = text(button, { Name = "Price", Position = UDim2.fromOffset(16, h - 44), Size = UDim2.fromOffset(w - 32, 34), TextSize = 30 })
	local many = text(button, { Name = "Many", Position = UDim2.fromOffset(16, h - 40), Size = UDim2.fromOffset(w - 32, 28), TextSize = 20, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = Look.ICE })
	local track = Instance.new("Frame")
	track.Name, track.BorderSizePixel, track.BackgroundColor3, track.BackgroundTransparency = "Track", 0, WHITE, 0.85
	track.Position, track.Size = UDim2.new(0, 0, 1, -5), UDim2.new(1, 0, 0, 5)
	track.Parent = button
	local fill = Instance.new("Frame")
	fill.Name, fill.BorderSizePixel, fill.BackgroundColor3, fill.Size = "Fill", 0, Look.ACCENT, UDim2.fromScale(0, 1)
	fill.Parent = track
	local function draw()
		local s = self:state()
		local have = s.levels[u.key] or 0
		local n, cost = self:deal(u.key)
		local can = n > 0 and cost <= self:cash()
		local goal = u.doubles and Growth.NextMark(have) or nil
		set(level, "Text", n < 1 and ("LEVEL %d, THE LAST"):format(have) or goal and ("LEVEL %d     x2 AT %d"):format(have, goal) or ("LEVEL %d OF %d"):format(have, u.most))
		set(now, "Text", have > 0 and u.says(u.at(have)) or "NOTHING YET")
		set(next_, "Text", n > 0 and "THEN " .. u.says(u.at(have + n)) or "")
		set(price, "Text", n > 0 and money(cost) or "DONE")
		set(price, "TextColor3", n < 1 and Look.ICE or can and Look.MONEY or Look.DEAR)
		set(many, "Text", n > 1 and ("+%d LEVELS"):format(n) or "")
		set(mark, "ImageTransparency", (can or n < 1) and 0 or 0.45)
		local last = 0
		if goal then
			for l = have, 1, -1 do if Growth.Doubles(l) > Growth.Doubles(l - 1) then last = l break end end
		end
		set(fill, "Size", UDim2.fromScale(goal and (have - last) / (goal - last) or have / u.most, 1))
	end
	draw()
	table.insert(self.live, draw)
end

--=====================================================================
-- REBIRTH
--=====================================================================

function Pages:rebirth(page)
	local s = self:state()
	local price = Growth.Price(s.times)
	page.subtitle = s.times == 0 and "ALL OF IT, FOR A BUFF THAT IS YOURS FOR GOOD. AND ANOTHER, EVERY TIME" or ("REBORN %d TIME%s. THE NEXT ONE IS ANOTHER BUFF ON TOP"):format(s.times, s.times == 1 and "" or "S")
	page:Box({ id = "price", still = true, x = 0, y = TOP, w = page.w, h = 58, draw = function(button)
		local words = text(button, { Position = UDim2.fromOffset(16, 6), Size = UDim2.fromOffset(page.w - 32, 40), TextSize = 28 })
		text(button, { Position = UDim2.fromOffset(16, 6), Size = UDim2.fromOffset(page.w - 32, 40), TextSize = 19, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = Look.ICE,
			Text = page.w > 900 and ("EVERY REBIRTH IS ALSO +%d%% ON ALL YOU SELL, AND OPENS SOMEWHERE NEW"):format(Growth.EACH * 100) or "" })
		local fill = Instance.new("Frame")
		fill.Name, fill.BorderSizePixel, fill.Position = "Fill", 0, UDim2.new(0, 0, 1, -7)
		fill.Parent = button
		local function draw()
			local cash = self:cash()
			set(words, "Text", cash >= price and "READY: IT TAKES " .. money(price) or ("%s OF %s"):format(money(cash), money(price)))
			set(words, "TextColor3", cash >= price and Look.MONEY or WHITE)
			fill.BackgroundColor3, fill.Size = cash >= price and Look.MONEY or Look.ACCENT, UDim2.new(math.clamp(cash / price, 0, 1), 0, 0, 7)
		end
		draw()
		table.insert(self.live, draw)
	end })
	local n, w = across(page, 300, 5)
	local h = 158
	for i, b in ipairs(Growth.BUFFS) do
		local have = s.buffs[b.key] or 0
		local full = b.most and have >= b.most
		page:Box({
			id = i == 1 and "first" or b.key, x = (i - 1) % n * (w + GAP), y = TOP + 70 + math.floor((i - 1) / n) * (h + GAP), w = w, h = h, locked = full,
			keys = { pick = "pick this one" }, desc = full and "You have all there are of it." or "Pick it to be reborn with it. The next page asks first.",
			draw = function(button)
				icon(button, b.icon, have > 0 and Look.WARM or Look.ACCENT, 14, 12, 46, full and 0.5 or 0)
				text(button, { Position = UDim2.fromOffset(70, 8), Size = UDim2.fromOffset(w - 82, 30), Text = b.label, TextSize = 25, TextTruncate = Enum.TextTruncate.AtEnd })
				text(button, { Position = UDim2.fromOffset(70, 38), Size = UDim2.fromOffset(w - 82, 20), TextSize = 17, TextColor3 = have > 0 and Look.WARM or Look.ICE,
					Text = have > 0 and ("YOU HAVE %d%s"):format(have, b.most and " OF " .. b.most or "") or "NEW" })
				text(button, { Position = UDim2.fromOffset(16, 68), Size = UDim2.fromOffset(w - 32, 44), TextSize = 18, Text = b.each, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
				text(button, { Position = UDim2.fromOffset(16, h - 36), Size = UDim2.fromOffset(w - 32, 26), TextSize = 20, TextColor3 = Look.MONEY,
					Text = full and b.says(b.at(have)) or (have > 0 and "NOW " .. b.says(b.at(have)) or "THEN " .. b.says(b.at(1))), TextTruncate = Enum.TextTruncate.AtEnd })
			end,
			press = function()
				if os.clock() - self.opened < STEADY then return end
				if full then return self.screen:Say("YOU HAVE ALL OF THAT ONE", true) end
				if self:cash() < price then return self.screen:Say(money(price - self:cash()) .. " MORE TO GO", true) end
				self.screen:Open("sure", { key = b.key })
			end,
		})
	end
end

function Pages:sure(page)
	local b = Growth.Buff(page.arg.key)
	local s = self:state()
	local have = s.buffs[b.key] or 0
	page.title, page.subtitle, page.heading = "BE REBORN?", ("WITH %s, FOR GOOD"):format(b.label), "THIS CANNOT BE TAKEN BACK"
	local card = {
		title = b.label, icon = b.icon,
		lines = {
			{ "It gives you", b.says(b.at(have + 1)) },
			{ "And for being reborn", ("+%d%% on all you sell"):format(Growth.EACH * 100 * (s.times + 1)) },
			{ "This goes", "Money, workshop, plot" },
			{ "This stays", "Buffs, relics, outposts" },
		},
	}
	page:Add({ text = "NOT YET", desc = "Back to the buffs.", card = card, press = function() self.screen:Back() end })
	page:Add({
		text = "BE REBORN", gap = true, card = card, desc = "Your plot starts again from nothing, and goes up faster than it did.",
		press = function()
			if self:cash() < Growth.Price(s.times) then return self.screen:Say("THE MONEY IS NOT THERE", true) end
			self.kit.fire("rebirth", b.key)
			self:Close()
		end,
	})
end

--=====================================================================
-- TRAVEL
--=====================================================================

-- Their name without what everything is called: "THE ABYSS".
local function placed(z) return z and string.upper(z.label or z.area or "") or "OUT IN THE OPEN" end

function Pages:go(area)
	if os.clock() - self.opened < STEADY then return end
	if not self.kit.alive() then return self.screen:Say("NOT WHILE YOU ARE DOWN", true) end
	if self.kit.hauling() then return self.screen:Say("NOT WITH ICE IN HAND: THAT HAS TO BE RUN", true) end
	local wait_ = math.ceil((tonumber(self.kit.plr:GetAttribute("TycoonHomeAt")) or 0) - self.kit.clock())
	if wait_ > 0 then return self.screen:Say(("AGAIN IN %d S"):format(wait_), true) end
	if area == "home" then self.kit.fire("home") else self.kit.fire("travel", area) end
	self:Close()
	if self.kit.G.MenuOpen() then self.kit.G.CloseMenu() end
end

function Pages:travel(page)
	local s, w_ = self:state(), self.kit.world()
	page.subtitle = "AN OUTPOST BUYS YOUR ICE WHERE YOU BREAK IT, FOR A FIFTH LESS. IT IS YOURS THROUGH EVERY REBIRTH"
	local n, w = across(page, 300, 5)
	local h = 116
	local function box(i, item)
		item.x, item.y, item.w, item.h = (i - 1) % n * (w + GAP), TOP + math.floor((i - 1) / n) * (h + GAP), w, h
		local head, line, colour, sign, dim = item.name, item.line, item.colour, item.sign, item.dim
		item.draw = function(button)
			icon(button, sign, colour, 14, 14, 46, dim)
			text(button, { Position = UDim2.fromOffset(72, 12), Size = UDim2.fromOffset(w - 84, 50), Text = head, TextSize = 24, TextWrapped = true, TextTransparency = dim })
			text(button, { Position = UDim2.fromOffset(16, h - 38), Size = UDim2.fromOffset(w - 32, 26), Text = line, TextSize = 20, TextColor3 = colour })
		end
		page:Box(item)
	end
	box(1, { id = "first", name = "HOME", line = "YOUR PLOT", colour = Look.ICE, sign = "home", dim = 0, desc = "Back to your plot.", keys = { pick = "go" }, press = function() self:go("home") end })
	local posts = table.clone(w_.posts)
	table.sort(posts, function(a, b) return a.price < b.price end)
	for i, p in ipairs(posts) do
		local yours, times = s.posts[p.area] == true, p.zone and p.zone.times or 0
		local shut = times > s.times
		local price = Growth.Off(s, p.price)
		box(i + 1, {
			id = p.area, name = p.label, sign = yours and "pin" or shut and "lock" or "coin", dim = yours and 0 or 0.35, colour = yours and Look.MONEY or shut and Look.DEAR or Look.WARM,
			line = yours and "TRAVEL THERE" or shut and ("REBORN %d TIMES"):format(times) or money(price) .. " TO BUILD",
			desc = yours and "Yours. Your ice sells there, too." or shut and ("Behind a gate that opens once you have been reborn %d times."):format(times) or "Stand on the pad in front of it with the money, and it is built.",
			keys = yours and { pick = "go" } or nil,
			press = function() if yours then self:go(p.area) else self.screen:Say(shut and "THE GATE IS SHUT" or "NOT BUILT YET: WALK THERE", true) end end,
		})
	end
end

--=====================================================================
-- THE COLLECTION
--=====================================================================

function Pages:book(page)
	local s, map = self:state(), self.kit.world()
	local n, w = across(page, 168, 10)
	local h = 104
	local y, had, all, first = TOP, 0, 0, true
	local function part(title, list)
		local count = 0
		for _, it in ipairs(list) do if it.on then count += 1 end end
		had, all = had + count, all + #list
		page:Box({ id = "head_" .. title, still = true, plain = true, x = 0, y = y, w = page.w, h = 34, size = 22, text = title, note = ("%d OF %d"):format(count, #list), noteSize = 20, noteColor = count == #list and Look.MONEY or Look.ICE })
		y += 34 + 8
		for i, it in ipairs(list) do
			local colour = it.on and it.colour or Color3.fromRGB(96, 104, 116)
			page:Box({
				id = first and "first" or title .. i, x = (i - 1) % n * (w + GAP), y = y + math.floor((i - 1) / n) * (h + GAP), w = w, h = h, desc = it.desc, keys = { pick = "look" },
				draw = function(button)
					icon(button, it.on and it.icon or "lock", colour, 10, 10, 34, it.on and 0 or 0.4)
					text(button, { Position = UDim2.fromOffset(50, 10), Size = UDim2.fromOffset(w - 58, 34), Text = it.note or "", TextSize = 18, TextColor3 = colour, TextXAlignment = Enum.TextXAlignment.Right })
					text(button, { Position = UDim2.fromOffset(10, 50), Size = UDim2.fromOffset(w - 20, h - 56), Text = it.on and it.name or "?", TextSize = 19, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextTransparency = it.on and 0 or 0.4 })
				end,
				press = function() self.screen:Say(it.on and it.name or "NOT FOUND YET") end,
			})
			first = false
		end
		y += math.ceil(#list / n) * (h + GAP) + 10
	end
	local ices, relics, places = {}, {}, {}
	for _, tier in ipairs(Ice.ORDER) do
		local t, sold = Ice.Of(tier), s.sold[tier] or 0
		table.insert(ices, { on = sold > 0, name = t.label, icon = "flake", colour = Shapes.Mark(tier), note = sold > 0 and string.sub(money(sold), 2) .. " SOLD" or nil,
			desc = sold > 0 and ("%s: %s a piece before anything is done to it. It takes %s."):format(t.label, money(t.value), Ice.PickFor(tier)) or ("Sell a piece of it and it is in here. It takes %s."):format(Ice.PickFor(tier)) })
	end
	table.sort(map.relics, function(a, b) return a.number < b.number end)
	for _, r in ipairs(map.relics) do
		local on, z = s.relics[r.number] == true, r.zone
		table.insert(relics, { on = on, name = string.upper(r.label), icon = "star", colour = Look.WARM, note = on and ("+%d%%"):format(Growth.RELIC * 100) or nil,
			desc = on and ("%s: all you sell is worth %d%% more, for good."):format(string.upper(r.label), Growth.RELIC * 100)
				or (z and not s.found[z.area] and "Somewhere you have not been yet." or "It is lying about somewhere: " .. placed(z) .. ".") })
	end
	local zones = {}
	for _, z in ipairs(map.zones) do if z.area then table.insert(zones, z) end end
	table.sort(zones, function(a, b) return a.times ~= b.times and a.times < b.times or a.times == b.times and a.area < b.area end)
	for _, z in ipairs(zones) do
		local on = s.found[z.area] == true
		table.insert(places, { on = on, name = placed(z), icon = "pin", colour = Look.ACCENT, note = not on and z.times > 0 and ("REBORN %d"):format(z.times) or nil,
			desc = on and placed(z) .. (z.melt == 0 and ". Nothing melts there." or z.melt < 1 and ". Ice lasts longer there." or z.melt > 1 and ". Ice melts faster there." or ".")
				or z.times > s.times and ("Open to whoever has been reborn %d times."):format(z.times) or "Somewhere out there, and open to you." })
	end
	part("ICE", ices)
	part("RELICS", relics)
	part("PLACES", places)
	page.subtitle = ("%d OF %d FOUND"):format(had, all)
end

return Pages
