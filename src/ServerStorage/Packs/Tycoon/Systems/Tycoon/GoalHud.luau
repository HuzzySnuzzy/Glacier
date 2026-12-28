-- ModuleScript: Tycoon/GoalHud -- what to do next, and which way that is.
--
--   the goal     under the minimap: what it is, how, how far along, what it pays; what is in
--                the way of it (what to buy first, how much more money it takes, which key)
--   the order    under that: so many pieces of some ice, for whom, for how much
--   the marker   in the world, over where it is: held at the edge of the screen, with an
--                arrow, while you look elsewhere; and the same on the minimap
--   a lode       a second marker, for as long as a motherlode lasts
--
-- Where it points follows from what you have: at the ice until there is enough of it, then
-- at the hopper (or an outpost of yours, if that is a lot nearer); while something still
-- has to be paid for, at what earns best. The goals are Goals'; which one you are on is
-- the server's to say (Growing.Goal).

local CollectionService = game:GetService("CollectionService")

local Goals   = require(script.Parent:WaitForChild("Goals"))
local Growth  = require(script.Parent:WaitForChild("Growth"))
local Growing = require(script.Parent:WaitForChild("Growing"))
local Ice     = require(script.Parent:WaitForChild("Ice"))
local Look    = require(script.Parent:WaitForChild("Look"))
local Read    = require(script.Parent:WaitForChild("Read"))
local Rules   = require(script.Parent:WaitForChild("Rules"))
local Shapes  = require(script.Parent:WaitForChild("Shapes"))

local GoalHud = {}
GoalHud.__index = GoalHud

local W = 300
local EVERY = 0.4            -- seconds between two looks at where it is
local CLOSE = 14             -- studs: right by it, the marker all but goes
local RELIC_NEAR = 60        -- ...and from here on a relic has one at all
local FEET = 18              -- studs a second, for whether the ice will last
local WHITE, DARK = Color3.new(1, 1, 1), Color3.fromRGB(10, 16, 24)

local function flat(a, b) return math.sqrt((a.X - b.X) ^ 2 + (a.Z - b.Z) ^ 2) end
local function vec(p) return Vector3.new(p.x, p.y, p.z) end
local function put(inst, key, value) if inst[key] ~= value then inst[key] = value end end

--=====================================================================
-- ON THE SCREEN
--=====================================================================

