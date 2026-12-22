-- ModuleScript: Balance
--
-- EVERY WEAPON'S NUMBERS AS TEXT, AND BACK. Dev Tools' Weapons > Balance
-- writes each pack's weapons as one line apiece -- copy it out, have it
-- balanced (by hand, or by an assistant), paste it back -- and this reads
-- the edited lines and says what would change. Plain Lua, no Studio: the
-- tab does the reading and writing of modules (tools/test_balance.lua
-- tests this file on its own).
--
--   Pack/Weapon: damage=22 fireRate=600 isAuto=true magSize=24 ...  # note
--
-- A field left out is left as it is; one from FIELDS added is set. Numbers,
-- true/false, and inf (math.huge). After # is a note, worked out from the
-- numbers, ignored when read back.

local Balance = {}

Balance.HEADER = "GLACIER WEAPON BALANCE 1"

-- What is balanced, in the order written: { path, kind, what }.
Balance.FIELDS = {
	{ "damage", "number", "per hit, before armour and falloff (a headshot is 4x)" },
	{ "pellets", "number", "rounds in one shot (a shotgun); damage is each one's" },
	{ "pelletSpread", "number", "degrees the pellets spread" },
	{ "fireRate", "number", "rounds a minute" },
	{ "isAuto", "bool", "fires while the button is held" },
	{ "burst.count", "number", "rounds in a burst (burst guns)" },
	{ "burst.delay", "number", "seconds after a burst before the next" },
	{ "charge.time", "number", "seconds to a full charge (charge guns)" },
	{ "charge.damageMin", "number", "share of damage at the least charge" },
	{ "magSize", "number", "rounds in a magazine (inf: never reloads)" },
	{ "maxReserve", "number", "rounds it comes with" },
	{ "reloadTime", "number", "seconds, with rounds left" },
	{ "reloadTimeEmpty", "number", "seconds from empty" },
	{ "chamber", "bool", "holds magSize + 1 reloaded with rounds left" },
	{ "shellTime", "number", "seconds a round (one-at-a-time reloads)" },
	{ "equipTime", "number", "seconds after drawing before it fires" },
	{ "range", "number", "studs" },
	{ "falloffStart", "number", "studs before damage drops" },
	{ "falloffEnd", "number", "studs where it reaches falloffMin" },
	{ "falloffMin", "number", "share of damage left at falloffEnd" },
	{ "armorRatio", "number", "how much armour lets through" },
	{ "penetration", "number", "power through walls and bodies (studs of wood)" },
	{ "collateral", "number", "bodies one round goes through at most" },
	{ "maxPlayerSpeed", "number", "studs a second while held" },
	{ "meleeDamage", "number", "the quick melee's hit with it as your knife" },
	{ "recoil.scale", "number", "the recoil pattern, scaled" },
	{ "accuracy.base", "number", "cone standing still, radians" },
	{ "accuracy.moving", "number", "added at a full run" },
	{ "accuracy.air", "number", "added in the air" },
	{ "accuracy.crouchMul", "number", "times this crouched" },
	{ "accuracy.perShot", "number", "added each shot" },
	{ "accuracy.max", "number", "the cone at its widest" },
	{ "accuracy.recovery", "number", "radians a second it settles" },
}
local KIND = {}
for _, f in ipairs(Balance.FIELDS) do KIND[f[1]] = f[2] end
Balance.KIND = KIND

-- `path` ("damage", "accuracy.base") read out of a weapon's table.
function Balance.Read(stats, path)
	if type(stats) ~= "table" then return nil end
	local a, b = string.match(path, "^([^%.]+)%.(.+)$")
	if a then
		local t = stats[a]
		return type(t) == "table" and t[b] or nil
	end
	return stats[path]
end

local function num(n)
	if n == math.huge then return "inf" end
	if n == -math.huge then return "-inf" end
	if n == math.floor(n) and math.abs(n) < 1e9 then return string.format("%d", n) end
	local t = string.format("%.4f", n)
	t = string.gsub(t, "0+$", "")
	t = string.gsub(t, "%.$", "")
	return t
end
Balance.Num = num

-- The written value of `v` as it goes in the text.
function Balance.Value(v)
	if type(v) == "number" then return num(v) end
	if type(v) == "boolean" then return tostring(v) end
	return nil
end

