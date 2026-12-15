-- ModuleScript: Zombies/Ready -- the lobby's ready-up
--
-- In the lobby each player readies up (the lobby's READY UP line). Once
-- enough are ready -- three in four by default (sv_zombies_ready_share),
-- counted over everyone here plus the companion soldiers that will come in,
-- who are always ready -- a countdown starts (sv_zombies_countdown, 10
-- seconds), and at 0 everyone goes in together. Someone calling it off, or
-- joining, so that too few are ready stops the countdown. One player on their
-- own, with no soldiers, goes in at once.
--
-- At least one real player has to be ready: soldiers alone never start it.
--
-- Plain Lua (no Luau-only syntax), so tools/test_zombies_ready.lua can run it.

local Ready = {}

Ready.COUNTDOWN = 10
Ready.SHARE = 0.75

-- How many of `total` have to be ready.
function Ready.Need(total, share)
	share = tonumber(share) or Ready.SHARE
	if share > 1 then share = 1 end
	if share < 0 then share = 0 end
	local need = math.ceil(total * share - 1e-9)
	if need < 1 then need = 1 end
	if need > total then need = total end
	return need
end

-- How the lobby stands. set: [player] = true for each one ready; players:
-- everyone in the server; bots: how many companion soldiers will come in.
function Ready.Status(set, players, bots, share)
	bots = math.max(0, math.floor(tonumber(bots) or 0))
	local humans, readyHumans = 0, 0
	for _, p in ipairs(players) do
		humans = humans + 1
		if set[p] then readyHumans = readyHumans + 1 end
	end
	local total = humans + bots
	local ready = readyHumans + bots
	local need = total > 0 and Ready.Need(total, share) or 1
	return {
		humans = humans, readyHumans = readyHumans, bots = bots,
		total = total, ready = ready, need = need,
		enough = humans > 0 and readyHumans > 0 and ready >= need,
		solo = humans == 1 and bots == 0,
	}
end

-- Once a moment while the lobby is up. Keeps m.ready (players gone from the
-- server dropped) and m.countdownAt (when the countdown ends; nil: none).
-- Returns "start" when everyone should go in now, "changed" when the
-- countdown started or was called off (tell the lobby), else nil.
function Ready.Tick(m, players, bots, now, countdown, share)
	m.ready = m.ready or {}
	local here = {}
	for _, p in ipairs(players) do here[p] = true end
	for p in pairs(m.ready) do
		if not here[p] then m.ready[p] = nil end
	end
	local s = Ready.Status(m.ready, players, bots, share)
	if not s.enough then
		if m.countdownAt then
			m.countdownAt = nil
			return "changed"
		end
		return nil
	end
	if s.solo then
		m.countdownAt = nil
		return "start"
	end
	if not m.countdownAt then
		local length = tonumber(countdown) or Ready.COUNTDOWN
		if length <= 0 then return "start" end
		m.countdownAt = now + length
		return "changed"
	end
	if now >= m.countdownAt then
		m.countdownAt = nil
		return "start"
	end
	return nil
end

-- What the lobby screen is sent: the UserIds of those ready, and the
-- seconds left on the countdown (nil: none running).
function Ready.Publish(m, now, userIdOf)
	local ids = {}
	for p in pairs(m and m.ready or {}) do
		local id = userIdOf(p)
		if id then table.insert(ids, id) end
	end
	table.sort(ids)
	local left = nil
	if m and m.countdownAt then left = math.max(0, m.countdownAt - now) end
	return ids, left
end

return Ready