-- kit: make, label, shade, look (HudImages.Look), plr, clock, key(command) -> its name,
-- side (what the words hang in), over (a ScreenGui, edge to edge, for the markers),
-- mark (Glacier.MinimapMark)
function GoalHud.New(kit)
	local self = setmetatable({ kit = kit, looked = 0, marks = {}, world = nil, worldAt = -math.huge }, GoalHud)
	local make, label = kit.make, kit.label
	local root = make("Frame", kit.side, { Name = "Goal", Position = UDim2.fromOffset(20, 300), Size = UDim2.fromOffset(W, 190), BackgroundTransparency = 1, Visible = false })
	self.root, self.fit = root, make("UIScale", root, { Scale = 1 })
	local function panel(name, y, h, accent)
		local f = make("Frame", root, { Name = name, Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(W, h), BackgroundColor3 = DARK, BackgroundTransparency = 0.35, BorderSizePixel = 0 })
		make("UICorner", f, { CornerRadius = UDim.new(0, 5) })
		local edge = make("Frame", f, { Name = "Edge", Size = UDim2.new(0, 3, 1, 0), BackgroundColor3 = accent, BorderSizePixel = 0 })
		make("UICorner", edge, { CornerRadius = UDim.new(0, 2) })
		return f
	end
	local function line(f, name, y, h, size, props)
		local l = label(f, { Name = name, Position = UDim2.fromOffset(12, y), Size = UDim2.fromOffset(W - 22, h), TextSize = size, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, TextStrokeTransparency = 0.75 })
		for k, v in pairs(props or {}) do l[k] = v end
		return l
	end
	local function bar(f, y, colour)
		local back = make("Frame", f, { Name = "Bar", Position = UDim2.fromOffset(12, y), Size = UDim2.fromOffset(W - 74, 6), BackgroundColor3 = WHITE, BackgroundTransparency = 0.82, BorderSizePixel = 0 })
		make("UICorner", back, { CornerRadius = UDim.new(0, 3) })
		local fill = make("Frame", back, { Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = colour, BorderSizePixel = 0 })
		make("UICorner", fill, { CornerRadius = UDim.new(0, 3) })
		return back, fill
	end
	local goal = panel("Next", 0, 108, Look.ACCENT)
	self.goal = goal
	self.title = line(goal, "Title", 5, 24, 21, { TextColor3 = Look.ACCENT, Size = UDim2.fromOffset(W - 88, 24), TextScaled = false })
	self.pays = line(goal, "Pays", 6, 22, 18, { TextColor3 = Look.MONEY, TextXAlignment = Enum.TextXAlignment.Right })
	self.how = line(goal, "How", 29, 36, 16, { TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextTruncate = Enum.TextTruncate.None })
	self.now = line(goal, "Now", 66, 18, 16, { TextColor3 = kit.look.key })
	self.bar, self.fill = bar(goal, 92, Look.ACCENT)
	self.count = line(goal, "Count", 84, 20, 16, { TextXAlignment = Enum.TextXAlignment.Right })
	local order = panel("Order", 114, 46, Look.WARM)
	self.order = order
	self.buyer = line(order, "Buyer", 3, 22, 17, { TextColor3 = Look.WARM, Size = UDim2.fromOffset(W - 88, 22) })
	self.orderPays = line(order, "Pays", 3, 22, 17, { TextColor3 = Look.MONEY, TextXAlignment = Enum.TextXAlignment.Right })
	self.orderBar, self.orderFill = bar(order, 32, Look.WARM)
	self.orderCount = line(order, "Count", 24, 20, 15, { TextXAlignment = Enum.TextXAlignment.Right })
	self.marks.goal, self.marks.lode = self:marker("Goal"), self:marker("Lode")
	return self
end

-- A diamond with an icon in it, how far it is under that, and an arrow beside it.
function GoalHud:marker(name)
	local make, label = self.kit.make, self.kit.label
	local f = make("Frame", self.kit.over, { Name = name .. "Marker", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(38, 38), BackgroundTransparency = 1, Visible = false })
	local plate = make("Frame", f, { Name = "Plate", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(30, 30), Rotation = 45, BackgroundColor3 = DARK, BackgroundTransparency = 0.25, BorderSizePixel = 0 })
	make("UICorner", plate, { CornerRadius = UDim.new(0, 4) })
	local m = { frame = f, plate = plate, rim = make("UIStroke", plate, { Thickness = 2, Color = Look.ACCENT }) }
	m.icon = make("ImageLabel", f, { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(24, 24), BackgroundTransparency = 1 })
	m.words = label(f, { Name = "Far", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 5), Size = UDim2.fromOffset(180, 18), TextSize = 16, TextStrokeTransparency = 0.3 })
	-- (Its own holder turns: the arrow stands off the plate, whichever way that is.)
	m.turn = make("Frame", f, { Name = "Way", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(76, 76), BackgroundTransparency = 1, Visible = false })
	m.tip = make("Frame", m.turn, { Name = "Tip", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 4), Size = UDim2.fromOffset(11, 11), Rotation = 45, BackgroundColor3 = Look.ACCENT, BorderSizePixel = 0 })
	return m
end

