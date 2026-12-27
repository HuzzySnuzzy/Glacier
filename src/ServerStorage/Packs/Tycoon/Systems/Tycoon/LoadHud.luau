-- ModuleScript: Tycoon/LoadHud -- what you are hauling, at the bottom of the screen, and
-- the clock of a blizzard at the top.
--
--   the row     a box for every piece you have room for, in its ice's colour, as full as
--               there is left of it; how many, what the lot would sell for now, and how long
--               until the first is gone. It is there while there is anything in it, and a
--               moment after it was sold: for how much, and how fresh
--   the guide   for somebody new: what to do next, until they have done it all once
--   the storm   BLIZZARD, and how long it has to go
--
-- It counts from TycoonLoad (Ice.Pack) and the clock: nothing is sent while it melts.

local Ice   = require(script.Parent:WaitForChild("Ice"))
local Rules = require(script.Parent:WaitForChild("Rules"))
local Look  = require(script.Parent:WaitForChild("Look"))
local Shapes = require(script.Parent:WaitForChild("Shapes"))

local LoadHud = {}
LoadHud.__index = LoadHud

local W, H = 440, 40            -- (a phone's place for it: TouchHud's `second`)
local ABOVE = 126               -- ...and on a monitor: clear of what you carry (Player/Hotbar)
local CELLS = 24
local STAYS = 3.2               -- seconds what it sold for is up
local SOON = 12                 -- seconds before the first piece goes that it is said in red
local WHITE = Color3.new(1, 1, 1)
local SLEDS = { Wood = "WOODEN SLED", Steel = "STEEL SLED", Insulated = "INSULATED SLED", Motor = "MOTOR SLED" }

-- kit: make, label, look (HudImages.Look), under (where the row hangs), top (the storm),
-- plr, clock (seconds, as the server's)
function LoadHud.New(kit)
	local self = setmetatable({ kit = kit, cells = {}, load = Ice.Load(0, 1), raw = nil, soldTill = 0, n = 0 }, LoadHud)
	local make, label = kit.make, kit.label
	local root = make("Frame", kit.under, { Name = "Load", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -ABOVE), Size = UDim2.fromOffset(W, H), BackgroundTransparency = 1, Visible = false })
	self.root, self.fit = root, make("UIScale", root, { Scale = 1 })
	kit.back(root, { Position = UDim2.fromOffset(-30, -10), Size = UDim2.fromOffset(W + 60, H + 22), ImageTransparency = 0.35 }).ZIndex = 0
	self.count = label(root, { Name = "Count", Position = UDim2.fromOffset(0, 20), Size = UDim2.fromOffset(150, 20), TextSize = 17, TextXAlignment = Enum.TextXAlignment.Left })
	self.soon = label(root, { Name = "Soon", Position = UDim2.fromOffset(110, 20), Size = UDim2.fromOffset(W - 220, 20), TextSize = 17 })
	self.worth = label(root, { Name = "Worth", Position = UDim2.fromOffset(W - 150, 19), Size = UDim2.fromOffset(150, 22), TextSize = 21, TextColor3 = Look.MONEY, TextXAlignment = Enum.TextXAlignment.Right })
	for i = 1, CELLS do
		local cell = make("Frame", root, { Name = "Piece" .. i, BackgroundColor3 = Color3.fromRGB(14, 20, 28), BackgroundTransparency = 0.45, BorderSizePixel = 0, Visible = false })
		make("UICorner", cell, { CornerRadius = UDim.new(0, 3) })
		local fill = make("Frame", cell, { Name = "Left", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.fromScale(1, 0), BorderSizePixel = 0 })
		make("UICorner", fill, { CornerRadius = UDim.new(0, 3) })
		-- (A light along its top: ice, not a battery.)
		make("Frame", fill, { Name = "Shine", Position = UDim2.fromOffset(2, 2), Size = UDim2.new(1, -4, 0, 2), BackgroundColor3 = WHITE, BackgroundTransparency = 0.45, BorderSizePixel = 0 })
		self.cells[i] = { frame = cell, fill = fill }
	end

	local guide = make("Frame", kit.under, { Name = "Guide", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -ABOVE - 56), Size = UDim2.fromOffset(W, 52), BackgroundTransparency = 1, Visible = false })
	self.guide, self.guideFit = guide, make("UIScale", guide, { Scale = 1 })
	kit.shade(guide)
	self.step = label(guide, { Name = "Step", Size = UDim2.new(1, 0, 0, 28), TextSize = 25, TextColor3 = Look.ICE })
	self.how = label(guide, { Name = "How", Position = UDim2.fromOffset(0, 27), Size = UDim2.new(1, 0, 0, 22), TextSize = 18, TextColor3 = kit.look.text })

	local storm = make("Frame", kit.top, { Name = "Storm", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 22), Size = UDim2.fromOffset(300, 44), BackgroundTransparency = 1, Visible = false })
	self.storm, self.stormFit = storm, make("UIScale", storm, { Scale = 1 })
	kit.back(storm, { Position = UDim2.fromOffset(-20, -8), Size = UDim2.fromOffset(340, 62), ImageTransparency = 0.35 }).ZIndex = 0
	self.stormText = label(storm, { Name = "Words", Size = UDim2.new(1, 0, 0, 30), TextSize = 28, TextColor3 = Look.STORM })
	self.stormUnder = label(storm, { Name = "Under", Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 0, 18), TextSize = 16, TextColor3 = kit.look.dim, Text = "COSMIC ICE IS OUT.  EVERYTHING MELTS HALF AS FAST" })
	return self
