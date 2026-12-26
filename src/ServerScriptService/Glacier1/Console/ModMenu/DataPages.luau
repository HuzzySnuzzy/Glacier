-- ModuleScript: DataPages (ModMenu)
-- DATA: a player's save, seen and changed, wherever they are (docs/SAVES.md,
-- "Changing someone's save"). Pages.main shows it to a developer only; the
-- server (DataServer) answers nobody else, whatever this sends.
--
--   DATA > a player here, or Someone Else (a user name or an id)
--        > Rank, Prestige, XP, Credits, Essence, Cards, Weapons, Camos,
--          Weapon Levels, Clan Tag
--
-- Each row shows what they have now, as the server last said: it says so again
-- after every change.

return function(ctx, Pages)
	local BAD, Glacier, ItemRegistry, Players, ReplicatedStorage = ctx.BAD, ctx.Glacier, ctx.ItemRegistry, ctx.Players, ctx.ReplicatedStorage
	local action, choice, feed, menu, plr, sub, toggle = ctx.action, ctx.choice, ctx.feed, ctx.menu, ctx.plr, ctx.sub, ctx.toggle

	local Modules  = ReplicatedStorage:WaitForChild("GlacierModules")
	local Cards    = require(Modules:WaitForChild("Cards"))
	local Career   = require(Modules:WaitForChild("Career"))
	local Gunsmith = require(Modules:WaitForChild("Gunsmith"))
	local WeaponXP = require(Modules:WaitForChild("WeaponXP"))
	Cards.Use(require(Modules:WaitForChild("CardSettings")))

	local remote = nil
	local seen = {}       -- [id] = { data, at } or { why }
	local others = {}     -- { { id, name } }: looked up, not here
	local onData = nil    -- the DATA page, while a name is being looked up

	local WHERE = {
		here = "here", elsewhere = "on another server", away = "not playing", memory = "not kept (Studio)", unkept = "not kept here",
	}

	local function ask(...)
		if remote then remote:FireServer(...) else feed(('<font color="%s">The data server is not running.</font>'):format(BAD)) end
	end

	task.spawn(function()
		remote = Glacier.Remote("GlacierData", 30)
		if not remote then return end
		remote.OnClientEvent:Connect(function(what, a, b, c)
			if what == "data" then
				seen[a] = { data = b, at = c }
			elseif what == "none" then
				seen[a] = { why = tostring(b) }
				feed(('<font color="%s">%s</font>'):format(BAD, tostring(b)))
			elseif what == "say" then
				feed(b and ('<font color="%s">%s</font>'):format(BAD, tostring(a)) or tostring(a))
			elseif what == "found" then
				local known = Players:GetPlayerByUserId(a) ~= nil
				for _, o in ipairs(others) do known = known or o.id == a end
				if not known then table.insert(others, 1, { id = a, name = b }) end
				-- (Straight to them, if that is still what is on the screen.)
				local top = menu.stack[#menu.stack]
				if menu.isOpen and top and top.page == onData then menu.push(Pages.dataPlayer(a, b)) end
			end
		end)
	end)

	local function of(id) return seen[id] and seen[id].data end
	local function words(n) return Career.Words(n or 0) end

	-- A row with a value beside it that opens nothing much: what they have now.
	local function row(label, page, current)
		return { kind = "sub", label = label, page = page, current = function()
			local s = seen[current.id]
			if s and s.why then return "-" end
			return s and s.data and current.show(s.data) or "..."
		end }
	end

	-- Typed in: a number, or nothing.
	local function typed(label, hint, done)
		return action(label, function()
			menu.ask(hint, function(text)
				local n = tonumber((string.gsub(text, "[,%s]", "")))
				if n then done(n) else feed(('<font color="%s">That is not a number</font>'):format(BAD)) end
			end)
		end)
	end

	-- Give and take a sum of something, or say exactly how much.
	local function sums(id, title, give, set, steps)
		return function()
			local items = {}
			for _, n in ipairs(steps) do table.insert(items, action("Give " .. words(n), function() ask("set", id, give, nil, n) end)) end
			for _, n in ipairs(steps) do table.insert(items, action("Take " .. words(n), function() ask("set", id, give, nil, -n) end)) end
			if set then
				table.insert(items, typed("Set To...", title .. ": how many, Enter", function(n) ask("set", id, set, nil, n) end))
				table.insert(items, action("Set To Nothing", function() ask("set", id, set, nil, 0) end))
			else
				table.insert(items, typed("Give...", title .. ": how much, Enter (less than 0 takes)", function(n) ask("set", id, give, nil, n) end))
			end
			return { title = title, items = items }
		end
	end

	--=====================================================================
	-- CARDS
	--=====================================================================

	local function cardPage(id, card)
		return function()
			local items = {}
			for _, n in ipairs({ 1, 5, 25, 99 }) do table.insert(items, action("Give " .. n, function() ask("set", id, "card", card, n) end)) end
			for _, n in ipairs({ 1, 5, 25 }) do table.insert(items, action("Take " .. n, function() ask("set", id, "card", card, -n) end)) end
			table.insert(items, action("Take Them All", function() ask("set", id, "card", card, -1000) end))
			return { title = Cards.Get(card).name, items = items }
		end
	end

	local function cardsPage(id)
		return function()
			local items = {
				action("Give Every Card, x" .. Cards.Settings().most, function() ask("set", id, "cards", nil, true) end),
				action("Take Every Card", function() ask("set", id, "cards", nil, false) end),
			}
			for _, card in ipairs(Cards.All()) do
				local name = Cards.Get(card).name
				if Cards.Earned(card) then
					-- (Had or not: an Exotic is never used up.)
					table.insert(items, toggle(name, function() local d = of(id) return d ~= nil and (d.have[card] or 0) > 0 end,
						function(on) ask("set", id, "card", card, on and 1 or -1) end))
				elseif not Cards.Endless(card) then
					table.insert(items, row(name, cardPage(id, card), { id = id, show = function(d) return "x" .. (d.have[card] or 0) end }))
				end
			end
			return { title = "Cards", items = items }
		end
	end

	--=====================================================================
	-- WEAPONS AND CAMOS
	--=====================================================================

	local function byLabel(a, b) return string.lower(a.label) < string.lower(b.label) end

	-- Every gun there is, by its own class: { class, label, sold }.
	local function guns()
		local out, had = {}, {}
		for class, stats in pairs(ItemRegistry.All()) do
			if type(stats) == "table" and not ItemRegistry.Hidden(class) and ItemRegistry.BaseOf(class) == class and not had[class] then
				had[class] = true
				table.insert(out, { class = class, label = tostring(stats.displayName or stats.name or class),
					sold = Career.GunPrice(class, stats) > 0, levels = type(stats.fireRate) == "number" or type(stats.magSize) == "number" })
			end
		end
		table.sort(out, byLabel)
		return out
	end

	local function owned(id, title, all, one, list, entries)
		return function()
			local items = {
				action("Give Them All", function() ask("set", id, all, nil, true) end),
				action("Take Them All", function() ask("set", id, all, nil, false) end),
			}
			for _, e in ipairs(entries()) do
				table.insert(items, toggle(e.label, function() local d = of(id) return d ~= nil and d[list][e.class] == true end,
					function(on) ask("set", id, one, e.class, on) end))
			end
			return { title = title, items = items }
		end
	end

	local function sold()
		local out = {}
		for _, g in ipairs(guns()) do if g.sold then table.insert(out, g) end end
		return out
	end

	local function camos()
		local out = {}
		for _, c in ipairs(Gunsmith.Camos()) do
			if Career.CamoPrice(c.def) then table.insert(out, { class = c.name, label = c.label }) end
		end
		table.sort(out, byLabel)
		return out
	end

	local function levelsPage(id)
		return function()
			local top = WeaponXP.Settings().maxLevel
			local options = {}
			for l = 1, top do options[l] = { label = "Level " .. l, value = l } end
			local items = {
				action("Every Weapon to Level " .. top, function() ask("set", id, "levels", nil, top) end),
				action("Every Weapon to Level 1", function() ask("set", id, "levels", nil, 1) end),
			}
			for _, g in ipairs(guns()) do
				if g.levels then
					table.insert(items, choice(g.label, options, function() local d = of(id) return d and (d.levels[g.class] or 1) end,
						function(l) ask("set", id, "level", g.class, l) end))
				end
			end
			return { title = "Weapon Levels", items = items }
		end
	end

	--=====================================================================
	-- ONE PLAYER
	--=====================================================================

	local function count(t) local n = 0 for _ in pairs(t) do n += 1 end return n end

	function Pages.dataPlayer(id, name)
		return function()
			ask("look", id)
			local function shown(show) return { id = id, show = show } end
			local function field(key) return function() local d = of(id) return d and d[key] end end
			local ranks, prestiges = {}, {}
			for r = 1, Career.Ranks() do ranks[r] = { label = ("%d  %s"):format(r, Career.RankName(0, r)), value = r } end
			table.insert(ranks, { label = "Full, ready to prestige", value = Career.Ranks() + 1 })
			for p = 0, Career.Prestiges() do table.insert(prestiges, { label = p == 0 and "None" or "Prestige " .. p, value = p }) end
			return { title = name, items = {
				-- (Where they are; picked, asked again.)
				{ kind = "sub", label = "Playing", page = Pages.dataPlayer(id, name), stay = true, current = function()
					local s = seen[id]
					return s and (WHERE[s.at] or "no save") or "..."
				end },
				choice("Rank", ranks, field("rank"), function(v) ask("set", id, "rank", nil, v) end),
				choice("Prestige", prestiges, field("prestige"), function(v) ask("set", id, "prestige", nil, v) end),
				row("XP", sums(id, "XP", "xp", nil, { 1000, 10000, 100000 }), shown(function(d) return words(d.into) .. " / " .. words(d.need) end)),
				row("Credits", sums(id, "Credits", "credits", "creditsSet", { 500, 5000, 50000 }), shown(function(d) return words(d.credits) end)),
				row("Essence", sums(id, "Essence", "essence", "essenceSet", { 100, 1000, 10000 }), shown(function(d) return words(d.essence) end)),
				row("Cards", cardsPage(id), shown(function(d) return count(d.have) .. " sorts" end)),
				row("Weapons", owned(id, "Weapons", "guns", "gun", "guns", sold), shown(function(d) return count(d.guns) .. " bought" end)),
				row("Camos", owned(id, "Camos", "camos", "camo", "camos", camos), shown(function(d) return count(d.camos) .. " bought" end)),
				sub("Weapon Levels", levelsPage(id)),
				row("Clan Tag", function()
					return { title = "Clan Tag", items = { action("Take It Off", function() ask("set", id, "tag") end) } }
				end, shown(function(d) return d.tag ~= "" and d.tag or "none" end)),
			} }
		end
	end

	function Pages.data()
		local items = {
			action("Someone Else...", function()
				menu.ask("A user name or an id, Enter", function(text) ask("find", (string.gsub(text, "%s", ""))) end)
			end),
		}
		local here = Players:GetPlayers()
		table.sort(here, function(a, b)
			if (a == plr) ~= (b == plr) then return a == plr end
			return string.lower(a.DisplayName) < string.lower(b.DisplayName)
		end)
		for _, p in ipairs(here) do
			table.insert(items, sub(p == plr and p.DisplayName .. " (You)" or p.DisplayName, Pages.dataPlayer(p.UserId, p.DisplayName)))
		end
		for _, o in ipairs(others) do
			if not Players:GetPlayerByUserId(o.id) then table.insert(items, sub(o.name, Pages.dataPlayer(o.id, o.name))) end
		end
		onData = { title = "DATA", items = items }
		return onData
	end
end