function GoalHud:Layout(plan, TouchHud)
	self.small = plan ~= nil
	local n = self.small
	for _, inst in ipairs({ self.how, self.pays, self.count, self.goal.Edge }) do inst.Visible = not n end
	self.goal.Size = UDim2.fromOffset(W, n and 46 or 108)
	self.now.Position = UDim2.fromOffset(12, n and 24 or 66)
	self.title.Size = UDim2.fromOffset(n and W - 22 or W - 88, n and 22 or 24)
	self.title.Position = UDim2.fromOffset(12, n and 2 or 5)
	self.bar.Position, self.bar.Size = UDim2.fromOffset(12, n and 41 or 92), UDim2.fromOffset(n and W - 24 or W - 74, n and 3 or 6)
	local middle = n and Enum.TextXAlignment.Center or Enum.TextXAlignment.Left
	self.title.TextXAlignment, self.now.TextXAlignment = middle, middle
	if n then
		-- (At the top, in the middle, over what has just happened.)
		local by = 0.52 * plan.k
		TouchHud.Put(self.root, self.fit, { middle = plan.news.middle, x = plan.news.x, y = plan.news.y - 25 * plan.k, scale = by })
		return
	end
	self.fit.Scale = 1
	self.root.AnchorPoint, self.root.Position = Vector2.zero, UDim2.fromOffset(20, (tonumber(self.kit.plr:GetAttribute("GlacierMinimap")) or 64) + 12)
end

--=====================================================================
-- WHERE THINGS ARE
--=====================================================================

-- What of the map does not move, looked at again now and then (it may still be coming in).
function GoalHud:map(t)
	if self.world and t - self.worldAt < 3 then return self.world end
	self.worldAt = t
	local w = { zones = {}, posts = {}, relics = {}, gates = {} }
	local function each(tag, into, read)
		for _, inst in ipairs(CollectionService:GetTagged(tag)) do
			if inst:IsDescendantOf(workspace) then table.insert(into, read(inst)) end
		end
	end
	each("tycoon_zone", w.zones, Read.Zone)
	table.sort(w.zones, function(a, b) return a.big < b.big end)
	each("tycoon_post", w.posts, Read.Post)
	each("tycoon_relic", w.relics, Read.Relic)
	each("tycoon_gate", w.gates, Read.Gate)
	for _, list in ipairs({ w.posts, w.relics }) do
		for _, one in ipairs(list) do one.zone = Read.ZoneAt(w.zones, one.at) end
	end
	self.world = w
	return w
end

local function timesOf(one) return one.zone and one.zone.times or 0 end

-- Ice to break: of one kind (the nearest of it), or of any (what earns best, near home).
function GoalHud:find(c, tier)
	local best, most = nil, nil
	for inst, node in pairs(c.nodes) do
		local n = node.spot
		if n and inst.Parent then
			if node.times == nil then
				local z = Read.ZoneAt(c.world.zones, n)
				node.times = z and z.times or 0
			end
			local kind = Ice.Tier(inst:GetAttribute("Tier"))
			local t = Ice.Of(kind)
			if (tier == nil or kind == tier) and (tonumber(inst:GetAttribute("Left")) or 1) > 0 and node.times <= c.state.times and (tier or t.pick <= c.pick) then
				local at = Vector3.new(n.x, n.y, n.z)
				local far = flat(at, c.me)
				-- (The one it is at already has to be beaten by a bit: no hopping to and fro.)
				local keep = inst == self.digAt and 1.35 or 1
				local score = keep * (tier and 1 / (far + 20) or t.value / (flat(at, c.home or c.me) + 80) / (far + 200))
				if not most or score > most then best, most = { inst = inst, at = at, tier = kind }, score end
			end
		end
	end
	return best
end

-- Where a load goes: home, or an outpost of theirs if that is a lot nearer.
function GoalHud:sell(c)
	local at, near, name = c.home, c.home and flat(c.home, c.me) or math.huge, "SELL IT AT HOME"
	for _, p in ipairs(c.world.posts) do
		if c.state.posts[p.area] then
			local pad = vec(p.box.at)
			local far = flat(pad, c.me)
			if far * 2.5 < near then at, near, name = pad, far * 2.5, "SELL IT AT YOUR OUTPOST" end
		end
	end
	return at, near, name
