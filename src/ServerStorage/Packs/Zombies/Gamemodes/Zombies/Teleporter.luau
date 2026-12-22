-- ModuleScript: Zombies/Teleporter -- link it, and be somewhere else
--
-- A TELEPORTER is a pad (a part or model tagged ZombieTeleporter) and what
-- it is linked to by name (its Teleporter attribute, "Teleporter" unless
-- set; every other part below carries the same name):
--
--   ZombieMainframe        where it is LINKED. With one on the map the pad
--                          starts unlinked: hold use on the pad (the power on,
--                          when Power), then reach the mainframe within
--                          LinkTime seconds and hold use there. Each trip
--                          unlinks it again (Relink, on): link it again for
--                          the next. With none: linked from the start, and
--                          for good.
--   ZombieTeleportDest     where it sends you (one or more; you spread out
--                          over them), facing the way each part faces.
--   ZombieTeleportCamera   THE SCENE: as you go, everyone sent sees from this
--                          part (looking the way its front faces) for
--                          SceneTime seconds, a flash of white in and out --
--                          set it to look at something worth seeing (the room
--                          lighting up, the machine sparking). None: the
--                          camera looks down on the pad.
--
-- Linked, hold use on the pad (free, unless the map sets a Cost): a
-- moment's warm-up (Warmup seconds), then everyone standing within Radius
-- studs of the pad goes -- the scene, then the room -- for Duration
-- seconds, and back AT THE SPAWN (another scene, a short one). It rests
-- Cooldown seconds before it can go again. Reward "powerup": a power-up
-- waiting where they arrive.
--
-- SHELTERED: while it warms up, the players standing on the pad take no
-- harm, and while anyone else is still out there (a player off the pad, a
-- soldier) the zombies leave them be and go for the others. With everyone
-- on the pad, the zombies come for it -- and any that reach it are burnt
-- up, as in a trap. Back at the spawn, the same for ShelterTime seconds,
-- to find your feet.
--
-- THE SOLDIERS use it too, by the same rules (StartLink, Link, Go, and
-- OnUsed is a player doing the same): one standing on the pad goes with
-- everyone else, sheltered as they are -- to an upgrade machine that only a
-- teleporter leads to (the mode's bot.trip). Away(who) says which pad
-- someone is away by.
--
-- The pad's attributes: Teleporter, Cost (0: free), Power (true), LinkTime
-- (30), Warmup (3), Radius (6), SceneTime (2.5), Duration (25), Cooldown
-- (60), ShelterTime (3), Reward ("" or "powerup"), Relink (true: each trip
-- needs a new link; false: linked once, for the game).

local Teleporter = {}
Teleporter.__index = Teleporter

local TAG = "ZombieTeleporter"
local MAINFRAME = "ZombieMainframe"
local DEST = "ZombieTeleportDest"
local CAMERA = "ZombieTeleportCamera"

local function centreOf(inst)
	if inst:IsA("BasePart") then return inst.Position end
	return inst:GetPivot().Position
end

local function cframeOf(inst)
	if inst:IsA("BasePart") then return inst.CFrame end
	return inst:GetPivot()
end

local function nameOf(inst)
	local n = inst:GetAttribute("Teleporter")
	return (type(n) == "string" and n ~= "") and n or "Teleporter"
end

-- THE COUNTDOWN over each of a pad's mainframes while its link is under way
-- (left: seconds; nil takes it down) -- seen through walls, so everyone
-- knows where to run and how long they have. Everyone's HUD counts it too
-- (the "link" event).
local LINK_BLUE, LINK_RED = Color3.fromRGB(110, 190, 255), Color3.fromRGB(235, 90, 80)
local function showLink(p, left)
	for _, mf in ipairs(p.mainframes) do
		local host = mf:IsA("BasePart") and mf
			or (mf:IsA("Model") and (mf.PrimaryPart or mf:FindFirstChildWhichIsA("BasePart", true))) or nil
		local gui = host and host:FindFirstChild("LinkTimer")
		if left == nil then
			if gui then gui:Destroy() end
		elseif host then
			if not gui then
				gui = Instance.new("BillboardGui")
				gui.Name = "LinkTimer"
				gui.AlwaysOnTop = true
				gui.LightInfluence = 0
				gui.MaxDistance = 2000
				gui.Size = UDim2.fromOffset(170, 48)
				gui.StudsOffsetWorldSpace = Vector3.new(0, host.Size.Y / 2 + 2.5, 0)
				local text = Instance.new("TextLabel")
				text.Name = "Text"
				text.BackgroundTransparency = 1
				text.Size = UDim2.fromScale(1, 1)
				text.Font = Enum.Font.Oswald
				text.TextScaled = true
				text.TextStrokeTransparency = 0.3
				text.Parent = gui
				gui.Parent = host
			end
			local text = gui:FindFirstChild("Text")
			if text then
				local whole = math.max(math.ceil(left), 0)
				text.Text = ("MAINFRAME  %d"):format(whole)
				text.TextColor3 = whole <= 5 and LINK_RED or LINK_BLUE
			end
		end
	end
end

-- On game time when the mode gives it (host_timescale), else real time.
local function later(env, seconds, fn)
	if env.delay then env.delay(seconds, fn) else task.delay(seconds, fn) end
end

local function num(inst, key, default, low)
	return math.max(tonumber(inst:GetAttribute(key)) or default, low or 0)
end

-- env: G, tagged, useable, sound, deny, spend, event, eventAll, note, now,
--      power() -> bool, hasPower() -> bool, players() (on their feet),
--      positionOf(plr), dropPowerup(pos), zombies() -> { model },
--      zombieAt(model) -> Vector3?, soldiers() -> { { model, pos } } (those
--      on their feet), spawnFor(who) -> CFrame? (where they come back to),
--      leaving(plr) (about to be sent back: what the machine there has of
--      theirs)
function Teleporter.new(map, env)
	local self = setmetatable({
		env = env, pads = {}, mainframes = {},
		inside = {},   -- [plr] = true: sheltered now
		spared = {},   -- [zombie] = { [plr] = true }: told to leave them be
		guarded = {},  -- [plr] = until: back at the spawn, still sheltered
		away = {},     -- [plr or soldier] = the pad they went by, until they're back
	}, Teleporter)
	local by = {}
	local function list(tag)
		local out = {}
		for _, inst in ipairs(env.tagged(map, tag)) do
			local n = nameOf(inst)
			out[n] = out[n] or {}
			table.insert(out[n], inst)
		end
		return out
	end
	local mains, dests, cams = list(MAINFRAME), list(DEST), list(CAMERA)
	for _, inst in ipairs(env.tagged(map, TAG)) do
		local n = nameOf(inst)
		local p = {
			inst = inst, name = n,
			cost = math.floor(num(inst, "Cost", 0)),
			power = inst:GetAttribute("Power") ~= false,
			linkTime = num(inst, "LinkTime", 30, 3),
			warmup = num(inst, "Warmup", 3),
			radius = num(inst, "Radius", 6, 1),
			scene = num(inst, "SceneTime", 2.5, 0.3),
			duration = num(inst, "Duration", 25, 1),
			cooldown = num(inst, "Cooldown", 60),
			shelterAfter = num(inst, "ShelterTime", 3),
			reward = tostring(inst:GetAttribute("Reward") or ""),
			relink = inst:GetAttribute("Relink") ~= false,
			mainframes = mains[n] or {},
			dests = dests[n] or {},
			camera = (cams[n] or {})[1],
			linked = mains[n] == nil,
			linkUntil = nil, busy = false, restUntil = nil, shieldUntil = nil,
		}
		if #p.dests == 0 then
			warn(("[Zombies] the teleporter %q has nowhere to send you (a part tagged %s with Teleporter = %q)")
				:format(n, DEST, n))
		end
		by[n] = p
		table.insert(self.pads, p)
		env.useable(inst, "Use", "", true, 0.4)
		for _, mf in ipairs(p.mainframes) do
			self.mainframes[mf] = p
			env.useable(mf, "Link", "", false, 0.4)
		end
	end
	self:Refresh()
	return self
end

function Teleporter:Any()
	return #self.pads > 0
end

function Teleporter:powered(p)
	return not p.power or not self.env.hasPower() or self.env.power()
end

function Teleporter:Refresh()
	local now = self.env.now()
	for _, p in ipairs(self.pads) do
		local label
		if p.busy then
			label = "(in use)"
		elseif not self:powered(p) then
			label = "the teleporter (no power)"
		elseif not p.linked then
			label = (p.linkUntil and now < p.linkUntil) and "(get to the mainframe!)" or "link the teleporter"
		elseif p.restUntil and now < p.restUntil then
			label = "the teleporter (resting)"
		elseif p.cost > 0 then
			label = ("the teleporter -- %d"):format(p.cost)
		else
			label = "the teleporter"
		end
		p.inst:SetAttribute("UseLabel", label)
		p.inst:SetAttribute("UseEnabled", not p.busy)
		local linking = not p.linked and p.linkUntil ~= nil and now < p.linkUntil
		for _, mf in ipairs(p.mainframes) do
			mf:SetAttribute("UseLabel", linking and "the teleporter" or "")
			mf:SetAttribute("UseEnabled", linking)
		end
	end
end

local function isPlayer(who) return typeof(who) == "Instance" and who:IsA("Player") end

-- Everyone on their feet within the pad's radius: players, then soldiers.
function Teleporter:onPad(p)
	local env = self.env
	local at = centreOf(p.inst)
	local out = {}
	local function add(who, pos)
		if pos and Vector3.new(pos.X - at.X, 0, pos.Z - at.Z).Magnitude <= p.radius
			and math.abs(pos.Y - at.Y) < 8 then
			table.insert(out, who)
		end
	end
	for _, plr in ipairs(env.players()) do add(plr, env.positionOf(plr)) end
	for _, s in ipairs(env.soldiers and env.soldiers() or {}) do add(s.model, s.pos) end
	return out
end

-- The pad someone is away by (there, not back yet), or nil.
function Teleporter:Away(who)
	return self.away[who]
end

-- Seconds until a pad that is warming up goes, or nil.
function Teleporter:Warming(p)
	if not (p.busy and p.goesAt) then return nil end
	local left = p.goesAt - self.env.now()
	return left > 0 and left or nil
end

-- Put down at `cf`, a soldier or a player (the middle of a body is 3 up).
local function moveTo(G, who, cf)
	if isPlayer(who) then
		pcall(G.Move, who, cf)
	else
		pcall(G.TeleportNPC, who, cf.Position - Vector3.new(0, 2.5, 0))
	end
end

-- The i-th of several arriving at one place: the first on it, the rest
-- round it, so nobody arrives inside anybody.
local function spread(cf, i)
	if i <= 1 then return cf end
	local a = (i - 2) * 2.4
	return cf + Vector3.new(math.cos(a) * 3, 0, math.sin(a) * 3)
end

-- The scene's camera: the camera part, else looking down on `at`.
local function sceneOf(p, at)
	if p.camera then return cframeOf(p.camera) end
	return CFrame.lookAt(at + Vector3.new(10, 14, 10), at)
end

function Teleporter:send(p, by)
	local env, G = self.env, self.env.G
	local at = centreOf(p.inst)
	-- (A new game meanwhile -- Reset -- and the rest of this trip is off.)
	p.trip = (p.trip or 0) + 1
	local trip = p.trip
	local function still() return p.trip == trip end
	p.busy = true
	-- Sheltered on the pad until they go (Guard).
	p.shieldUntil = env.now() + p.warmup + 0.5
	p.goesAt = env.now() + p.warmup
	self:Refresh()
	env.sound("power_switch", at)
	env.eventAll("note", "The teleporter is warming up -- stand on the pad")
	later(env, p.warmup, function()
		if not still() then return end
		local going = self:onPad(p)
		p.shieldUntil, p.goesAt = nil, nil
		if #going == 0 or #p.dests == 0 then
			p.busy = false
			p.restUntil = env.now() + math.min(p.cooldown, 10)
			self:Refresh()
			if isPlayer(by) and by.Parent then env.deny(by, "Nobody was on the pad", at) end
			return
		end
		env.sound("power_up", at)
		-- SPENT: the link goes with the trip (Relink) -- link it again
		-- before the next (the rest, Cooldown, still holds after).
		if p.relink and #p.mainframes > 0 then p.linked, p.linkedBy = false, nil end
		-- The scene: everyone going sees it, moved while the white is up.
		local cam = sceneOf(p, at)
		for i, who in ipairs(going) do
			if isPlayer(who) then env.event(who, "cutscene", cam, p.scene) end
			local dest = p.dests[((i - 1) % #p.dests) + 1]
			local turn = math.floor((i - 1) / #p.dests) + 1   -- which one it is on that dest
			later(env, 0.15, function()
				if not (still() and who.Parent) then return end
				self.away[who] = p
				moveTo(G, who, spread(cframeOf(dest) + Vector3.new(0, 3, 0), turn))
			end)
		end
		if p.reward == "powerup" then
			later(env, p.scene, function()
				if still() then env.dropPowerup(centreOf(p.dests[1])) end
			end)
		end
		-- And back, when the time is up: at the spawn (the pad when the map
		-- has none), sheltered a moment to find their feet.
		later(env, p.scene + p.duration, function()
			if not still() then return end
			local pad = cframeOf(p.inst) + Vector3.new(0, 4, 0)
			for _, who in ipairs(going) do
				if who.Parent and self.away[who] then
					local ok, cf = pcall(env.spawnFor, who)
					local home = (ok and typeof(cf) == "CFrame") and cf or pad
					if isPlayer(who) then
						local look = home.Position
						env.event(who, "cutscene", CFrame.lookAt(look + Vector3.new(0, 10, 12), look), 1.2)
						-- (A gun of theirs still in the machine there comes too.)
						if env.leaving then pcall(env.leaving, who) end
					end
					self.guarded[who] = env.now() + 0.15 + p.shelterAfter
					later(env, 0.15, function()
						if not still() then return end
						self.away[who] = nil
						if who.Parent then moveTo(G, who, home) end
					end)
				else
					self.away[who] = nil
				end
			end
			p.busy = false
			p.restUntil = env.now() + p.cooldown
			self:Refresh()
		end)
	end)
end

-- THE THREE STEPS, by anyone (a player, or a soldier's body).
-- The link begun at the pad: to the mainframe within LinkTime. False when
-- it is linked already, being linked, in use, or without power.
function Teleporter:StartLink(p, who)
	local env = self.env
	local now = env.now()
	if p.busy or p.linked or not self:powered(p) or (p.linkUntil and now < p.linkUntil) then return false end
	p.linkUntil = now + p.linkTime
	p.linkedBy = who
	env.sound("power_switch", centreOf(p.inst))
	showLink(p, p.linkTime)
	env.eventAll("link", p.linkTime)
	env.eventAll("note", ("Get to the mainframe within %d seconds to link the teleporter"):format(p.linkTime))
	self:Refresh()
	return true
end

-- The link made, at the mainframe `mf`, in time. (The link is whoever's
-- made it: p.linkedBy, at p.linkedAt.)
function Teleporter:Link(p, mf, who)
	local env = self.env
	local now = env.now()
	if p.linked or not (p.linkUntil and now < p.linkUntil) then return false end
	p.linked, p.linkUntil = true, nil
	p.linkedBy, p.linkedAt = who, now
	showLink(p, nil)
	env.sound("power_up", centreOf(mf))
	env.eventAll("link_end", "linked")
	self:Refresh()
	return true
end

-- Whether it could go now: linked, with the power, not in use or resting.
function Teleporter:Set(p)
	return p.linked and not p.busy and self:powered(p)
		and not (p.restUntil and self.env.now() < p.restUntil) and #p.dests > 0
end

-- Off it goes, with whoever is on it once it has warmed up. The caller pays.
function Teleporter:Go(p, who)
	if not self:Set(p) then return false end
	if self.env.voice then self.env.voice(who, "teleport") end
	self:send(p, who)
	return true
end

-- +use: the pad, or a mainframe. True when it was one, so the mode looks no
-- further.
function Teleporter:OnUsed(plr, inst)
	local env = self.env
	local now = env.now()
	-- A mainframe: the link made.
	for mf, p in pairs(self.mainframes) do
		if inst == mf or inst:IsDescendantOf(mf) then
			self:Link(p, mf, plr)
			return true
		end
	end
	local p = nil
	for _, each in ipairs(self.pads) do
		if each.inst == inst or inst:IsDescendantOf(each.inst) then p = each end
	end
	if not p then return false end
	local at = centreOf(p.inst)
	if p.busy then return true end
	if not self:powered(p) then
		env.deny(plr, "It needs the power on", at)
		return true
	end
	if not p.linked then
		-- The first step: start the link, then get to the mainframe in time.
		if p.linkUntil and now < p.linkUntil then
			env.deny(plr, "Get to the mainframe!", at)
		else
			self:StartLink(p, plr)
		end
		return true
	end
	if p.restUntil and now < p.restUntil then
		env.deny(plr, ("It needs %d more seconds"):format(math.ceil(p.restUntil - now)), at)
		return true
	end
	if p.cost > 0 and not env.spend(plr, p.cost, at) then return true end
	self:Go(p, plr)
	return true
end

-- Each tick: a link not made in time lapses.
function Teleporter:Step(now)
	local changed = false
	for _, p in ipairs(self.pads) do
		if p.linkUntil and now >= p.linkUntil then
			p.linkUntil = nil
			changed = true
			showLink(p, nil)
			self.env.eventAll("link_end", "timeout")
			self.env.eventAll("note", "The link timed out -- try again")
		elseif p.linkUntil then
			-- The count over the mainframe, a second at a time.
			showLink(p, p.linkUntil - now)
		elseif p.restUntil and now >= p.restUntil then
			p.restUntil = nil
			changed = true
		end
	end
	if changed then self:Refresh() end
	self:Guard(now)
end

-- A body, a player's or a soldier's, sheltered (Health: nothing hurts it) or not.
function Teleporter:shelter(who, on)
	if not isPlayer(who) then
		who:SetAttribute("Sheltered", on or nil)
		return
	end
	local ok, puppet = pcall(self.env.G.PuppetOf, who)
	if ok and puppet then puppet:SetAttribute("Sheltered", on or nil) end
end

-- THE SHELTER, each tick: who is on a warming pad (or just back at the
-- spawn) takes no harm; the zombies leave them be while someone else is
-- out there to chase; and any zombie that reaches a warming pad burns up.
function Teleporter:Guard(now)
	local env, G = self.env, self.env.G
	local inside, zones = {}, {}
	for _, p in ipairs(self.pads) do
		if p.shieldUntil and now < p.shieldUntil then
			-- (A zombie reaching in from the edge counts as on it.)
			table.insert(zones, { at = centreOf(p.inst), radius = p.radius + 2 })
			for _, plr in ipairs(self:onPad(p)) do inside[plr] = true end
		end
	end
	for plr, untilT in pairs(self.guarded) do
		if now >= untilT or not plr.Parent then
			self.guarded[plr] = nil
		else
			inside[plr] = true
		end
	end
	for plr in pairs(self.inside) do
		if not inside[plr] and plr.Parent then self:shelter(plr, false) end
	end
	for plr in pairs(inside) do self:shelter(plr, true) end
	self.inside = inside

	-- Left be only while there is someone else to go for (out on the map:
	-- not on the pad, nor away by one).
	local others = false
	for _, plr in ipairs(env.players()) do
		if not inside[plr] and not self.away[plr] then others = true break end
	end
	for _, s in ipairs(env.soldiers and env.soldiers() or {}) do
		if others then break end
		if not inside[s.model] and not self.away[s.model] then others = true end
	end
	local spare = others and inside or {}
	local seen = {}
	for _, model in ipairs(env.zombies()) do
		seen[model] = true
		local had = self.spared[model]
		if had then
			for plr in pairs(had) do
				if not spare[plr] then
					pcall(G.SpareNPC, model, plr, false)
					had[plr] = nil
				end
			end
		end
		for plr in pairs(spare) do
			if not (had and had[plr]) then
				pcall(G.SpareNPC, model, plr, true)
				had = had or {}
				had[plr] = true
			end
		end
		self.spared[model] = (had and next(had)) and had or nil
		-- Into a warming pad: burnt up, like a trap -- nobody's kill.
		if #zones > 0 and model:GetAttribute("Dead") ~= true then
			local pos = env.zombieAt(model)
			if pos then
				for _, z in ipairs(zones) do
					if Vector3.new(pos.X - z.at.X, 0, pos.Z - z.at.Z).Magnitude <= z.radius
						and math.abs(pos.Y - z.at.Y) < 8 then
						env.sound("power_switch", pos)
						pcall(G.Kill, model, nil, "trap")
						break
					end
				end
			end
		end
	end
	for model in pairs(self.spared) do
		if not seen[model] then self.spared[model] = nil end
	end
end

-- Everyone sheltered let go, and the zombies told to forget it.
function Teleporter:Release()
	for plr in pairs(self.inside) do
		if plr.Parent then self:shelter(plr, false) end
	end
	for model, had in pairs(self.spared) do
		if model.Parent then
			for plr in pairs(had) do pcall(self.env.G.SpareNPC, model, plr, false) end
		end
	end
	self.inside, self.spared, self.guarded = {}, {}, {}
	self.away = {}
end

function Teleporter:Reset()
	for _, p in ipairs(self.pads) do
		p.trip = (p.trip or 0) + 1
		if p.linkUntil then self.env.eventAll("link_end", "reset") end
		showLink(p, nil)
		p.linked = #p.mainframes == 0
		p.linkUntil, p.restUntil, p.busy, p.shieldUntil = nil, nil, false, nil
		p.goesAt, p.linkedBy, p.linkedAt = nil, nil, nil
	end
	self:Release()
	self:Refresh()
end

return Teleporter