-- A value read back: number, boolean, or nil and why.
function Balance.Parse1(text)
	text = string.lower(text or "")
	if text == "true" or text == "yes" then return true end
	if text == "false" or text == "no" then return false end
	if text == "inf" or text == "math.huge" or text == "huge" then return math.huge end
	local n = tonumber(text)
	if n then return n end
	return nil, "not a number or true/false"
end

-- A note on a weapon, worked out from its numbers: how much it does a
-- second firing, kept up through its reloads, and how long a magazine
-- lasts.
function Balance.Note(stats)
	local damage = tonumber(Balance.Read(stats, "damage"))
	local rate = tonumber(Balance.Read(stats, "fireRate"))
	if not (damage and rate and rate > 0) then return nil end
	local pellets = math.max(math.floor(tonumber(Balance.Read(stats, "pellets")) or 1), 1)
	local perShot = damage * pellets
	local interval = 60 / rate
	local dps = perShot / interval
	local mag = tonumber(Balance.Read(stats, "magSize")) or 1
	local parts = { ("dps %s"):format(num(math.floor(dps + 0.5))) }
	if mag ~= math.huge and mag >= 1 then
		local empties = mag * interval
		local reload = tonumber(Balance.Read(stats, "reloadTime")) or 0
		local kept = mag * perShot / (empties + reload)
		table.insert(parts, ("kept up %s"):format(num(math.floor(kept + 0.5))))
		table.insert(parts, ("mag %ss"):format(num(math.floor(empties * 10 + 0.5) / 10)))
	end
	table.insert(parts, ("%s to kill 100hp (%s head)"):format(
		num(math.ceil(100 / perShot)), num(math.ceil(100 / (perShot * 4)))))
	return table.concat(parts, ", ")
end