end

-- Dig, and carry it off: `tier` (nil: whatever pays), until they have `enough`.
function GoalHud:dig(c, tier, enough)
	local n = 0
	for _, it in ipairs(c.list) do if tier == nil or it.tier == tier then n += 1 end end
	if #c.list > 0 then
		local at, far, name = self:sell(c)
		if at and (#c.list >= c.room or n > 0 and n >= (enough or math.huge) or c.soon and c.soon < far / FEET + 7) then
			self.digAt = nil
			return { at = at, icon = "coin", colour = Look.MONEY, letter = "$" }, name
		end
	end
	local ice = self:find(c, tier)
	self.digAt = ice and ice.inst or nil
	if ice then return { at = ice.at, icon = "pick", colour = Shapes.Mark(ice.tier), letter = "" }, nil end
	if tier == "mythic" then return nil, "IT COMES WITH THE NEXT BLIZZARD" end
	return nil, tier and "IT IS GROWING BACK" or nil
end

-- Not enough money yet: to what earns it, and how much is still missing.
function GoalHud:save(c, price, what)
	local target, line = self:dig(c, nil)
	return target, line or ("%s%s OF %s"):format(what and what .. "  " or "SAVE UP  ", Rules.Money(c.cash), Rules.Money(price))
end

local function warmth(far) return far < RELIC_NEAR and "RIGHT HERE" or far < 140 and "HOT" or far < 320 and "WARM" or "COLD" end

-- { at, icon, colour, letter } or nil, and what is in the way (nil: nothing is).
function GoalHud:aim(goal, left, c)
	local kind, what = string.match(goal.at or "", "^(%a+):?(.*)$")
	if kind == "ice" then return self:dig(c, goal.kind == "sold" and goal.what or nil, left) end
	if kind == "hopper" then return self:dig(c, nil, left) end
	if kind == "button" then
		local found, cheap = nil, nil
		for _, b in ipairs(c.buttons) do
			if table.find(b.buys, what) then found = b end
			if not cheap or b.cost < cheap.cost then cheap = b end
		end
		local b = found or cheap
		if not b then return self:dig(c, nil) end
		if c.cash >= b.cost then
			return { at = vec(Read.Box(b.inst).at), icon = "arrow", colour = Look.MONEY, letter = "!" }, not found and "FIRST: " .. b.label or nil
		end
		return self:save(c, b.cost, not found and b.label or nil)
	end
	if kind == "area" then
		local zone, gate
		for _, z in ipairs(c.world.zones) do if z.area == what then zone = z end end
		for _, g in ipairs(c.world.gates) do if g.area == what then gate = g end end
		if not zone then return nil, nil end
		if zone.times > c.state.times then return nil, ("OPEN TO WHOEVER IS REBORN %d TIMES"):format(zone.times) end
		-- (Through its door, if it has one.)
		if gate and flat(vec(gate.box.at), c.me) > 18 then return { at = vec(gate.box.at), icon = "arrow", colour = Look.ACCENT, letter = "?" } end
		local b = zone.box
		return { at = Vector3.new(b.at.x, b.at.y - b.size.y / 2 + 8, b.at.z), icon = "arrow", colour = Look.ACCENT, letter = "?" }
	end
	if kind == "relic" then
		local best, near = nil, math.huge
		for _, r in ipairs(c.world.relics) do
			if not c.state.relics[r.number] and timesOf(r) <= c.state.times then
				local far = flat(vec(r.at), c.me)
				if far < near then best, near = r, far end
			end
		end
		if not best then return nil, "THE REST ARE BEHIND GATES. BE REBORN" end
		local z = best.zone
		local where = z and (c.state.found[z.area] and "IN THE " .. string.gsub(z.label or "", "^THE ", "") or "SOMEWHERE NEW") or "OUT IN THE OPEN"
		return near < RELIC_NEAR and { at = vec(best.at), icon = "star", colour = Look.WARM, letter = "*" } or nil, warmth(near) .. "    " .. where
	end
	if kind == "post" then
		local best, near = nil, math.huge
		for _, p in ipairs(c.world.posts) do
			if not c.state.posts[p.area] and timesOf(p) <= c.state.times then
				local far = p.price + flat(vec(p.at), c.me) / 1e6        -- (the cheapest first)
				if far < near then best, near = p, far end
			end
		end
		if not best then return nil, "THE REST ARE BEHIND GATES. BE REBORN" end
		local price = Growth.Off(c.state, best.price)
		if c.cash < price then return self:save(c, price) end
		return { at = vec(best.box.at), icon = "home", colour = Look.MONEY, letter = "!" }, best.label
	end
	if kind == "page" then
		local price = 0
		if goal.kind == "level" then price = Growth.Cost(c.state, goal.what, 1) elseif goal.kind == "times" then price = Growth.Price(c.state.times) end
		if c.cash < price then return self:save(c, price) end
		local key = self.kit.key("tycoon_book")
		return nil, (key and key .. "  " or "") .. (what == "rebirth" and "THEN REBIRTH" or "OPENS THE WORKSHOP")
	end
	return nil, nil
end

--=====================================================================
-- NOW
--=====================================================================

local function pointAt(m, target, words)
	m.at, m.name = target and target.at or nil, words
	if not target then return end
	if m.shown ~= target.icon or m.colour ~= target.colour then
		m.shown, m.colour = target.icon, target.colour
		m.rim.Color, m.tip.BackgroundColor3, m.words.TextColor3 = target.colour, target.colour, target.colour
		Look.Icon(m.icon, target.icon, WHITE)
	end
end

-- c: { me (Vector3 or nil), plot, home (the hopper's place), nodes (Haul's), list, soon, room,
-- cash, pick, game (TycoonGame) }
function GoalHud:Look(c)
	local plr, t = self.kit.plr, os.clock()
	local goal, order = Growing.Goal(plr), Growing.Order(plr)
	local g = goal and Goals.Get(goal.key)
	self.root.Visible = c.plot ~= nil and (g ~= nil or order ~= nil)
	self.goal.Visible = g ~= nil or self.small == true
	c.state, c.world = Growing.Of(plr), self:map(t)
	c.buttons = {}
	for _, inst in ipairs(c.plot and CollectionService:GetTagged("tycoon_button") or {}) do
		if inst:IsDescendantOf(c.plot) then
			local b = Read.Button(inst)
			b.cost = Growth.Off(c.state, b.price)
			if b.times <= c.state.times then table.insert(c.buttons, b) end
		end
	end
	local target, line = nil, nil
	if c.me and c.plot then
		if g then
			target, line = self:aim(g, goal.of - goal.n, c)
		elseif order then
			target, line = self:dig(c, order.tier, order.of - order.n)
		end
	end
	pointAt(self.marks.goal, target)
	self.kit.mark("tycoon_goal", target and target.at or nil, target and target.colour or nil, target and target.letter or nil)

	if g then
		put(self.title, "Text", g.title)
		put(self.how, "Text", g.how)
		put(self.pays, "Text", "+" .. Rules.Money(goal.pays))
		put(self.now, "Text", line or self.small and g.how or "")
		put(self.fill, "Size", UDim2.fromScale(math.clamp(goal.n / goal.of, 0, 1), 1))
		put(self.count, "Text", goal.of > 1 and ("%d / %d"):format(goal.n, goal.of) or "")
	elseif order and self.small then
		put(self.title, "Text", ("%s: %d / %d"):format(Ice.Of(order.tier).label, order.n, order.of))
		put(self.now, "Text", line or order.buyer)
		put(self.fill, "Size", UDim2.fromScale(math.clamp(order.n / order.of, 0, 1), 1))
	end
	self.order.Visible = order ~= nil and not self.small
	if order then
		self.order.Position = UDim2.fromOffset(0, g and 114 or 0)
		put(self.buyer, "Text", "ORDER: " .. order.buyer)
		put(self.orderPays, "Text", "+" .. Rules.Money(order.pays))
		put(self.orderFill, "Size", UDim2.fromScale(math.clamp(order.n / order.of, 0, 1), 1))
		put(self.orderCount, "Text", ("%d / %d"):format(order.n, order.of))
	end

	-- The motherlode, for whoever may dig there.
	local lode, till = c.game:GetAttribute("LodeAt"), tonumber(c.game:GetAttribute("LodeTill")) or 0
	local tier = Ice.Tier(c.game:GetAttribute("LodeTier"))
	local on = typeof(lode) == "Vector3" and till > self.kit.clock() and (tonumber(c.game:GetAttribute("LodeTimes")) or 0) <= c.state.times and Ice.Of(tier).pick <= c.pick
	pointAt(self.marks.lode, on and { at = lode, icon = "star", colour = Look.WARM } or nil)
	self.lodeTill = on and till or nil
	self.kit.mark("tycoon_lode", on and lode or nil, Look.WARM, "x2")
	self.target, self.line = target, line
end

-- Every frame: the markers where they are on the screen by now.
function GoalHud:Step(dt, camera, me, c)
	self.looked -= dt
	if self.looked <= 0 then
		self.looked = EVERY
		self:Look(c())
	end
	local size = camera.ViewportSize
	for key, m in pairs(self.marks) do
		local at = me and m.at
		m.frame.Visible = at ~= nil
		if at then
			local over = at + Vector3.new(0, key == "lode" and 9 or 6, 0)
			local far = (at - me).Magnitude
			local side = self.small and 34 or 70
			local top, low = self.small and 60 or 96, self.small and 84 or 210
			local p = camera:WorldToViewportPoint(over)
			local x, y, held = p.X, p.Y, false
			if p.Z <= 0 or x < side or x > size.X - side or y < top or y > size.Y - low then
				-- OUT OF SIGHT: at the edge, the way you would have to turn.
				held = true
				local v = camera.CFrame:PointToObjectSpace(over)
				local dx, dy = v.X, -v.Y
				if v.Z > 0 then dy = math.max(dy, 0) + v.Z * 0.35 else dy = dy * size.X / size.Y end
				local long = math.max(math.sqrt(dx * dx + dy * dy), 1e-3)
				dx, dy = dx / long, dy / long
				local cx, cy = size.X / 2, (top + size.Y - low) / 2
				local k = math.min((cx - side) / math.max(math.abs(dx), 1e-3), (size.Y - low - cy) / math.max(math.abs(dy), 1e-3))
				x, y = cx + dx * k, cy + dy * k
				m.turn.Rotation = math.deg(math.atan2(dx, -dy))
			end
			m.turn.Visible = held
			m.frame.Position = UDim2.fromOffset(math.floor(x + 0.5), math.floor(y + 0.5))
			local faint = not held and far < CLOSE and 0.75 or 0
			m.icon.ImageTransparency, m.rim.Transparency, m.plate.BackgroundTransparency = faint, faint, math.max(0.25, faint)
			local words = far < CLOSE and "" or ("%d STUDS"):format(math.floor(far / 5 + 0.5) * 5)
			if key == "lode" and self.lodeTill then
				local s = math.max(self.lodeTill - self.kit.clock(), 0)
				words = ("x2 FOR %d S"):format(math.ceil(s)) .. (words ~= "" and "   " .. words or "")
			end
			put(m.words, "Text", words)
		end
	end
end

function GoalHud:Off()
	self.root.Visible = false
	for _, m in pairs(self.marks) do m.frame.Visible, m.at = false, nil end
	self.kit.mark("tycoon_goal", nil)
	self.kit.mark("tycoon_lode", nil)
end

return GoalHud
