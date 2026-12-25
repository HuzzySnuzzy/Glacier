-- ModuleScript: BotBrain (Multiplayer/Gamemodes/TeamDeathmatch/Core)
--
-- HOW A BOT PLAYS: a behaviour of NPCServer's (docs/NPC.md) for the kind
-- "mp_bot". The engine sees, aims, shoots, reloads and finds the way; this
-- says what it is up to:
--
--   somebody in sight    it drops what it was doing and fights
--   badly hurt           it may break off, get out of sight and wait to mend
--   lost sight of them   it may go after them for a few seconds, or let go
--   shot from behind     a moment later it turns to look
--   otherwise            it gets on with THE JOB: what a player of that mode
--                        would be doing (Jobs, below, one for each)
--
-- On the way it runs and sprints by turns, looks aside, hops now and then;
-- where it gets to it stands or crouches, watching the longest way out of
-- there, and moves on after a while. How much of each is its own (BotRules'
-- Temper), and so is how well it shoots (Skill).
--
-- It knows what a player would: the objectives, where shooting was heard,
-- what its own side is off to. Never where anyone is that it has not seen.

local BotRules = require(script.Parent:WaitForChild("BotRules"))

local Brain = {}

local random = math.random
local function rand(lo, hi) return lo + (hi - lo) * random() end
local function xyz(v) return { x = v.X, y = v.Y, z = v.Z } end
local function flat(v) return Vector3.new(v.X, 0, v.Z) end

local STUCK_AFTER = 2.5      -- seconds without getting anywhere, and it goes somewhere else
local STUCK_MOST = 5         -- this often in a row, and it is put back at a spawn

--=====================================================================
-- THE JOBS
--=====================================================================

-- A job: { kind, index (which of them), goal, within, stay (seconds there),
-- sprint, walk, crouch, watch (a point to keep an eye on), work ({ inst,
-- need }: use held on it that long), over() (not worth doing any more) }.
local Jobs = {}

-- OUT LOOKING FOR A FIGHT: deathmatch, and whenever there is nothing better.
function Jobs.Hunt(bot, ai)
	local crew, me = bot.crew, ai.memory
	local from = ai:Position()
	local loud = crew:Loud(from)
	if loud and random() < 0.45 then
		return { kind = "noise", goal = crew:Near(loud, 4, 16), within = 5, stay = rand(0.4, 2), sprint = random() < bot.temper.sprint, watch = loud }
	end
	me.been = me.been or {}
	local points, side = crew:Points(), bot.m.side[bot]
	for _, p in ipairs(points) do p.theirs = bot.m.def.teams and p.side ~= nil and p.side ~= bot.m:spawnSide(side) end
	local i = BotRules.Hunt(points, xyz(from), me.been, crew:Taken(bot, "hunt"), os.clock(), random)
	if not i then return { kind = "wander", goal = crew:Near(from, 12, 40), within = 4, stay = rand(1, 3) } end
	me.been[i] = os.clock()
	local camp = random() < bot.temper.camp and not points[i].theirs
	return {
		kind = "hunt", index = i, goal = crew:Near(points[i].at, 0, 9), within = 4,
		stay = camp and rand(4, 10) or rand(0.2, 2.2), crouch = camp and random() < 0.5,
		sprint = random() < bot.temper.sprint,
	}
end

-- Somewhere inside a zone, on its floor.
local function within(crew, part, share)
	local s = part.Size
	local spot = (part.CFrame * CFrame.new((random() - 0.5) * s.X * share, 0, (random() - 0.5) * s.Z * share)).Position
	return crew:Floor(spot) or crew:Floor(part.Position) or part.Position
end

-- HARDPOINT: in it, or watching the ways into it.
function Jobs.Hardpoint(bot, ai)
	local m, crew, me = bot.m, bot.crew, ai.memory
	local hp = m.hp
	local zone = hp and hp.at and hp.zones[hp.at]
	if not zone or m.at ~= "live" then return Jobs.Hunt(bot, ai) end
	if me.zone ~= hp.at then me.zone, me.guard = hp.at, random() < 0.35 end
	local function over() return m.hp ~= hp or hp.at ~= me.zone end
	-- (Nobody of ours in it: watching it is no use.)
	if me.guard and hp.owner == bot.side then
		return {
			kind = "watch", goal = crew:Near(zone.part.Position, 16, 40), within = 4, stay = rand(4, 11), crouch = random() < 0.35,
			sprint = random() < bot.temper.sprint, watch = zone.part.Position, over = over,
		}
	end
	return {
		kind = "hold", goal = within(crew, zone.part, 0.75), within = 2.5, stay = rand(3, 8), crouch = random() < 0.3,
		sprint = random() < bot.temper.sprint, over = over,
	}