end

-- What they have now: { { tier, left } }, and seconds until the first of it is gone (nil: never).
function LoadHud:Now()
	local plr, now = self.kit.plr, self.kit.clock()
	local raw = plr:GetAttribute("TycoonLoad")
	if raw ~= self.raw then self.raw, self.load = raw, Ice.Unpack(raw) end
	local list = {}
	for _, it in ipairs(self.load.items) do
		local left = Ice.Left(it.tier, it.left, self.load.at, self.load.rate, now)
		if left > 0 then table.insert(list, { tier = it.tier, left = left }) end
	end
	local soon = Ice.Soonest(self.load)
	return list, soon and math.max(soon - now, 0) or nil, math.max(tonumber(plr:GetAttribute("TycoonCarry")) or 3, 1)
end

-- Sold: said in its place for a moment.
function LoadHud:Sold(n, worth, fresh)
	self.sold = { n = n, worth = worth, fresh = fresh }
	self.soldTill = os.clock() + STAYS
end

function LoadHud:drawLoad(list, soon, room)
	local sold = #list == 0 and os.clock() < self.soldTill and self.sold or nil
	self.root.Visible = #list > 0 or sold ~= nil
	if not self.root.Visible then return end
	local shown = math.min(math.max(room, #list), CELLS)
	if shown ~= self.n then
		self.n = shown
		local each = math.min((W - (shown - 1) * 3) / shown, 46)
		local from = (W - each * shown - 3 * (shown - 1)) / 2
		for i, c in ipairs(self.cells) do
			c.frame.Visible = i <= shown
			c.frame.Position, c.frame.Size = UDim2.fromOffset(from + (i - 1) * (each + 3), 0), UDim2.fromOffset(each, 18)
		end
	end
	for i = 1, shown do
		local it, c = list[i], self.cells[i]
		c.fill.Visible = it ~= nil
		if it then
			c.fill.Size = UDim2.fromScale(1, math.max(it.left, 0.12))
			local colour = Shapes.Mark(it.tier)
			-- (Nearly gone, it blinks.)
			c.fill.BackgroundTransparency = it.left < 0.2 and os.clock() * 3 % 1 < 0.5 and 0.55 or 0.05
			if c.tier ~= it.tier then c.tier, c.fill.BackgroundColor3 = it.tier, colour end
		end
	end
	if sold then
		self.count.Text = ("%d SOLD"):format(sold.n)
		self.soon.Text = ("%d%% FRESH"):format(math.floor(sold.fresh * 100 + 0.5))
		self.soon.TextColor3 = Look.ICE
		self.worth.Text = "+" .. Rules.Money(sold.worth)
		return
	end
	local worth = 0
	for _, it in ipairs(list) do worth += Ice.Worth(it.tier, it.left) end
	self.count.Text = ("%d OF %d%s"):format(#list, room, #list >= room and "  FULL" or "")
	self.worth.Text = Rules.Money(worth * (tonumber(self.kit.plr:GetAttribute("TycoonTimes")) or 1))
	if soon then
		self.soon.Text = ("ONE GONE IN %d S"):format(math.ceil(soon))
		self.soon.TextColor3 = soon < SOON and Look.DEAR or self.kit.look.text
	else
		self.soon.Text, self.soon.TextColor3 = "IT KEEPS", Look.ICE
	end
end

-- WHAT TO DO NEXT, for somebody new. `near`: a swing of theirs is at some ice ("reach"), or
-- they are not far from it ("near"), or it is too hard for them ("hard"); `cheapest`: the price
-- of the cheapest thing up for sale to them; `busy`: something else is said there.
function LoadHud:drawGuide(list, near, keys, cheapest, busy)
	local plr = self.kit.plr
	local sold = tonumber(plr:GetAttribute("TycoonSold")) or 0
	local built = tonumber(plr:GetAttribute("TycoonBuilt")) or 0
	local cash = tonumber(plr:GetAttribute("TycoonCash")) or 0
	local step, how
	if built <= 0 and (sold < 12 or cheapest) then
		if cheapest and cash >= cheapest and #list == 0 then
			step, how = "STEP ON A GREEN BUTTON", "It is yours for good, and the next ones come up"
		elseif #list > 0 and (#list >= 3 or not near) then
			step, how = "GET IT HOME BEFORE IT MELTS", "Into the hopper on your plot: just walk up to it"
		elseif near == "reach" then
			step, how = "SWING AT THE ICE", keys.swing .. ": a piece comes off, and into your arms"
		elseif near == "hard" then
			step, how = "THAT ICE IS TOO HARD", "Your pick breaks the pale ice, out on the glacier"
		elseif near then
			step, how = "RIGHT UP TO THE ICE", "It is outlined when your pick gets to it"
		elseif sold == 0 then
			step, how = "OUT TO THE GLACIER", "Out of your gate and straight on. " .. keys.zoom
		end
	end
	self.guide.Visible = step ~= nil and not busy
	if step and self.step.Text ~= step then self.step.Text = step end
	if step and self.how.Text ~= how then self.how.Text = how end
end

-- till: when the one that is blowing ends (game time); nil: none is.
function LoadHud:drawStorm(till)
	self.storm.Visible = till ~= nil
	if not till then return end
	local left = math.max(till - self.kit.clock(), 0)
	local words = ("BLIZZARD   %d:%02d"):format(math.floor(left / 60), math.floor(left % 60))
	if self.stormText.Text ~= words then self.stormText.Text = words end
end

-- For the counters of the instrument in the corner (Glacier.DPad's `show`).
function LoadHud:Counted()
	local list, soon, room = self:Now()
	local rounds = {}
	for i, it in ipairs(list) do rounds[i] = Shapes.Mark(it.tier) end
	local pick = math.clamp(tonumber(self.kit.plr:GetAttribute("TycoonPick")) or 1, 1, #Ice.PICKS)
	return {
		have = #list, of = room, name = Ice.PICKS[pick], rounds = rounds, round = "chunk",
		warn = #list > 0 and soon and soon < SOON and "low" or nil,
	}
end

function LoadHud:Sled() return SLEDS[self.kit.plr:GetAttribute("TycoonSled")] or "YOUR ARMS" end

function LoadHud:Layout(plan, TouchHud)
	if plan then
		TouchHud.Put(self.root, self.fit, plan.second)
		TouchHud.Put(self.guide, self.guideFit, plan.low)
		TouchHud.Put(self.storm, self.stormFit, plan.third)
		self.storm.Size, self.stormUnder.Visible, self.stormText.TextSize = UDim2.fromOffset(260, 22), false, 21
		self.stormText.Size = UDim2.fromScale(1, 1)
		return
	end
	for _, fit in ipairs({ self.fit, self.guideFit, self.stormFit }) do fit.Scale = 1 end
	self.root.AnchorPoint, self.root.Position = Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -ABOVE)
	self.guide.AnchorPoint, self.guide.Position = Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -ABOVE - 56)
	self.storm.AnchorPoint, self.storm.Position = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 22)
	self.storm.Size, self.stormUnder.Visible, self.stormText.TextSize = UDim2.fromOffset(300, 44), true, 28
	self.stormText.Size = UDim2.new(1, 0, 0, 30)
end

return LoadHud
