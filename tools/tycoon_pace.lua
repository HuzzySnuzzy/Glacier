-- tools/tycoon_pace.lua: the Tycoon pack's own map played through, life after life, by
-- somebody who mines the best ice they can, spends on whatever pays for itself soonest and
-- is reborn once it is in reach. What tools/test_tycoon.lua holds the prices to.
--
--   lua5.1 tools/tycoon_pace.lua . [lives]     what is bought when
--
-- As a module: dofile(...)(M) (M: tools/tycoon_map.lua) returns a table:
--   play(state, start) one life: { list = { { at, what, price } }, seconds, longest, income }
--   income(have, state)   what comes in a second: in all, by hand, which ice, by itself

local function pace(M, plotIndex)
	local Rules, Ice, Growth, Read = M.Rules, M.Ice, M.Growth, M.Read
	local plots = M.tags.tycoon_plot
	table.sort(plots, function(a, b) return a.Name < b.Name end)
	local plot = plots[plotIndex or 1]
	local P = { plot = plot, buttons = Read.Buttons(plot) }
	local things = Read.Things(plot, P.buttons)
	local home, onLine = {}, {}
	for name, list in pairs(things) do for _, inst in ipairs(list) do home[inst] = name end end
	local function thingOf(inst)
		local p = inst
		while p and p ~= plot do
			if home[p] then return home[p] end
			p = p.Parent
		end
		return nil
	end
	for _, tag in ipairs({ "tycoon_conveyor", "tycoon_upgrader", "tycoon_collector", "tycoon_dropper", "tycoon_hopper" }) do
		for _, inst in ipairs(Read.Tagged(plot, tag)) do local t = thingOf(inst) if t then onLine[t] = true end end
	end
	local lineNames = {}
	for t in pairs(onLine) do table.insert(lineNames, t) end
	table.sort(lineNames)
	function P.up(have)
		return function(inst)
			local p = inst
			while p and p ~= plot do
				if home[p] and not have[home[p]] then return false end
				p = p.Parent
			end
			return true
		end
	end
	local ice = Read.Ice(M.map)
	-- (What is on the lines, once for each set of things on them.)
	local works = {}
	function P.lines(have)
		local key = {}
		for i, t in ipairs(lineNames) do key[i] = have[t] and "1" or "0" end
		key = table.concat(key)
		if not works[key] then
			local up = P.up(have)
			local lines, hopper = Read.Lines(plot, up), Read.Hoppers(plot, up)[1]
			works[key] = { lines = lines, income = Read.Income(lines), hopper = hopper }
		end
		return works[key]
	end
	local perkOf = {}
	for _, inst in ipairs(M.tags.tycoon_perk or {}) do
		if inst:IsDescendantOf(plot) then table.insert(perkOf, { inst = inst, thing = thingOf(inst) }) end
	end
	local known = {}
	do
		local hopper = Read.Hoppers(plot)[1]
		Read.ByHand(plot, nil, ice)
		known = ice.from[hopper.inst]
	end
	function P.perks(have)
		local list = {}
		for _, p in ipairs(perkOf) do if not p.thing or have[p.thing] then table.insert(list, p.inst.attrs) end end
		return Ice.Perks(list)
	end
	function P.income(have, state)
		local w = P.lines(have)
		local perks = Growth.Perks(P.perks(have), state)
		local hand, what = 0, nil
		if w.hopper.way.ends == "paid" then hand, what = Read.Hand(perks, known, w.hopper.way.met, state) end
		local lines = w.income * Growth.Value(state) * perks.sells * Growth.Lines(state)
		return hand + lines, hand, what, lines
	end

	-- What a player would go for next: soonest had and soonest paid for itself.
	function P.play(state, start, opts)
		opts = opts or {}
		local have, cash, t = {}, start or 0, 0
		local list, longest = {}, 0
		local price = Growth.Price(state.times)
		local income = P.income(have, state)
		local last = 0
		for _ = 1, 3000 do
			if income <= 0 then return nil, "nothing comes in" end
			-- (Reborn as soon as it is worth the wait.)
			if price <= cash or (price - cash) / income < (opts.waits or 150) then
				t = t + math.max(price - cash, 0) / income
				break
			end
			local best, bestAt
			local function offer(cost, what, apply, undo, key)
				if cost > price * 0.5 then return end
				apply()
				local gain = P.income(have, state) - income
				undo()
				local worth = math.max(gain, income * (opts.plain or 0.03))
				local at = math.max(cost - cash, 0) / income + cost / worth
				if not bestAt or at < bestAt then best, bestAt = { cost = cost, what = what, apply = apply, key = key }, at end
			end
			for _, b in ipairs(P.buttons) do
				if Rules.Open(b, have, state.times) then
					offer(Growth.Off(state, b.price), b.label, function() for _, n in ipairs(b.buys) do have[n] = true end end,
						function() for _, n in ipairs(b.buys) do have[n] = nil end end, "button")
				end
			end
			for _, u in ipairs(Growth.LEVELS) do
				local l = state.levels[u.key] or 0
				local cost, n = Growth.Cost(state, u.key, 1)
				if n > 0 and (u.key ~= "arms") then
					offer(cost, u.key .. " " .. (l + 1), function() state.levels[u.key] = l + 1 end, function() state.levels[u.key] = l > 0 and l or nil end, "level")
				end
			end
			if not best then
				t = t + math.max(price - cash, 0) / income
				longest = math.max(longest, t - last)
				break
			end
			if best.cost > cash then
				t = t + (best.cost - cash) / income
				cash = best.cost
			end
			-- (Somebody still has to walk over and buy it.)
			t, cash = t + 1.5, cash + income * 1.5 - best.cost
			best.apply()
			income = P.income(have, state)
			longest = math.max(longest, t - last)
			last = t
			table.insert(list, { at = t, what = best.what, price = best.cost, key = best.key, income = income })
		end
		return { list = list, seconds = t, longest = longest, income = income, have = have }
	end
	return P
end

if arg and arg[0] and string.find(arg[0], "tycoon_pace", 1, true) then
	local root, lives = arg[1] or ".", tonumber(arg[2]) or 8
	local M = dofile(root .. "/tools/tycoon_map.lua")(root)
	local P = pace(M)
	local state = M.Growth.New()
	local order = { "value", "lines", "power", "value", "fresh", "lines", "value", "power", "lines", "value" }
	local start, total = 0, 0
	for life = 1, lives do
		local r, why = P.play(state, start)
		if not r then print("life " .. life .. ": " .. why) break end
		total = total + r.seconds
		local n, m, built = 0, 0, 0
		for _, e in ipairs(r.list) do if e.key == "button" then n = n + 1 else m = m + 1 end end
		local _, hand, what, lines = P.income(r.have, state)
		print(("LIFE %d: %.0f min (%.1f h in all), %d things (%d%%), %d levels, longest wait %.1f min; %s a second (%s by hand: %s), reborn at %s"):format(life, r.seconds / 60, total / 3600, n,
			M.Rules.Built(P.buttons, r.have, state.times), m, r.longest / 60, M.Rules.Rate(r.income), M.Rules.Rate(hand), tostring(what), M.Rules.Money(M.Growth.Price(state.times))))
		if arg[3] == "all" or arg[3] == tostring(life) then
			for _, e in ipairs(r.list) do if e.key == "button" or arg[4] then print(("   %6.1f  %-18s %-8s  %s/s"):format(e.at / 60, e.what, M.Rules.Money(e.price), M.Rules.Rate(e.income))) end end
		end
		state.relics[life] = true
		start = M.Growth.Rebirth(state, order[(life - 1) % #order + 1])
	end
end

return pace
