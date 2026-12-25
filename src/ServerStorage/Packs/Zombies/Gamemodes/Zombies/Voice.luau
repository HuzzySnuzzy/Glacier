-- ModuleScript: Gamemodes/Zombies/Voice
--
-- THE FOUR, TALKING (Cast: who they are; Lines: what they say). Each player
-- in a game is one of the four. When something happens -- a perk drunk, the
-- crate moving on, a teammate down, a kill now and then -- the one it
-- happened to may say something, and everyone within earshot sees it as a
-- subtitle (and hears it, once the line has its recording: Lines).
--
-- KEPT NATURAL:
--   * Lines are dealt like cards: every line of a moment is said once, in a
--     shuffled order, before any is said again -- and never the same one
--     twice running across a reshuffle.
--   * Each moment has a chance, and a least time between two of a
--     speaker's lines of it (MOMENTS): a kill is remarked on now and then,
--     not every time; a perk drunk always is.
--   * Small talk (a kill, an idle thought) waits for everyone to have been
--     quiet a while; nobody starts a line while still saying the last,
--     unless it matters (going down, a perk, the crate).
--   * BANTER: two of them close together, nothing at them, everyone quiet:
--     now and then an exchange between those two, line by line -- each
--     exchange said once before any comes round again, the same two not
--     again for several minutes.
--
-- THE SOLDIERS (the mode's companions) can be one of the four too -- one
-- no player is: players come first, and a player who needs one a soldier
-- has takes it (the soldier goes back to its own name, or takes another
-- nobody has). A soldier who is one of the four is called it (env.
-- crewCharacter) and talks like any player. sv_zombies_bot_characters 0:
-- soldiers keep their own names and say nothing.
--
-- sv_zombies_voices 0 (the lobby's Character Voices) keeps them quiet. The
-- lines are clean (Lines); a swear that slips into one shows as #@$% all
-- the same (Bleep).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local Cast = require(script.Parent:WaitForChild("Cast"))
local Lines = require(script.Parent:WaitForChild("Lines"))
local Bleep = require(script.Parent:WaitForChild("Bleep"))

local Voice = {}

-- WHEN. chance: of it being said at all; cooldown: least seconds between
-- two of a speaker's lines of this moment; level: 1 small talk (waits for
-- quiet), 2 said unless they're mid-line, 3 always.
Voice.MOMENTS = {
	intro = { chance = 1, cooldown = 0, level = 2 },
	round_start = { chance = 0.7, cooldown = 0, level = 2 },
	round_end = { chance = 0.5, cooldown = 0, level = 2 },
	special = { chance = 1, cooldown = 0, level = 3 },
	kill = { chance = 0.12, cooldown = 30, level = 1 },
	headshot = { chance = 0.25, cooldown = 35, level = 1 },
	melee_kill = { chance = 0.3, cooldown = 35, level = 1 },
	multikill = { chance = 0.8, cooldown = 40, level = 2 },
	crawler = { chance = 0.5, cooldown = 90, level = 1 },
	last_zombie = { chance = 0.6, cooldown = 60, level = 2 },
	hurt_low = { chance = 0.6, cooldown = 45, level = 2 },
	downed = { chance = 1, cooldown = 0, level = 3 },
	teammate_down = { chance = 1, cooldown = 8, level = 3 },
	revived = { chance = 1, cooldown = 0, level = 3 },
	reviving = { chance = 0.8, cooldown = 0, level = 2 },
	perk = { chance = 1, cooldown = 0, level = 3 },
	box_good = { chance = 1, cooldown = 0, level = 3 },
	box_bad = { chance = 1, cooldown = 0, level = 3 },
	box_special = { chance = 1, cooldown = 0, level = 3 },
	box_move = { chance = 1, cooldown = 0, level = 3 },
	upgrade = { chance = 1, cooldown = 0, level = 3 },
	wallbuy = { chance = 0.5, cooldown = 60, level = 2 },
	door = { chance = 0.6, cooldown = 30, level = 2 },
	power = { chance = 1, cooldown = 0, level = 3 },
	powerup = { chance = 0.9, cooldown = 8, level = 2 },
	trap = { chance = 0.7, cooldown = 60, level = 2 },
	teleport = { chance = 1, cooldown = 10, level = 2 },
	egg = { chance = 0.8, cooldown = 30, level = 2 },
	idle = { chance = 1, cooldown = 0, level = 1 },
	gameover = { chance = 1, cooldown = 0, level = 3 },
	deny_points = { chance = 0.5, cooldown = 40, level = 1 },
	-- Crafting (Craft) and the shield (Shield).
	craft_part = { chance = 0.8, cooldown = 20, level = 2 },
	craft_built = { chance = 1, cooldown = 0, level = 3 },
	shield_take = { chance = 0.8, cooldown = 30, level = 2 },
	shield_broke = { chance = 1, cooldown = 0, level = 3 },
}

Voice.HEAR = 100            -- studs: who sees (and hears) a line, besides its speaker
Voice.QUIET = 7             -- seconds everyone near must have been quiet before small talk
Voice.MULTIKILL = 3         -- kills...
Voice.MULTIKILL_WINDOW = 1.5   -- ...within this many seconds: a multikill
Voice.BANTER_EVERY = 12     -- seconds between looks for two of them together
Voice.BANTER_RANGE = 22     -- studs apart, at most
Voice.BANTER_CALM = 20      -- studs: no zombie this near either of them
Voice.BANTER_GAP = 100      -- seconds, at least, between two exchanges
Voice.BANTER_PAIR_GAP = 300 -- seconds before the same two banter again
Voice.BANTER_CHANCE = 0.35  -- each look that finds two who could
Voice.IDLE_CHANCE = 0.35    -- each break, of one of them musing aloud

local env = nil
local generation = 0
local assigned = {}         -- [Player] = cast entry
local decks = {}            -- [key] = { order, i, last }
local lastSaid = {}         -- [Player] = { [moment] = time }
local busyUntil = {}        -- [Player] = time their line is over
local lastAny = -math.huge  -- when anyone last said anything
local banterAt = -math.huge
local pairAt = {}           -- ["gerrit|horst"] = time
local kills = {}            -- [Player] = { times }
local breakState = { phase = nil, since = 0, done = false }

local function now() return GameClock.Now() end   -- (their recordings slow, and stop, with the game)

function Voice.Enabled()
	return Config.Get("sv_zombies_voices") ~= false
end

-- Soldiers can be one of the four (sv_zombies_bot_characters).
function Voice.CrewEnabled()
	return Config.Get("sv_zombies_bot_characters") ~= false
end

local function isPlayer(x)
	return typeof(x) == "Instance" and x:IsA("Player")
end

local function castById(id)
	for _, c in ipairs(Cast) do
		if c.id == id then return c end
	end
	return nil
end

local function hexOf(c)
	return ("%02x%02x%02x"):format(math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end

--=====================================================================
-- WHO IS WHO
--=====================================================================

local function publishOn(plr, c)
	plr:SetAttribute("ZombiesCharacter", c and c.name or nil)
	plr:SetAttribute("ZombiesCharacterId", c and c.id or nil)
	plr:SetAttribute("ZombiesCharacterColour", c and c.colour or nil)
	-- A soldier: called it (or its own name again), in its colour.
	if not isPlayer(plr) and env and env.crewCharacter then
		pcall(env.crewCharacter, plr, c)
	end
end

-- A soldier's one of the four, or nil (its own name again).
local function setCrew(model, c)
	if assigned[model] == c then return end
	assigned[model] = c
	if model.Parent then publishOn(model, c) end
end

-- One of the four nobody (player or soldier) is, or nil.
local function freeCharacter()
	local used = {}
	for p, c in pairs(assigned) do
		if p.Parent then used[c.id] = true end
	end
	local free = {}
	for _, c in ipairs(Cast) do
		if not used[c.id] then table.insert(free, c) end
	end
	return #free > 0 and free[math.random(1, #free)] or nil
end

-- One of the four for `plr`: the one they asked for (zombies_character) if
-- no other player is it, else one nobody is (a soldier's only if it must
-- be), else the one fewest players are. A soldier who was it lets it go.
local function assign(plr)
	local used, crewHas = {}, {}
	for p, c in pairs(assigned) do
		if p ~= plr and p.Parent then
			if isPlayer(p) then used[c.id] = (used[c.id] or 0) + 1 else crewHas[c.id] = true end
		end
	end
	local want = castById(tostring(plr:GetAttribute("ZombiesWantCharacter") or ""))
	local pick = nil
	if want and not used[want.id] then pick = want end
	if not pick then
		local free, crewOnly = {}, {}
		for _, c in ipairs(Cast) do
			if not used[c.id] then table.insert(crewHas[c.id] and crewOnly or free, c) end
		end
		if #free > 0 then
			pick = free[math.random(1, #free)]
		elseif #crewOnly > 0 then
			pick = crewOnly[math.random(1, #crewOnly)]
		else
			local fewest = math.huge
			for _, c in ipairs(Cast) do
				if (used[c.id] or 0) < fewest then pick, fewest = c, used[c.id] or 0 end
			end
		end
	end
	assigned[plr] = pick
	publishOn(plr, pick)
	for p, c in pairs(assigned) do
		if c == pick and not isPlayer(p) then setCrew(p, nil) end
	end
	return pick
end

-- Who `who` is: a player always one of the four; a soldier, if it is one.
function Voice.CharacterOf(who)
	if typeof(who) ~= "Instance" then return nil end
	if isPlayer(who) then return assigned[who] or assign(who) end
	return assigned[who]
end

-- Asked for by name ("einar", "Maude"...): theirs now, swapped with whoever had it.
function Voice.Choose(plr, name)
	local want = nil
	for _, c in ipairs(Cast) do
		if string.lower(c.id) == string.lower(tostring(name)) or string.lower(c.name) == string.lower(tostring(name)) then want = c end
	end
	if not want then
		local names = {}
		for _, c in ipairs(Cast) do table.insert(names, c.name) end
		return false, "pick one of: " .. table.concat(names, ", ")
	end
	plr:SetAttribute("ZombiesWantCharacter", want.id)
	local mine = assigned[plr]
	for p, c in pairs(assigned) do
		if p ~= plr and c == want and p.Parent then
			if isPlayer(p) then
				assigned[p] = mine or assign(p)
				publishOn(p, assigned[p])
			else
				setCrew(p, nil)
			end
		end
	end
	assigned[plr] = want
	publishOn(plr, want)
	return true, "you are " .. want.full
end

-- Everyone in the game one of the four; anyone gone let go. Then the
-- soldiers: each without one takes one nobody is, while there is one.
function Voice.Sync()
	local crew = {}
	if env and env.crew then
		for _, model in ipairs(env.crew()) do crew[model] = true end
	end
	for p in pairs(assigned) do
		if not p.Parent then
			assigned[p], lastSaid[p], busyUntil[p], kills[p] = nil, nil, nil, nil
		elseif not isPlayer(p) and not (crew[p] and Voice.CrewEnabled()) then
			setCrew(p, nil)
		end
	end
	if env and env.joined then
		for _, p in ipairs(env.joined()) do
			if not assigned[p] then assign(p) end
		end
	end
	if Voice.CrewEnabled() then
		for model in pairs(crew) do
			if not assigned[model] then
				local c = freeCharacter()
				if not c then break end
				setCrew(model, c)
			end
		end
	end
end

--=====================================================================
-- WHAT TO SAY
--=====================================================================

-- The next line of a list, dealt like a card from a shuffled deck.
local function deal(key, list)
	if type(list) ~= "table" or #list == 0 then return nil end
	local d = decks[key]
	if not d or #d.order ~= #list then
		d = { order = {}, i = 0, last = nil }
		decks[key] = d
	end
	if d.i >= #d.order then
		local order = {}
		for i = 1, #list do order[i] = i end
		for i = #order, 2, -1 do
			local j = math.random(1, i)
			order[i], order[j] = order[j], order[i]
		end
		-- Never the same line twice running across a reshuffle.
		if #order > 1 and order[1] == d.last then order[1], order[2] = order[2], order[1] end
		d.order, d.i = order, 0
	end
	d.i += 1
	d.last = d.order[d.i]
	return list[d.last]
end

-- The list of lines a moment means for one of the four (sub: which perk,
-- which power-up, which special round).
local function listFor(c, moment, sub)
	local mine = Lines[c.id]
	if type(mine) ~= "table" then return nil, moment end
	if moment == "perk" then
		local perks = mine.perk or {}
		local own = sub and perks[sub]
		-- Its own taste more often than not; a burp or a grimace otherwise.
		if type(own) == "table" and #own > 0 and (math.random() < 0.6 or type(perks.any) ~= "table") then
			return own, "perk." .. sub
		end
		return perks.any, "perk.any"
	elseif moment == "powerup" or moment == "special" then
		local group = mine[moment]
		local list = type(group) == "table" and sub and group[sub] or nil
		if list then return list, moment .. "." .. sub end
		if moment == "special" then return mine.round_start, "round_start" end
		return nil, moment
	end
	return mine[moment], moment
end

-- A line's words and its recording.
local function textOf(line)
	if type(line) == "table" then return tostring(line.text or ""), line.sound end
	return tostring(line), nil
end

-- How long a line is up: about as long as it takes to read.
local function lengthOf(text)
	return math.clamp(1.6 + #text * 0.055, 2, 7)
end

local function positionOf(p)
	if typeof(p) == "Instance" and p:IsA("Model") then
		return p.Parent and p:GetPivot().Position or nil
	end
	if env and env.positionOf then
		local ok, at = pcall(env.positionOf, p)
		if ok and typeof(at) == "Vector3" then return at end
	end
	return nil
end

-- Out loud: to the speaker and everyone within earshot.
local function speak(plr, c, line, ctx)
	local text, sound = textOf(line)
	if text == "" then return 0 end
	if ctx and ctx.name then text = text:gsub("{name}", tostring(ctx.name)) end
	-- Clean, always: a swear that slipped into a line is bleeped (Bleep).
	text = Bleep.Text(text)
	local len = lengthOf(text)
	local t = now()
	busyUntil[plr] = t + len
	lastAny = t
	local from = positionOf(plr)
	for _, p in ipairs(game:GetService("Players"):GetPlayers()) do
		local hears = p == plr
		if not hears and from then
			local at = positionOf(p)
			hears = at ~= nil and (at - from).Magnitude <= Voice.HEAR
		end
		if hears and env and env.event then
			env.event(p, "voice", plr, c.name, hexOf(c.colour), text, sound, len)
		end
	end
	return len
end

-- Whether a player is near enough to hear a line said at `at`.
local function heard(at)
	if not at then return false end
	for _, p in ipairs(game:GetService("Players"):GetPlayers()) do
		local pAt = positionOf(p)
		if pAt and (pAt - at).Magnitude <= Voice.HEAR then return true end
	end
	return false
end

-- Those on their feet who can speak: players, and soldiers who are one of
-- the four (with a player near enough to hear them).
local function standingPlayers()
	local out = {}
	if env and env.players then
		for _, p in ipairs(env.players()) do
			if isPlayer(p) then table.insert(out, p) end
		end
	end
	if env and env.crew then
		for _, model in ipairs(env.crew()) do
			if assigned[model] and model:GetAttribute("Downed") ~= true and heard(positionOf(model)) then
				table.insert(out, model)
			end
		end
	end
	return out
end

-- SOMETHING HAPPENED TO `who` (a Player, or a soldier who is one of the
-- four; nil: one of those on their feet, at random): they may say something
-- about it. ctx: sub (which perk /
-- power-up / special round), name (for {name}: a teammate's character).
function Voice.Say(who, moment, ctx)
	if not Voice.Enabled() then return false end
	ctx = ctx or {}
	if who == nil then
		local list = standingPlayers()
		if #list == 0 then return false end
		who = list[math.random(1, #list)]
	end
	if typeof(who) ~= "Instance" or not who.Parent then return false end
	if not isPlayer(who) and not (assigned[who] and heard(positionOf(who))) then return false end
	local rule = Voice.MOMENTS[moment]
	if not rule then return false end
	local c = Voice.CharacterOf(who)
	if not c then return false end
	local t = now()
	if math.random() > (ctx.chance or rule.chance) then return false end
	lastSaid[who] = lastSaid[who] or {}
	if t - (lastSaid[who][moment] or -math.huge) < rule.cooldown then return false end
	if rule.level <= 2 and t < (busyUntil[who] or 0) then return false end
	if rule.level <= 1 and t - lastAny < Voice.QUIET then return false end
	local list, key = listFor(c, moment, ctx.sub)
	local line = deal(c.id .. "|" .. tostring(key), list)
	if not line then return false end
	lastSaid[who][moment] = t
	speak(who, c, line, ctx)
	return true
end

-- A teammate's name, as their character: for {name}.
function Voice.NameOf(plr)
	local c = Voice.CharacterOf(plr)
	if c then return c.name end
	if env and env.nameOf then
		local ok, name = pcall(env.nameOf, plr)
		if ok and type(name) == "string" then return name end
	end
	return (typeof(plr) == "Instance" and plr.Name) or "you"
end

-- A KILL by `plr`: now and then a word on it; three in a moment, a
-- multikill (said far more often).
function Voice.Kill(plr, headshot, melee)
	if typeof(plr) ~= "Instance" or not (isPlayer(plr) or assigned[plr]) then return end
	local t = now()
	local list = kills[plr] or {}
	kills[plr] = list
	table.insert(list, t)
	while list[1] and t - list[1] > Voice.MULTIKILL_WINDOW do table.remove(list, 1) end
	if #list >= Voice.MULTIKILL then
		kills[plr] = {}
		if Voice.Say(plr, "multikill") then return end
	end
	if melee then
		if Voice.Say(plr, "melee_kill") then return end
	elseif headshot then
		if Voice.Say(plr, "headshot") then return end
	end
	Voice.Say(plr, "kill")
end

--=====================================================================
-- BANTER AND IDLE THOUGHTS
--=====================================================================

local function calm(at)
	if not (env and env.zombies) then return true end
	for _, z in ipairs(env.zombies()) do
		local root = typeof(z) == "Instance" and z.PrimaryPart
		if root and (root.Position - at).Magnitude < Voice.BANTER_CALM then return false end
	end
	return true
end

-- The exchanges between exactly these two (by character id).
local function exchangesFor(a, b)
	local out = {}
	for _, ex in ipairs(Lines.banter or {}) do
		local who = {}
		local count = 0
		for _, step in ipairs(ex) do
			if not who[step[1]] then
				who[step[1]] = true
				count += 1
			end
		end
		if count == 2 and who[a] and who[b] then table.insert(out, ex) end
	end
	return out
end

local function tryBanter()
	if not Voice.Enabled() then return end
	local t = now()
	if t - banterAt < Voice.BANTER_GAP or t - lastAny < Voice.QUIET then return end
	if math.random() > Voice.BANTER_CHANCE then return end
	local list = standingPlayers()
	local pairsFound = {}
	for i = 1, #list do
		for j = i + 1, #list do
			local a, b = list[i], list[j]
			local ca, cb = assigned[a], assigned[b]
			local pa, pb = positionOf(a), positionOf(b)
			if ca and cb and ca ~= cb and pa and pb and (pa - pb).Magnitude <= Voice.BANTER_RANGE
				and (isPlayer(a) or isPlayer(b) or heard(pa))
				and t >= (busyUntil[a] or 0) and t >= (busyUntil[b] or 0) and calm(pa) and calm(pb) then
				local ids = { ca.id, cb.id }
				table.sort(ids)
				local key = ids[1] .. "|" .. ids[2]
				if t - (pairAt[key] or -math.huge) >= Voice.BANTER_PAIR_GAP then
					table.insert(pairsFound, { a = a, b = b, key = key, ids = ids })
				end
			end
		end
	end
	if #pairsFound == 0 then return end
	local pick = pairsFound[math.random(1, #pairsFound)]
	local options = exchangesFor(pick.ids[1], pick.ids[2])
	local ex = deal("banter|" .. pick.key, options)
	if not ex then return end
	banterAt, pairAt[pick.key] = t, t
	local byId = { [assigned[pick.a].id] = pick.a, [assigned[pick.b].id] = pick.b }
	local gen = generation
	task.spawn(function()
		for _, step in ipairs(ex) do
			if gen ~= generation then return end
			local p = byId[step[1]]
			local c = p and assigned[p]
			-- One of them gone, down or wandered off: the rest goes unsaid.
			if not (p and p.Parent and c and c.id == step[1]) then return end
			local stillHere = false
			for _, s in ipairs(standingPlayers()) do
				if s == p then stillHere = true end
			end
			if not stillHere then return end
			local len = speak(p, c, step[2], nil)
			GameClock.Wait(len + 0.35)
		end
	end)
end

-- One idle thought a break, now and then, a few seconds in.
local function tryIdle()
	local phase = env and env.phase and env.phase() or nil
	if phase ~= breakState.phase then
		breakState.phase, breakState.since, breakState.done = phase, now(), false
	end
	if phase ~= "break" or breakState.done then return end
	if now() - breakState.since < 5 then return end
	breakState.done = true
	if math.random() < Voice.IDLE_CHANCE then Voice.Say(nil, "idle") end
end

--=====================================================================
-- ON AND OFF (the mode's Start and Stop)
--=====================================================================

-- e: the mode's env -- joined(), players() (on their feet), positionOf,
-- phase(), zombies(), event(plr, ...).
function Voice.Start(e)
	env = e
	generation += 1
	local gen = generation
	task.spawn(function()
		local nextBanter = now() + 20
		while gen == generation do
			task.wait(1)
			pcall(Voice.Sync)
			pcall(tryIdle)
			if now() >= nextBanter then
				nextBanter = now() + Voice.BANTER_EVERY
				local ok, err = pcall(tryBanter)
				if not ok then warn("[Zombies] banter: " .. tostring(err)) end
			end
		end
	end)
end

function Voice.Stop()
	generation += 1
	for p in pairs(assigned) do
		if p.Parent then publishOn(p, nil) end
	end
	assigned, lastSaid, busyUntil, kills = {}, {}, {}, {}
end

return Voice