end

-- DOMINATION: a flag to take, or one to mind.
function Jobs.Domination(bot, ai)
	local m, crew = bot.m, bot.crew
	local flags = m.flags
	if not flags or #flags == 0 or m.at ~= "live" then return Jobs.Hunt(bot, ai) end
	local list = {}
	for i, f in ipairs(flags) do
		local p = xyz(f.part.Position)
		p.owner, p.p, p.contested = f.owner, f.p, f.contested
		list[i] = p
	end
	local i = BotRules.Flag(list, bot.side, xyz(ai:Position()), crew:Taken(bot, "flag"), random)
	local flag = flags[i]
	local ours = flag.owner == bot.side
	if ours and (flag.p or 0) == 0 then
		-- All ours, or near enough: somewhere by it, or out after them.
		if random() < 0.5 then return Jobs.Hunt(bot, ai) end
		return {
			kind = "flag", index = i, goal = crew:Near(flag.part.Position, 8, 28), within = 4, stay = rand(5, 12), crouch = random() < 0.35,
			sprint = random() < bot.temper.sprint, watch = flag.part.Position,
			over = function() return m.flags ~= flags end,
		}
	end
	return {
		kind = "flag", index = i, goal = within(crew, flag.part, 0.65), within = 2.5, stay = 25, crouch = random() < 0.25,
		sprint = random() < bot.temper.sprint,
		over = function() return m.flags ~= flags or (flag.owner == bot.side and (flag.p or 0) == 0) end,
	}
end

-- SEARCH AND DESTROY.
function Jobs.SearchAndDestroy(bot, ai)
	local m, crew = bot.m, bot.crew
	local b, sites = m.bomb, m.sites
	if m.at ~= "live" or not b or not sites or #sites == 0 or b.state == "gone" or b.state == "defused" then return Jobs.Hunt(bot, ai) end
	local plan, state = crew:Plan(), b.state
	local function over() return m.bomb ~= b or b.state ~= state end
	local attack = bot.side == m.attackers
	local hurry = random() < bot.temper.sprint
	local at = ai:Position()

	if state == "planted" then
		if attack then
			return { kind = "guard", goal = crew:Near(b.at, 9, 30), within = 4, stay = rand(5, 12), crouch = random() < 0.45, sprint = hurry, watch = b.at, over = over }
		end
		local need = math.max(tonumber(m:setting("mp_defusetime")) or 7, 0.1)
		local left = (b.boom or 0) - workspace:GetServerTimeNow()
		if not BotRules.TimeToDefuse(left, need, (b.at - at).Magnitude) then
			-- Too late: out of there.
			local far, best = -1, nil
			for _, p in ipairs(crew:Points()) do
				local d = (p.at - b.at).Magnitude - (p.at - at).Magnitude * 0.5
				if d > far then far, best = d, p.at end
			end
			return { kind = "run", goal = best or at, within = 6, stay = left + 2, sprint = true, over = over }
		end
		local taken = false
		for who, hold in pairs(m.holds) do
			if who ~= bot and hold.inst == b.model then taken = true end
		end
		if not taken and crew:Nearest(bot.side, b.at) == bot then
			return {
				kind = "defuse", goal = crew:Near(b.at, 1.6, 2.6), within = 1.8, stay = need + 6, sprint = true, watch = b.at,
				work = { inst = b.model, need = need, at = b.at }, over = over,
			}
		end
		return { kind = "cover", goal = crew:Near(b.at, 5, 20), within = 3.5, stay = rand(3, 7), crouch = random() < 0.3, sprint = true, over = over }
	end

	if attack then
		if state == "dropped" then
			if crew:Nearest(bot.side, b.at) == bot then return { kind = "fetch", goal = b.at, within = 2.5, stay = 1.5, sprint = true, over = over } end
			return { kind = "cover", goal = crew:Near(b.at, 6, 22), within = 4, stay = rand(2, 5), sprint = hurry, watch = b.at, over = over }
		end
		local site = sites[plan.site] or sites[1]
		if b.carrier == bot then
			local beside = math.max(site.part.Size.X, site.part.Size.Z) / 2 + 1.2
			return {
				kind = "plant", goal = crew:Near(site.part.Position, beside, beside + 1.6), within = 2.2, stay = 20, sprint = hurry, watch = site.part.Position,
				work = { inst = site.part, need = math.max(tonumber(m:setting("mp_planttime")) or 5, 0.1), at = site.part.Position },
				over = function() return over() or b.carrier ~= bot end,
			}
		end
		-- With whoever has it, if that is a player; else on ahead to the site.
		local carrier = b.carrier
		local with = carrier and not m:isBot(carrier) and random() < 0.5 and m:where(carrier)
		if with then return { kind = "escort", goal = crew:Near(with, 5, 14), within = 5, stay = rand(1, 3), over = over } end
		return {
			kind = "site", index = plan.site, goal = crew:Near(site.part.Position, 6, 24), within = 4, stay = rand(5, 12),
			crouch = random() < 0.3, sprint = hurry, over = over,
		}
	end

	-- Defending: its own site, or the one the shooting is at.
	local post = plan.posts[bot] or 1
	local loud = crew:Loud(at)
	if loud and random() < 0.4 then
		local near = math.huge
		for i, s in ipairs(sites) do
			local d = (s.part.Position - loud).Magnitude
			if d < near then near, post = d, i end
		end
	end
	local site = sites[post] or sites[1]
	return {
		kind = "post", index = post, goal = crew:Near(site.part.Position, 5, 26), within = 4, stay = rand(7, 16), crouch = random() < 0.4,
		sprint = hurry, over = over,
	}