-- The text: a header, the fields, then a line a weapon.
-- entries: { { id = "Pack/Weapon", stats = { ... } } }
function Balance.Format(entries)
	local out = {
		Balance.HEADER,
		"One weapon a line: pack/weapon, a colon, then field=value. Change the",
		"numbers (true/false for yes/no, inf for no limit). Leave a field out to",
		"leave it as it is; add one from the list to set it. What follows # is a",
		"note worked out from the numbers, and is ignored. Paste the lines back",
		"into this script and press Apply in Dev Tools > Weapons > Balance.",
		"",
		"Fields:",
	}
	local width = 0
	for _, f in ipairs(Balance.FIELDS) do width = math.max(width, #f[1]) end
	for _, f in ipairs(Balance.FIELDS) do
		table.insert(out, ("  %s%s  %s"):format(f[1], string.rep(" ", width - #f[1]), f[3]))
	end
	table.insert(out, "")
	table.sort(entries, function(a, b) return a.id:lower() < b.id:lower() end)
	for _, e in ipairs(entries) do
		local pairs_ = {}
		for _, f in ipairs(Balance.FIELDS) do
			local v = Balance.Value(Balance.Read(e.stats, f[1]))
			if v then table.insert(pairs_, f[1] .. "=" .. v) end
		end
		local line = e.id .. ": " .. table.concat(pairs_, " ")
		local note = Balance.Note(e.stats)
		if note then line = line .. "  # " .. note end
		table.insert(out, line)
	end
	return table.concat(out, "\n")
end

-- The lines read back: { { id, values = { [path] = v }, line } }, and the
-- problems found ({ line, text }). Anything that isn't a weapon line (the
-- header, the field list, a wrapper) is passed over.
function Balance.ParseText(text)
	local entries, problems = {}, {}
	local n = 0
	for raw in string.gmatch((text or "") .. "\n", "([^\n]*)\n") do
		n = n + 1
		local line = string.gsub(raw, "#.*$", "")
		local id, rest = string.match(line, "^%s*([^:=]-/[^:=]-)%s*:%s*(.-)%s*$")
		if id and rest and string.find(rest, "=", 1, true) then
			local values = {}
			for key, value in string.gmatch(rest, "([%w_%.]+)%s*=%s*([^%s]+)") do
				if not KIND[key] then
					table.insert(problems, { line = n, text = ("%s: %s is not a field this balances"):format(id, key) })
				else
					local v, why = Balance.Parse1(value)
					if v == nil then
						table.insert(problems, { line = n, text = ("%s: %s=%s is %s"):format(id, key, value, why) })
					elseif KIND[key] == "bool" and type(v) ~= "boolean" then
						table.insert(problems, { line = n, text = ("%s: %s should be true or false"):format(id, key) })
					elseif KIND[key] == "number" and type(v) ~= "number" then
						table.insert(problems, { line = n, text = ("%s: %s should be a number"):format(id, key) })
					else
						values[key] = v
					end
				end
			end
			table.insert(entries, { id = id, values = values, line = n })
		end
	end
	return entries, problems
end

-- What would change: { { path, from, to } } -- the values in `wanted`
-- that differ from the weapon's own.
function Balance.Diff(stats, wanted)
	local out = {}
	for _, f in ipairs(Balance.FIELDS) do
		local to = wanted[f[1]]
		if to ~= nil then
			local from = Balance.Read(stats, f[1])
			local same
			if type(to) == "number" and type(from) == "number" then
				same = (to == from) or (to ~= math.huge and from ~= math.huge and math.abs(to - from) < 1e-6)
			else
				same = to == from
			end
			if not same then table.insert(out, { path = f[1], from = from, to = to }) end
		end
	end
	return out
end

-- How a value is written in a weapon module (Lua source).
function Balance.Literal(v)
	if v == math.huge then return "math.huge" end
	if type(v) == "boolean" then return tostring(v) end
	return num(v)
end

--=====================================================================
-- A MODE'S OWN SHEET (a game mode's Balance module: Zombies')
--=====================================================================
-- A mode keeps only what it changes, by weapon id ("Pack/Weapon"):
--   { ["Pack/Weapon"] = { damage = 50, ["accuracy.base"] = 0.002 } }
-- The sheet shows each weapon as that mode has it (its module's numbers,
-- the mode's on top); Apply keeps the numbers that differ from the module's.

-- A copy of `stats` with a mode's fields on top (only the balanced ones).
function Balance.Overlay(stats, fields)
	local out = {}
	for _, f in ipairs(Balance.FIELDS) do
		local v = Balance.Read(stats, f[1])
		if type(fields) == "table" and fields[f[1]] ~= nil then v = fields[f[1]] end
		if v ~= nil then
			local a, b = string.match(f[1], "^([^%.]+)%.(.+)$")
			if a then
				out[a] = type(out[a]) == "table" and out[a] or {}
				out[a][b] = v
			else
				out[f[1]] = v
			end
		end
	end
	return out
end

local function same(a, b)
	if type(a) == "number" and type(b) == "number" then
		return a == b or (a ~= math.huge and b ~= math.huge and math.abs(a - b) < 1e-6)
	end
	return a == b
end

-- The mode's fields for one weapon after its line is read back: what the
-- line asks for that differs from the module's own (`stats`), and what the
-- mode had already that the line does not mention. nil when it is all the
-- module's.
function Balance.ModeFields(stats, had, wanted)
	local out, any = {}, false
	for _, f in ipairs(Balance.FIELDS) do
		local path = f[1]
		local v = wanted[path]
		if v == nil and type(had) == "table" then v = had[path] end
		if v ~= nil and not same(v, Balance.Read(stats, path)) then
			out[path] = v
			any = true
		end
	end
	return any and out or nil
end

-- The mode's Balance module, written out: `profile` is { [id] = fields }.
function Balance.ModeSource(mode, profile)
	local out = {
		("-- ModuleScript: %s's own weapon numbers (Dev Tools > Weapons > Balance, %s)."):format(mode, mode),
		"--",
		("-- While a game of %s runs these replace the weapon modules' (Glacier."):format(mode),
		"-- ApplyWeaponBalance); everywhere else the modules' stand. Only what differs",
		"-- is kept. An upgraded or kitted copy of a gun gets its gun's numbers here,",
		"-- scaled as the copy is. Keys are pack/weapon, as the Balance sheet has them.",
		"",
		"return {",
	}
	local ids = {}
	for id in pairs(profile) do table.insert(ids, id) end
	table.sort(ids, function(a, b) return a:lower() < b:lower() end)
	for _, id in ipairs(ids) do
		local fields = profile[id]
		local parts = {}
		for _, f in ipairs(Balance.FIELDS) do
			local v = fields[f[1]]
			if v ~= nil then
				local key = string.find(f[1], ".", 1, true) and ('["%s"]'):format(f[1]) or f[1]
				table.insert(parts, ("%s = %s"):format(key, Balance.Literal(v)))
			end
		end
		if #parts > 0 then
			table.insert(out, ('\t["%s"] = { %s },'):format(id, table.concat(parts, ", ")))
		end
	end
	table.insert(out, "}")
	return table.concat(out, "\n") .. "\n"
end

return Balance
