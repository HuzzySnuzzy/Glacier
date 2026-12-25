-- ModuleScript: SearchAndDestroy (Multiplayer/Gamemodes)
--
-- Rounds, one life in each. One of the attackers carries a bomb: hold use on
-- a bomb site (the map's mp_bombsite things, by their Site) to plant it, and
-- keep the defenders off it until it goes. The defenders win by time, by
-- defusing it, or by stopping them all first. The sides change over every
-- three rounds; first to the limit wins.
--
-- The attackers come in at the map's spawn_T parts and the defenders at its
-- spawn_CT ones, whichever team is attacking.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Core = require(script.Parent:WaitForChild("TeamDeathmatch"):WaitForChild("Core"))
local Rules = Core.Rules
local G = require(game:GetService("ReplicatedStorage"):WaitForChild("Glacier"))

local ROUND_OVER = 6      -- seconds of who won it
local REACH = 6           -- studs from which a dropped bomb is picked up
local WORN = "mp_bomb"    -- its name on a body

local function seconds(key, own) return math.max(tonumber(G.Get(key)) or own, 0.1) end

--=====================================================================
-- THE BOMB
--=====================================================================

local function bombModel()
	local model = Instance.new("Model")
	model.Name = "MpBomb"
	local function part(name, size, at, colour, material)
		local p = Instance.new("Part")
		p.Name, p.Size, p.CFrame = name, size, CFrame.new(at)
		p.Color, p.Material = colour, material or Enum.Material.SmoothPlastic
		p.Anchored, p.CanCollide, p.CanTouch, p.Massless = true, false, false, true
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end
	model.PrimaryPart = part("Case", Vector3.new(1.7, 0.45, 1.1), Vector3.zero, Color3.fromRGB(62, 66, 48), Enum.Material.Fabric)
	for i = -1, 1 do
		part("Stick" .. i + 2, Vector3.new(1.3, 0.26, 0.28), Vector3.new(-0.08, 0.32, i * 0.31), Color3.fromRGB(150, 62, 44))
	end
	part("Strap", Vector3.new(0.14, 0.6, 1.14), Vector3.new(-0.45, 0.2, 0), Color3.fromRGB(30, 30, 30), Enum.Material.Fabric)
	part("Clock", Vector3.new(0.4, 0.14, 0.6), Vector3.new(0.35, 0.5, 0), Color3.fromRGB(24, 26, 28), Enum.Material.Metal)
	local light = part("Light", Vector3.new(0.2, 0.06, 0.36), Vector3.new(0.35, 0.59, 0), Color3.fromRGB(255, 40, 30), Enum.Material.Neon)
	local glow = Instance.new("PointLight")
	glow.Color, glow.Range, glow.Brightness = light.Color, 7, 1.2
	glow.Parent = light
	return model
end

-- The floor under `at`, or nil.
local function floor(at)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		local body = G.RawBody(plr)
		if body then table.insert(ignore, body) end
	end
	table.insert(ignore, workspace:FindFirstChild("NPCs"))
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(at + Vector3.new(0, 1, 0), Vector3.new(0, -60, 0), params)
	return hit and hit.Position or nil
end

-- Off whoever has it, or off the ground.
local function putAway(m)
	local b = m.bomb
	if not b then return end
	if b.carrier then
		b.carrier:SetAttribute("MpBomb", nil)
		pcall(G.WearOnBody, m:body(b.carrier), WORN, nil)
		b.carrier = nil
	end
	if b.model then
		b.model:Destroy()
		b.model = nil
	end
end

local function show(m)
	local b = m.bomb
	m:objective("Bomb", {
		Kind = "bomb", State = b.state, Owner = m.attackers, Active = b.state ~= "gone",
		At = b.at, Boom = b.boom, Site = b.site and b.site.letter or nil,
	})
	local entry = m.state:FindFirstChild("Bomb")
	-- (Carried: only its own side is told, by the carrier's attribute.)
	if entry then
		if b.at == nil then entry:SetAttribute("At", nil) end
		if b.boom == nil then entry:SetAttribute("Boom", nil) end
	end
end

local wornBomb = nil

local function give(m, plr)
	putAway(m)
	local b = m.bomb
	b.state, b.carrier, b.at = "carried", plr, nil
	plr:SetAttribute("MpBomb", true)
	-- (Kept: whoever wears it wears a copy of this one.)
	wornBomb = wornBomb or bombModel()
	local ok, why = pcall(G.WearOnBody, m:body(plr), WORN, wornBomb, {
		at = "back_shield", sound = "", jiggle = 0, offset = CFrame.Angles(math.rad(90), 0, 0),
	})
	if not ok then warn("[Multiplayer] the bomb is not on " .. plr.Name .. ": " .. tostring(why)) end
	m:tellEvent(plr, "say", "YOU HAVE THE BOMB", "Take it to a bomb site and hold use to plant it")
	show(m)
end

local function down(m, at, state)
	putAway(m)
	local b = m.bomb
	local ground = floor(at)
	if not ground then
		-- Over the edge with it: back where the attackers began.
		local spawns = Core.tagged("spawn_T")
		if #spawns == 0 then spawns = Core.tagged("spawn_any") end
		ground = spawns[1] and (floor(spawns[1].Position + Vector3.new(0, 3, 0)) or spawns[1].Position) or at
	end
	b.state, b.at = state, ground + Vector3.new(0, 0.25, 0)
	b.model = bombModel()
	b.model:PivotTo(CFrame.new(b.at) * CFrame.Angles(0, math.random() * math.pi * 2, 0))
	b.model.Parent = workspace
	show(m)
end

local function dropIf(m, plr)
	local b = m.bomb
	if not (b and b.carrier == plr) then return end
	local at = m:where(plr) or b.last
	down(m, at or Vector3.new(0, 10, 0), "dropped")
	for _, mate in ipairs(m:players(m.attackers)) do m:tellEvent(mate, "say", "THE BOMB IS DOWN", plr.DisplayName .. " dropped it") end
end

--=====================================================================
-- PLANTING AND DEFUSING
--=====================================================================

local function useable(inst, verb, label, hold, side, with)
	CollectionService:AddTag(inst, "GlacierUse")
	inst:SetAttribute("UseVerb", verb)
	inst:SetAttribute("UseLabel", label)
	inst:SetAttribute("UseHold", hold)
	inst:SetAttribute("UseHoldTell", true)
	inst:SetAttribute("UseTeam", side)
	inst:SetAttribute("UseWith", with)
	inst:SetAttribute("UseEnabled", true)
end

local function plant(m, plr, site)
	local b = m.bomb
	local at = m:where(plr) or site.part.Position
	-- On the floor between them and it, not inside it.
	local toward = Vector3.new(site.part.Position.X - at.X, 0, site.part.Position.Z - at.Z)
	if toward.Magnitude > 1.5 then at += toward.Unit * math.min(1.5, toward.Magnitude - 1) end
	down(m, at, "planted")
	b.site, b.planter = site, plr
	b.boom = Core.now() + seconds("mp_bombtimer", 45)
	useable(b.model, "Defuse", "the bomb", seconds("mp_defusetime", 7), m:other(m.attackers))
	for _, s in ipairs(m.sites) do s.part:SetAttribute("UseEnabled", false) end
	m:mark(site.entry, "Planted", true)
	m.till = b.boom
	m:set("Until", b.boom)
	show(m)
	m:points(plr, Rules.POINTS.plant, "PLANTED")
	m:medal(plr, "planted", "Site " .. site.letter)
	m:tellEvent(nil, "planted", site.letter, plr.DisplayName)
end

-- Held for as long as it takes, by the server's clock (a little slack).
local function longEnough(m, plr, inst, need)
	local h = m.holds[plr]
	return h ~= nil and h.inst == inst and os.clock() - h.at >= need * 0.8 - 0.1
end

-- Use held on a site, or on the bomb, for as long as it takes: planted, or
-- defused. True if it was.
local function use(m, plr, inst)
	local b = m.bomb
	if m.at ~= "live" or not b or not m:isIn(plr) then return false end
	if b.state == "planted" and inst == b.model then
		if m.side[plr] == m.attackers or not longEnough(m, plr, inst, seconds("mp_defusetime", 7)) then return false end
		b.defused, b.state, b.boom = true, "defused", nil
		b.model:SetAttribute("UseEnabled", false)
		show(m)
		m:points(plr, Rules.POINTS.defuse, "DEFUSED")
		m:medal(plr, "defused")
		m:tellEvent(nil, "defused", plr.DisplayName)
		return true
	end
	if b.state ~= "carried" or b.carrier ~= plr then return false end
	for _, s in ipairs(m.sites) do
		if s.part == inst and longEnough(m, plr, inst, seconds("mp_planttime", 5)) then
			plant(m, plr, s)
			return true
		end
	end
	return false
end

--=====================================================================
-- THE ROUNDS
--=====================================================================

local function setUp(m)
	putAway(m)
	for _, s in ipairs(m.sites) do
		useable(s.part, "Plant", "the bomb", seconds("mp_planttime", 5), m.attackers, "MpBomb")
		m:mark(s.entry, "Planted", false)
		m:mark(s.entry, "Owner", m:other(m.attackers))
	end
	m.holds = {}
	m.bomb = { state = "gone" }
end

local function bang(m)
	local b = m.bomb
	local at = b.at + Vector3.new(0, 1, 0)
	b.exploded = true
	putAway(m)
	b.state = "gone"
	b.boom = nil
	show(m)
	m:tellEvent(nil, "boom", at)
	m:slow("blast")
	pcall(G.Explode, at, { grade = "large", radius = 55, damage = 700, attacker = b.planter and b.planter.Parent and m:body(b.planter) or nil, cause = "bomb" })
end

-- THE LAST OF A SIDE, with two or more still against them: whose round it is
-- to win alone (m.lone[side] = { who, how many }).
local function alone(m, side, ours, theirs)
	if not m.lone[side] and #ours == 1 and #theirs >= 2 then m.lone[side] = { who = ours[1], against = #theirs } end
end

-- One round, from the countdown to who won it.
local function playRound(m)
	m.attackers = Rules.Swapped(m.round - 1, m.def.swap) and "CT" or "T"
	m:set("Round", m.round)
	m:set("Attackers", m.attackers)
	setUp(m)
	show(m)
	local wait_ = m.round == 1 and G.Get("mp_countdown") or G.Get("mp_freezetime")
	if not m:kickoff(math.max(tonumber(wait_) or 6, 1)) then return nil end

	local began = { attackers = m:living(m.attackers), defenders = m:living(m:other(m.attackers)) }
	-- (To a player, if there is one attacking.)
	local people = {}
	for _, plr in ipairs(began.attackers) do
		if not m:isBot(plr) then table.insert(people, plr) end
	end
	if #people == 0 then people = began.attackers end
	if #people > 0 then give(m, people[math.random(#people)]) end
	m:phase("live", m.minutes > 0 and m.minutes * 60 or nil)
	m:release()
	m.lone, m.lastKill = {}, nil

	while m.on and not m.ended do
		task.wait(0.1)
		if not m.on or #m:players() == 0 then return nil end
		local b, t = m.bomb, Core.now()
		local living = m:living(m.attackers)
		local against = m:living(m:other(m.attackers))
		m:set("Alive" .. m.attackers, #living)
		m:set("Alive" .. m:other(m.attackers), #against)
		alone(m, m.attackers, living, against)
		alone(m, m:other(m.attackers), against, living)
		if b.state == "carried" then
			b.last = b.carrier and m:where(b.carrier) or b.last
			if not (b.carrier and m:alive(b.carrier)) then
				down(m, b.last or Vector3.new(0, 10, 0), "dropped")
			end
		elseif b.state == "dropped" then
			for _, plr in ipairs(living) do
				local at = m:where(plr)
				if at and (at - b.at).Magnitude < REACH then
					give(m, plr)
					break
				end
			end
		elseif b.state == "planted" and t >= b.boom then
			bang(m)
		end
		local side, why = Rules.Round({
			attackers = #began.attackers, defenders = #began.defenders,
			aliveA = #living, aliveD = #m:living(m:other(m.attackers)),
			planted = b.state == "planted", exploded = b.exploded, defused = b.defused,
			timeUp = m.till ~= nil and t >= m.till,
		})
		if side then return side == "attackers" and m.attackers or m:other(m.attackers), why end
	end
	return nil
end

local function play(m)
	m.round = 0
	while m.on do
		m.round += 1
		local side, why = playRound(m)
		if m.ended then return "draw", m.ended end
		if not side then return nil end
		m:add(side, 1)
		m:set("RoundWinner", side)
		m:set("Why", why)
		-- THE LAST KILL, or the bomb made safe, slowed -- longer when it wins
		-- the match -- before who won is said. (The bomb going off: bang. A
		-- round that ran out of time just ends.)
		local won = Rules.Winner(m:sides(), m.limit, false)
		local lone, final = m.lone[side], m.lastKill
		if lone then m:medal(lone.who, "clutch", "1 v " .. lone.against) end
		if won and final and Core.now() - final.at < 1 and m.side[final.who] == side then m:medal(final.who, "final") end
		if why ~= Rules.TIME_UP then
			m:slow(won and "final" or "kill")
		elseif won then
			m:slow("finish")
		end
		for _, s in ipairs(m.sites) do s.part:SetAttribute("UseEnabled", false) end
		if m.bomb.model then m.bomb.model:SetAttribute("UseEnabled", false) end
		m:linger(false)
		if not m.on then return nil end
		m:phase("roundover", ROUND_OVER)
		local till = Core.now() + ROUND_OVER
		while m.on and Core.now() < till do task.wait(0.1) end
		if not m.on then return nil end
		local winner = Rules.Winner(m:sides(), m.limit, false)
		if winner then return winner, "Round limit reached" end
		-- Nobody on one side any more, and nobody to play against.
		local n = m:counts()
		if n.CT == 0 and n.T == 0 then return nil end
		if (n.CT == 0 or n.T == 0) and m.hadBoth then return n.CT == 0 and "T" or "CT", "The other team left" end
		if n.CT > 0 and n.T > 0 then m.hadBoth = true end
	end
	return nil
end

return Core.Mode("SearchAndDestroy", {
	Name = "Search and Destroy",
	play = play,
	begin = function(m)
		m.sites, m.holds, m.bomb, m.use = {}, {}, { state = "gone" }, use
		for i, part in ipairs(Core.sorted(Core.tagged("mp_bombsite"), "Site")) do
			local letter = part:GetAttribute("Site")
			letter = type(letter) == "string" and letter ~= "" and letter:sub(1, 1):upper() or string.char(64 + math.min(i, 26))
			part.Anchored = true
			table.insert(m.sites, {
				part = part, letter = letter,
				entry = m:objective("Site" .. i, { Kind = "site", Letter = letter, At = part.Position, Frame = part.CFrame, Size = part.Size, Active = true }),
			})
		end
	end,
	killed = function(m, victim, killer)
		local b = m.bomb
		if killer and b and b.carrier == victim then
			m:points(killer, Rules.POINTS.carrier, "BOMB CARRIER")
			m:medal(killer, "carrier")
		end
		m.lastKill = killer and { who = killer, at = Core.now() } or nil
		dropIf(m, victim)
	end,
	left = function(m, plr)
		if m.holds then m.holds[plr] = nil end
		dropIf(m, plr)
	end,
	on = {
		UseHolding = function(m, plr, inst, holding)
			if m.holds then m.holds[plr] = holding and { inst = inst, at = os.clock() } or nil end
		end,
		Used = use,
	},
	clear = function(m)
		putAway(m)
		for _, s in ipairs(m.sites or {}) do
			if s.part.Parent then
				CollectionService:RemoveTag(s.part, "GlacierUse")
				s.part:SetAttribute("UseEnabled", nil)
			end
		end
		m.bomb, m.sites, m.holds = nil, nil, nil
	end,
})