end

local function pickJob(bot, ai)
	local ok, job = pcall(Jobs[bot.m.id] or Jobs.Hunt, bot, ai)
	if ok and job then return job end
	if not ok and not Brain.told then
		Brain.told = true
		warn("[Multiplayer] a bot's job: " .. tostring(job))
	end
	return { kind = "wander", goal = bot.crew:Near(ai:Position(), 10, 30), within = 4, stay = rand(1, 3) }
end

--=====================================================================
-- DOING ONE
--=====================================================================

local function letGo(bot, ai)
	local me = ai.memory
	if me.work then
		me.work = nil
		if bot.m.holds then bot.m.holds[bot] = nil end
	end
	ai:Stoop(false)
end

local function drop(bot, ai)
	local me = ai.memory
	letGo(bot, ai)
	bot.job, me.job = nil, nil
	if me.ordered then
		me.ordered = nil
		ai:Order(nil)
	end
end

local function begin(bot, ai, job, now)
	local me = ai.memory
	letGo(bot, ai)
	bot.job, me.job = job, job
	job.till = now + 45
	me.ordered = true
	me.still, me.stillAt = now, ai:Position()
	me.spell, me.running = now + rand(2, 6), job.sprint == true
	me.nextGlance = now + rand(1, 4)
	ai:Order(job.goal, { within = job.within or 3, sprint = job.sprint, walk = job.walk, face = job.watch, fight = job.work == nil })
end

-- On its way: by turns running and sprinting, an eye to the side, a hop.
local function going(bot, ai, job, now)
	local me, temper = ai.memory, bot.temper
	if now >= me.spell then
		me.running = job.sprint == true and not me.running
		me.spell = now + (me.running and rand(3, 8) or rand(1.5, 4))
		ai:Sprint(me.running)
	end
	if now >= me.nextGlance then
		me.nextGlance = now + rand(1.6, 4.5)
		if random() < temper.look and not me.running then
			ai:Glance((random() < 0.5 and -1 or 1) * rand(25, 75), rand(0.4, 1.1))
		elseif random() < temper.hop then
			ai:Jump()
		end
	end
	-- Getting nowhere: a hop, then somewhere else, and in the end back to a
	-- spawn.
	local at = ai:Position()
	if flat(at - me.stillAt).Magnitude > 3 or math.abs(at.Y - me.stillAt.Y) > 3 then
		me.still, me.stillAt = now, at
		me.stuck = 0
	elseif now - me.still > STUCK_AFTER then
		me.stuck = (me.stuck or 0) + 1
		if me.stuck >= STUCK_MOST then
			me.stuck = 0
			bot.crew:Rescue(bot)
		elseif me.stuck == 1 then
			me.still = now
			ai:Jump()
			return
		end
		drop(bot, ai)
	end
end

