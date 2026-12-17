-- ModuleScript: Zombies/Crate -- the Mystery Crate
--
-- A crate that makes a gun at random, and moves around the map. Every part
-- (or model) tagged ZombieCrate is a place it can be; it is at one of them
-- at a time (the one with Start, else any), with a beam of light from it
-- up into the sky so it can be found from anywhere. Elsewhere its places
-- are empty.
--
-- Hold use on it and pay (Loot's crate.cost; 10 during Bargain): the names
-- of guns spin over it, then it settles on one -- never one you have -- and
-- you have a few seconds to take it. After crate.moveAfter goes it may
-- move on instead (crate.moveChance a go): you get your points back, it
-- goes, and turns up at another of its places, beam and all.
--
-- What it can give, and how often: the mode's say (env.crateWeights: Loot's
-- crate.weapons, else every gun, as the host has ticked them in the
-- lobby's MYSTERY CRATE). With upgraded guns on (env.crateUpgraded), each
-- one's upgrade too, a quarter as often: another weapon (the Flintlock's is
-- the Hellock), or the gun made better, made as it comes out.

local Crate = {}
Crate.__index = Crate

local TAG = "ZombieCrate"
local ROLL = 3.6       -- seconds the names spin
local OFFER = 10       -- seconds to take what it made
local AWAY = 4         -- seconds between leaving one place and the next
local BEAM_HIGH = 400
local BEAM_COLOUR = Color3.fromRGB(120, 200, 255)

local function partsOf(inst)
	local out = {}
	if inst:IsA("BasePart") then table.insert(out, inst) end
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then table.insert(out, d) end
	end
	return out
end

local function snapshot(inst)
	local out = {}
	for _, p in ipairs(partsOf(inst)) do
		out[p] = { Transparency = p.Transparency, CanCollide = p.CanCollide, CanQuery = p.CanQuery }
	end
	return out
end

local function setShown(spot, shown)
	for p, look in pairs(spot.look) do
		if p.Parent then
			if shown then
				p.Transparency, p.CanCollide, p.CanQuery = look.Transparency, look.CanCollide, look.CanQuery
			else
				p.Transparency, p.CanCollide, p.CanQuery = 1, false, false
			end
		end
	end
end

local function topOf(inst)
	local cf, size
	if inst:IsA("BasePart") then
		cf, size = inst.CFrame, inst.Size
	else
		cf, size = inst:GetBoundingBox()
	end
	return cf.Position + Vector3.new(0, size.Y / 2, 0)
end

