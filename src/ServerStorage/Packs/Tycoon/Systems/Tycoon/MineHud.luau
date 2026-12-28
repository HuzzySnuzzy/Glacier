-- ModuleScript: Tycoon/MineHud -- the ice you are at, and what your pick does to it.
--
--   the outline   round the ice a swing would hit: in ice blue; red where your pick will
--                 not do; amber where you have no room for what comes off
--   the sign      over it: what ice it is and what a piece fetches, how much of the piece
--                 you are on is left, a pip for every piece there still is, and what to do
--                 (swing, come closer) or what is wrong (a better pick, arms full, mined out)
--   the numbers   off every blow of yours: what it did; +1 as a piece comes off; TOO HARD
--
-- Which ice: the server's own rule (Ice.Aimed), so what is outlined is what is hit. How
-- far into a piece it is the server says (the ice's Hurt); the rest are its attributes.

local Ice    = require(script.Parent:WaitForChild("Ice"))
local Look   = require(script.Parent:WaitForChild("Look"))
local Shapes = require(script.Parent:WaitForChild("Shapes"))
local Rules  = require(script.Parent:WaitForChild("Rules"))

local MineHud = {}
MineHud.__index = MineHud

local SEEN = 16              -- studs from its edge: its sign is up from here
local EVERY = 0.1            -- seconds between two looks for it
local W, H, PAD = 262, 90, 14
local BAR = 9
local PIPS = 16              -- more pieces than that: a number
local OVER, UP = 3.6, 0.3    -- the sign: studs over the middle of you, and its height over your eyes for each stud off
local RISE, LASTS = 1.7, 0.8 -- a number: how far up, and how long
local WHITE = Color3.new(1, 1, 1)
local DARK, GOLD = Color3.fromRGB(12, 18, 26), Color3.fromRGB(255, 214, 92)

-- Something for a sign to hang on: nothing to see, stand on or shoot.
local function peg(kit, name)
	local part = kit.make("Part", nil, {
		Name = name, Size = Vector3.new(0.2, 0.2, 0.2), Transparency = 1, Anchored = true, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false,
	})
	part.Parent = kit.folder
	return part
end

-- kit: make, label, look (HudImages.Look), plr, gui (a ScreenGui the signs hang in),
-- folder (in the world, nothing's to stand on or shoot), haul, sound (UiSound.Play)
function MineHud.New(kit)
	local self = setmetatable({ kit = kit, lookedAt = 0, hurt = 0, flash = 0, floats = {}, spare = {} }, MineHud)
	local make, label = kit.make, kit.label
	local spot = peg(kit, "IceSign")
	self.spot = spot
	self.outline = make("Highlight", kit.gui, { Name = "IceOutline", FillTransparency = 1, OutlineTransparency = 0.1, DepthMode = Enum.HighlightDepthMode.Occluded, Enabled = false })
	local board = make("BillboardGui", kit.gui, {
		Name = "IceSign", Adornee = spot, Size = UDim2.fromOffset(W, H), LightInfluence = 0, AlwaysOnTop = true, ResetOnSpawn = false, Enabled = false,
	})
	self.board = board
	-- (On a dark plate, edged in the colour of what it says: the ice behind it is pale.)
	local plate = make("Frame", board, { Name = "Plate", Size = UDim2.fromOffset(W, H), BackgroundColor3 = DARK, BackgroundTransparency = 0.3, BorderSizePixel = 0 })
	make("UICorner", plate, { CornerRadius = UDim.new(0, 5) })
	self.edge = make("Frame", plate, { Name = "Edge", Size = UDim2.fromOffset(4, H), BackgroundColor3 = Look.ICE, BorderSizePixel = 0 })
	make("UICorner", self.edge, { CornerRadius = UDim.new(0, 2) })
	local wide = W - 2 * PAD
	self.name = label(plate, { Name = "Kind", Position = UDim2.fromOffset(PAD, 5), Size = UDim2.fromOffset(wide - 70, 26), TextSize = 23, TextXAlignment = Enum.TextXAlignment.Left })
	self.worth = label(plate, { Name = "Worth", Position = UDim2.fromOffset(W - PAD - 90, 5), Size = UDim2.fromOffset(90, 26), TextSize = 23, TextColor3 = Look.MONEY, TextXAlignment = Enum.TextXAlignment.Right })
	local bar = make("Frame", plate, { Name = "Piece", Position = UDim2.fromOffset(PAD, 34), Size = UDim2.fromOffset(wide, BAR), BackgroundColor3 = Color3.fromRGB(6, 10, 16), BorderSizePixel = 0 })
	make("UICorner", bar, { CornerRadius = UDim.new(0, 3) })
	-- (What a blow has just taken goes white, and after it.)
	self.lost = make("Frame", bar, { Name = "Lost", Size = UDim2.fromOffset(wide, BAR), BackgroundColor3 = WHITE, BackgroundTransparency = 0.1, BorderSizePixel = 0 })
	self.fill = make("Frame", bar, { Name = "Whole", Size = UDim2.fromOffset(wide, BAR), BackgroundColor3 = Look.ICE, BorderSizePixel = 0 })
	for _, f in ipairs({ self.lost, self.fill }) do make("UICorner", f, { CornerRadius = UDim.new(0, 3) }) end
	self.pips = {}
	for i = 1, PIPS do
		local pip = make("Frame", plate, { Name = "Pip" .. i, Position = UDim2.fromOffset(PAD + (i - 1) * 14, 48), Size = UDim2.fromOffset(10, 6), BorderSizePixel = 0, Visible = false })
		self.pips[i] = pip
	end
	self.of = label(plate, { Name = "Pieces", Position = UDim2.fromOffset(PAD, 42), Size = UDim2.fromOffset(wide, 18), TextSize = 16, TextColor3 = kit.look.dim, TextXAlignment = Enum.TextXAlignment.Left, Visible = false })
	self.say = label(plate, { Name = "Say", Position = UDim2.fromOffset(PAD, 58), Size = UDim2.fromOffset(wide, 28), TextSize = 23, TextXAlignment = Enum.TextXAlignment.Left })
	return self
end

-- What there is to say of it: words, colour, and whether a swing gets anything.
-- (pick: the best they have; full: no room; reach: a swing gets to it; left: pieces; take:
-- the pick is not in their hands, and this is how it gets there.)
function MineHud.Word(tier, pick, full, reach, left, swing, take)
	local t = Ice.Of(tier)
	if left <= 0 then return "MINED OUT: IT GROWS BACK", "dim", false end
	if pick < t.pick then return "NEEDS " .. Ice.PickFor(tier), "bad", false end
	if not reach then return "COME CLOSER", "dim", false end
	if take then return take, "warn", false end
	if full then return "NO ROOM: RUN IT HOME", "warn", true end
	return swing, "good", true
end

local function put(inst, key, value) if inst[key] ~= value then inst[key] = value end end

function MineHud:colour(kind)
	return kind == "bad" and Look.DEAR or kind == "warn" and Look.WARM or kind == "dim" and self.kit.look.dim or Look.ICE
end

-- `at`: their place in the world, nil for none (dead); `look`: which way they look.
-- `list`: what they carry; `room`: how much of it they can.
function MineHud:Step(dt, at, look, eye, have, room, swing, take)
	self:float(dt)
	local t = os.clock()
	if t - self.lookedAt >= EVERY then
		self.lookedAt = t
		local inst, node, reach = nil, nil, false
		if at then
			inst, node = self.kit.haul:Aimed(at, look)
			reach = inst ~= nil
			if not inst then inst, node = self.kit.haul:Aimed(at, look, SEEN) end
		end
		if inst ~= self.inst then
			self.inst, self.node = inst, node
			self.hurt = inst and tonumber(inst:GetAttribute("Hurt")) or 0
			self.outline.Adornee = inst
		end
		self.reach = reach
	end
	local inst, node = self.inst, self.node
	local on = inst ~= nil and at ~= nil and inst.Parent ~= nil
	put(self.board, "Enabled", on)
	put(self.outline, "Enabled", on)
	if not on then
		self.inst = nil
		return
	end
	local tier = Ice.Tier(inst:GetAttribute("Tier"))
	local of = math.max(tonumber(inst:GetAttribute("Of")) or 1, 1)
	local left = math.clamp(tonumber(inst:GetAttribute("Left")) or of, 0, of)
	local hurt = left > 0 and math.clamp(tonumber(inst:GetAttribute("Hurt")) or 0, 0, 1) or 1
	local pick = tonumber(self.kit.plr:GetAttribute("TycoonPick")) or 1
	local words, kind = MineHud.Word(tier, pick, have >= room, self.reach, left, swing, take)
	local colour = self:colour(kind)

	-- (On its near side, over your head, so it is seen past your own body from behind it; in
	-- your own eyes no higher than you can see without looking up.)
	local off = Vector3.new(at.X - node.x, 0, at.Z - node.z)
	local far = off.Magnitude
	local k = far > 0.1 and math.min(node.r * 0.7, far) / far or 0
	local x, z = node.x + off.X * k, node.z + off.Z * k
	local away = math.sqrt((x - eye.X) ^ 2 + (z - eye.Z) ^ 2)
	self.spot.CFrame = CFrame.new(x, math.min(at.Y + OVER, eye.Y + away * UP), z)

	put(self.name, "Text", inst:GetAttribute("Rich") and "MOTHERLODE x2" or Ice.Of(tier).label)
	put(self.name, "TextColor3", Shapes.Mark(tier))
	put(self.worth, "Text", Rules.Money(Ice.Of(tier).value * (tonumber(self.kit.plr:GetAttribute("TycoonTimes")) or 1)))
	put(self.say, "Text", words)
	put(self.say, "TextColor3", colour)
	put(self.edge, "BackgroundColor3", colour)
	self.hard = kind == "bad"
	put(self.fill, "BackgroundColor3", kind == "bad" and Look.DEAR or Shapes.Mark(tier))
	-- A new piece: the bar is full again, at once.
	if hurt < self.hurt - 0.001 then self.hurt = hurt end
	self.hurt = self.hurt + (hurt - self.hurt) * math.min(dt * 7, 1)
	self.fill.Size = UDim2.fromOffset(math.floor((W - 2 * PAD) * (1 - hurt) + 0.5), BAR)
	self.lost.Size = UDim2.fromOffset(math.floor((W - 2 * PAD) * (1 - math.min(self.hurt, hurt)) + 0.5), BAR)
	local many = of > PIPS
	put(self.of, "Visible", many)
	if many then put(self.of, "Text", ("%d OF %d LEFT"):format(left, of)) end
	for i, pip in ipairs(self.pips) do
		local there = not many and i <= of
		put(pip, "Visible", there)
		if there then
			put(pip, "BackgroundColor3", i <= left and Shapes.Mark(tier) or WHITE)
			put(pip, "BackgroundTransparency", i <= left and 0 or 0.85)
		end
	end
	self.flash = math.max(self.flash - dt * 5, 0)
	put(self.outline, "OutlineColor", colour)
	put(self.outline, "OutlineTransparency", self.reach and 0 or 0.6)
	put(self.outline, "FillColor", self.bad and Look.DEAR or WHITE)
	put(self.outline, "FillTransparency", 1 - 0.55 * self.flash)
end

-- For the guide: a swing of theirs is at ice now ("reach"); they are near some ("near"); it is
-- too hard for their pick ("hard").
function MineHud:Near() return self.inst and (self.hard and "hard" or self.reach and "reach" or "near") or nil end

function MineHud:Off()
	self.inst = nil
	self.board.Enabled, self.outline.Enabled = false, false
	for i = #self.floats, 1, -1 do self:done(i) end
end

--=====================================================================
-- NUMBERS
--=====================================================================

-- What a blow did: 36, 4.2K, 1.7M.
function MineHud.Short(n) return (string.gsub(Rules.Money(math.floor((tonumber(n) or 0) + 0.5)), "%$", "")) end

function MineHud:done(i)
	local f = table.remove(self.floats, i)
	f.board.Enabled = false
	table.insert(self.spare, f)
end

function MineHud:number(at, text, colour, size, lasts, down)
	local f = table.remove(self.spare)
	if not f then
		if #self.floats >= 12 then
			self:done(1)
			f = table.remove(self.spare)
		else
			local part = peg(self.kit, "IceNumber")
			local board = self.kit.make("BillboardGui", self.kit.gui, { Name = "IceNumber", Adornee = part, Size = UDim2.fromOffset(320, 64), LightInfluence = 0, AlwaysOnTop = true, ResetOnSpawn = false })
			f = { part = part, board = board, text = self.kit.label(board, { Size = UDim2.fromScale(1, 1), TextStrokeTransparency = 1 }) }
			f.line = self.kit.make("UIStroke", f.text, { Thickness = 2.5, Color = DARK, Transparency = 0.1 })
			f.fit = self.kit.make("UIScale", f.text, { Scale = 1 })
		end
	end
	f.text.Text, f.text.TextColor3, f.text.TextSize = text, colour, size
	f.at, f.age, f.lasts = at + Vector3.new((math.random() - 0.5) * 1.4, down and -0.7 or 0.5, (math.random() - 0.5) * 1.4), 0, lasts or LASTS
	f.board.Enabled = true
	table.insert(self.floats, f)
	self:place(f)
end

function MineHud:place(f)
	local k = f.age / f.lasts
	f.part.CFrame = CFrame.new(f.at + Vector3.new(0, RISE * (1 - (1 - k) ^ 3), 0))
	f.fit.Scale = 1 + 0.7 * math.max(1 - f.age / 0.12, 0)          -- (in with a punch)
	local gone = math.max((k - 0.55) / 0.45, 0)
	f.text.TextTransparency, f.line.Transparency = gone, 0.1 + 0.9 * gone
end

function MineHud:float(dt)
	for i = #self.floats, 1, -1 do
		local f = self.floats[i]
		f.age += dt
		if f.age >= f.lasts then self:done(i) else self:place(f) end
	end
end

-- A blow of theirs, as the server has it (Mine:swing): "hit", "piece" or "hard"; what it did;
-- how many pieces came off, and whether that is twice what it would have been (SHATTER).
function MineHud:Blow(inst, what, at, harm, pieces, lucky)
	if typeof(at) ~= "Vector3" or typeof(inst) ~= "Instance" then return end
	local tier = Ice.Tier(inst:GetAttribute("Tier"))
	self.flash, self.bad = 1, what == "hard"
	if what == "hard" then
		self:number(at, "TOO HARD", Look.DEAR, 34)
		self.kit.sound("ui_error")
		return
	end
	self:number(at, MineHud.Short(harm), what == "piece" and GOLD or WHITE, what == "piece" and 50 or 40)
	if what == "piece" then
		self:number(at, ("%s+%d %s"):format(lucky and "SHATTER  " or "", math.max(math.floor(tonumber(pieces) or 1), 1), Ice.Of(tier).label), Shapes.Mark(tier), 30, 1.3, true)
	end
end

return MineHud