-- There: standing about, or at work.
local function there(bot, ai, job, now)
	local me, m = ai.memory, bot.m
	if not job.here then
		job.here = now
		job.till = now + job.stay
		me.stuck = 0
		me.nextLook = now + rand(0.5, 1.4)
		if job.crouch then ai:Stoop(true) end
	end
	local work = job.work
	if work then
		if not me.work then
			me.work = os.clock() + work.need + rand(0.05, 0.3)
			m.holds[bot] = { inst = work.inst, at = os.clock() }
			ai:Stoop(true)
			ai:Face(work.at)
		elseif os.clock() >= me.work then
			local done = m.use and m.use(m, bot, work.inst)
			letGo(bot, ai)
			if not done then drop(bot, ai) end
		end
		return
	end
	if now >= me.nextLook then
		me.nextLook = now + rand(1.1, 3.4)
		local look = bot.crew:Outlook(ai:Position(), job.watch)
		if look then ai:Face(look) end
	end
end

--=====================================================================
-- WHAT NPCServer CALLS
--=====================================================================

function Brain.Hurt(ai, _, attacker)
	local me = ai.memory
	-- Hit by someone it cannot see: it takes a moment to turn round.
	local bot = ai.data.bot
	local turn = bot and bot.turn
	if attacker and not ai:Sees() and not me.flee and not me.alarm then me.alarm = ai:Now() + rand(turn and turn[1] or 0.3, turn and turn[2] or 0.8) end
end

function Brain.Died(ai)
	local bot = ai.data.bot
	if bot and bot.model == ai.model then bot.job = nil end
end

function Brain.Think(ai, now)
	local bot, me = ai.data.bot, ai.memory
	if not bot or bot.model ~= ai.model then return end
	local m = bot.m
	bot.side = m.side[bot]

	-- BREAKING OFF: to somewhere out of sight, and there until it has mended,
	-- or is found.
	if me.flee then
		if now < me.flee and not ai:Arrived() then return end
		me.flee = nil
		me.rest = now + rand(3, 7)
		ai:Stoop(random() < 0.6)
		local at = ai:LastSeen()
		if at then ai:Face(at) end
	end

	if ai:Sees() then
		if now - (me.saw or -10) > 3 then
			me.met = now
			bot.crew:Noise(ai:Position())
		end
		me.saw, me.fresh, me.after, me.alarm, me.rest = now, true, nil, nil, nil
		-- (No shooting from behind a spawn's shield.)
		if m.at == "live" and m.shieldUntil[bot] and now - me.met > 0.5 then m:unshield(bot) end
		-- Nearly done with the bomb: it sees that through.
		if me.work and me.work - os.clock() < 1.5 then return end
		local health = ai:Health()
		if health < 38 and now >= (me.nextFlee or 0) then
			me.nextFlee = now + rand(6, 12)
			local spot = random() < bot.temper.flee and ai:SaferSpot()
			if spot then
				drop(bot, ai)
				me.flee, me.ordered = now + rand(2.5, 4.5), true
				ai:Order(spot, { within = 2.5, sprint = true })
				return
			end
		end
		if me.ordered then drop(bot, ai) end
		return
	end

	if me.rest then
		if now < me.rest and ai:Health() < 80 and not me.alarm then return end
		me.rest = nil
		ai:Stoop(false)
		ai:Forget()
	end

	-- LOST THEM: after them for a moment, or not.
	if me.fresh then
		me.fresh = nil
		local at = ai:LastSeen()
		if at and random() < bot.temper.chase then
			drop(bot, ai)
			me.after, me.ordered = now + rand(1.8, 4.5), true
			ai:Order(at - Vector3.new(0, 4, 0), { within = 4, fight = true })
		else
			-- (Its gun on where they went, a moment, as anyone would.)
			me.after = now + rand(0.4, 1.4)
		end
	end
	-- SHOT AT from somewhere it is not looking: the engine turns it, and looks.
	if me.alarm and now >= me.alarm then
		me.alarm = nil
		drop(bot, ai)
		me.after = now + rand(1.5, 3)
	end
	if me.after then
		if now < me.after and not (me.ordered and ai:Arrived()) then return end
		me.after = nil
		ai:Forget()
	end

	-- THE JOB.
	local job = me.job
	if job and (now >= job.till or (job.over and job.over())) then job = nil end
	if not job then
		-- (Now and then a moment to think of the next one.)
		if me.job and me.job.here and random() < 0.3 and now < me.job.till + 0.6 and not (me.job.over and me.job.over()) then return end
		begin(bot, ai, pickJob(bot, ai), now)
	elseif ai:Arrived() then
		there(bot, ai, job, now)
	else
		going(bot, ai, job, now)
	end
end

Brain.Jobs = Jobs

return Brain