-- env: G, ItemRegistry, tagged, useable, sound, deny, spend, setPoints,
--      pointsOf, earnBack(plr, n), event, eventAll, giveGun, gunsOf,
--      isGun, bargain() -> bool, alive(plr)
function Crate.new(map, env, cfg)
	cfg = type(cfg) == "table" and cfg or {}
	local c = setmetatable({
		env = env,
		cost = math.max(math.floor(tonumber(cfg.cost) or 950), 0),
		moveAfter = math.max(math.floor(tonumber(cfg.moveAfter) or 4), 1),
		moveChance = math.clamp(tonumber(cfg.moveChance) or 0.25, 0, 1),
		spots = {},
		at = nil,          -- the spot it is at (nil while away)
		start = nil,
		state = "idle",    -- idle | rolling | offer | leaving | away
		uses = 0,
		token = 0,
	}, Crate)
	for _, inst in ipairs(env.tagged(map, TAG)) do
		local spot = { inst = inst, look = snapshot(inst), cost = tonumber(inst:GetAttribute("Cost")) }
		table.insert(c.spots, spot)
		if inst:GetAttribute("Start") == true and not c.start then c.start = spot end
		env.useable(inst, "Open", "the Mystery Crate", false, 0.25)
	end
	if #c.spots == 0 then return c end
	c.start = c.start or c.spots[math.random(1, #c.spots)]

	local beam = Instance.new("Part")
	beam.Name = "CrateBeam"
	beam.Size = Vector3.new(1.4, BEAM_HIGH, 1.4)
	beam.Material = Enum.Material.Neon
	beam.Color = BEAM_COLOUR
	beam.Transparency = 0.55
	beam.Anchored, beam.CanCollide, beam.CanQuery, beam.CanTouch, beam.CastShadow = true, false, false, false, false
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = BEAM_COLOUR, 14, 1.2
	light.Parent = beam
	c.beam = beam

	local board = Instance.new("BillboardGui")
	board.Name = "CrateSign"
	board.Size = UDim2.fromOffset(220, 34)
	board.StudsOffset = Vector3.new(0, 3, 0)
	board.MaxDistance = 70
	board.LightInfluence = 0
	board.AlwaysOnTop = false
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextSize = 22
	label.TextColor3 = Color3.fromRGB(255, 240, 200)
	label.TextStrokeTransparency = 0.3
	label.Text = ""
	label.Parent = board
	c.board, c.sign = board, label

	c:Reset()
	return c
end

function Crate:Any()
	return #self.spots > 0
end

function Crate:costAt(spot)
	if self.env.bargain() then return 10 end
	return math.max(math.floor(spot and spot.cost or self.cost), 0)
end

-- Its prompt says what it costs now (Bargain changes it).
function Crate:Refresh()
	for _, spot in ipairs(self.spots) do
		local here = spot == self.at
		local on = here and (self.state == "idle" or self.state == "offer")
		spot.inst:SetAttribute("UseEnabled", on)
		local label
		if self.state == "offer" and here then
			label = self.offerName or "it"
			spot.inst:SetAttribute("UseVerb", "Take")
		else
			label = ("the Mystery Crate -- %d"):format(self:costAt(spot))
			spot.inst:SetAttribute("UseVerb", "Open")
		end
		if spot.inst:GetAttribute("UseLabel") ~= label then spot.inst:SetAttribute("UseLabel", label) end
	end
end

function Crate:placeAt(spot)
	self.at = spot
	for _, s in ipairs(self.spots) do setShown(s, s == spot) end
	if spot then
		local top = topOf(spot.inst)
		self.beam.CFrame = CFrame.new(top + Vector3.new(0, BEAM_HIGH / 2, 0))
		self.beam.Parent = workspace
		self.board.Adornee = spot.inst:IsA("BasePart") and spot.inst or (spot.inst.PrimaryPart or partsOf(spot.inst)[1])
		self.board.Parent = spot.inst
	else
		self.beam.Parent = nil
		self.board.Parent = nil
	end
	self.sign.Text = ""
	self:Refresh()
end

-- A new game: back at its starting place, nothing under way.
function Crate:Reset()
	if not self:Any() then return end
	self.token += 1
	self.state, self.uses, self.buyer, self.offer, self.offerName = "idle", 0, nil, nil, nil
	self:placeAt(self.start)
end

-- The mode stopping: its places as the map has them.
function Crate:Clear()
	self.token += 1
	for _, s in ipairs(self.spots) do
		setShown(s, true)
		s.inst:SetAttribute("UseEnabled", false)
	end
	if self.beam then self.beam:Destroy() end
	if self.board then self.board:Destroy() end
end

local function nameOf(env, class)
	local s = env.ItemRegistry.Stats(class)
	return (s and type(s.name) == "string" and s.name ~= "") and s.name or tostring(class)
end

local UPGRADE_SHARE = 0.25

-- What it can make for `plr`: { class | base (an upgrade made when it comes
-- out), label, w } -- nothing they already carry, and no special weapon
-- while they carry one (special = true in its module: one at a time).
local function isSpecial(env, class)
	local s = class and env.ItemRegistry.Stats(class)
	return type(s) == "table" and s.special == true
end

function Crate:pool(plr)
	local env = self.env
	local have, haveSpecial = {}, false
	if plr then
		for _, g in ipairs(env.gunsOf(plr)) do
			-- The gun and what it was made from: one set up as theirs (a red
			-- dot, a camo) or upgraded is still that gun.
			local c, seen = g.item.class, 0
			while type(c) == "string" and seen < 8 do
				have[c] = true
				local st = env.ItemRegistry.Stats(c)
				c = type(st) == "table" and st.derivedFrom or nil
				seen += 1
			end
			if isSpecial(env, g.item.class) then haveSpecial = true end
		end
	end
	local out, total = {}, 0
	local function add(entry, w)
		if w <= 0 then return end
		entry.w = w
		table.insert(out, entry)
		total += w
	end
	local upgraded = env.crateUpgraded()
	for class, w in pairs(env.crateWeights()) do
		local s = env.ItemRegistry.Stats(class)
		if s and env.isGun(class) and not (haveSpecial and s.special == true) then
			if not have[class] then add({ class = class, label = nameOf(env, class) }, w) end
			if upgraded then
				local to, label = env.upgradeInfo(class)
				if label and not have[to or (class .. "_Upgraded")] then
					add({ class = to, base = to == nil and class or nil, label = label, upgraded = true }, w * UPGRADE_SHARE)
				end
			end
		end
	end
	return out, total
end

local function pick(list, total)
	if #list == 0 then return nil end
	local r = math.random() * total
	for _, e in ipairs(list) do
		r -= e.w
		if r <= 0 then return e end
	end
	return list[#list]
end

function Crate:moveOn(token)
	local env = self.env
	self.state = "leaving"
	self.sign.Text = "Bye bye!"
	self:Refresh()
	if self.at then env.sound("door_shut", topOf(self.at.inst)) end
	task.wait(2)
	if token ~= self.token then return end
	local from = self.at
	self.state = "away"
	self:placeAt(nil)
	env.eventAll("crate_moved")
	task.wait(AWAY)
	if token ~= self.token then return end
	local choices = {}
	for _, s in ipairs(self.spots) do
		if s ~= from then table.insert(choices, s) end
	end
	self.state, self.uses = "idle", 0
	self:placeAt(choices[math.random(1, #choices)] or from)
end

function Crate:roll(plr, spot, cost, token)
	local env = self.env
	self.state, self.buyer = "rolling", plr
	self:Refresh()
	env.sound("power_switch", topOf(spot.inst))
	local list, total = self:pool(plr)
	local leaving = self.uses >= self.moveAfter and #self.spots > 1 and math.random() < self.moveChance
	local t0 = os.clock()
	while os.clock() - t0 < ROLL do
		if token ~= self.token then return end
		local any = #list > 0 and list[math.random(1, #list)] or nil
		self.sign.Text = any and any.label or "?"
		-- Slower and slower as it settles.
		task.wait(0.06 + 0.25 * ((os.clock() - t0) / ROLL) ^ 2)
	end
	if token ~= self.token then return end
	if leaving or #list == 0 then
		-- Their points back, and off it goes.
		if plr.Parent then
			env.setPoints(plr, env.pointsOf(plr) + cost)
			env.event(plr, "points", cost, "refund")
			env.event(plr, "note", #list == 0 and "Nothing in it for you" or "The crate moves on -- your points are back")
		end
		if #list == 0 then
			self.state, self.buyer = "idle", nil
			self.sign.Text = ""
			self:Refresh()
			return
		end
		return self:moveOn(token)
	end
	local chosen = pick(list, total)
	-- An upgrade made now, the first time one comes out.
	local class = chosen.class or env.upgradeOf(chosen.base)
	if not class then
		class = chosen.base
	end
	self.state, self.offer, self.offerName = "offer", class, chosen.label
	self.offerUpgraded = chosen.upgraded == true
	self.sign.Text = self.offerName
	self:Refresh()
	local until_ = os.clock() + OFFER
	while os.clock() < until_ do
		if token ~= self.token or self.state ~= "offer" then return end
		task.wait(0.2)
	end
	if token ~= self.token or self.state ~= "offer" then return end
	-- Not taken: gone.
	self.state, self.buyer, self.offer, self.offerName = "idle", nil, nil, nil
	self.sign.Text = ""
	self:Refresh()
end

-- +use. True when it was the crate's, so the mode looks no further.
function Crate:OnUsed(plr, inst)
	local spot = nil
	for _, s in ipairs(self.spots) do
		if s.inst == inst or inst:IsDescendantOf(s.inst) then spot = s end
	end
	if not spot then return false end
	local env = self.env
	if spot ~= self.at then return true end
	local at = topOf(spot.inst)
	if self.state == "offer" then
		if plr ~= self.buyer then
			env.deny(plr, "That one isn't yours", at)
			return true
		end
		local class, upgraded = self.offer, self.offerUpgraded
		self.state, self.buyer, self.offer, self.offerName = "idle", nil, nil, nil
		self.offerUpgraded = nil
		self.sign.Text = ""
		self:Refresh()
		-- As they set it up (their preset); an upgraded one in the upgraded camo.
		if env.giveGun(plr, class, { upgraded = upgraded }) then
			env.sound("door_unlock", at)
			env.event(plr, "bought", nameOf(env, class))
		end
		return true
	end
	if self.state ~= "idle" then
		env.deny(plr, "Wait for it", at)
		return true
	end
	local cost = self:costAt(spot)
	if not env.spend(plr, cost, at) then return true end
	self.uses += 1
	self.token += 1
	local token = self.token
	task.spawn(function() self:roll(plr, spot, cost, token) end)
	return true
end

-- The console: it moves on now.
function Crate:Move()
	if #self.spots < 2 then return false, "it has nowhere else to go" end
	if self.state ~= "idle" then return false, "it is busy" end
	self.token += 1
	local token = self.token
	task.spawn(function() self:moveOn(token) end)
	return true
end

return Crate
