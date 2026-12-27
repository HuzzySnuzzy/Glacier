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
-- numbers, ignored when read back. A few fields are words (reloadStyle,
-- fireMode, ammoType): one word, no quotes. A path may go as deep as it
-- needs to (projectile.explode.damage).

local Balance = {}

Balance.HEADER = "GLACIER WEAPON BALANCE 1"

-- What is balanced, in the order written: { path, kind, what, words }. Every
-- stat of a weapon that changes how it fights belongs here: one left out is
-- on no sheet, and whoever balances from the sheet does not know of it.
-- `words`: the only ones a text field takes. `game`: the whole game's, not a
-- mode's to change: left out of a mode's own sheet.
Balance.FIELDS = {
	{ "price", "number", "credits it costs to own, in every mode (0: everybody has it)", nil, "game" },
	{ "damage", "number", "per hit, before armour and falloff (a headshot is 4x, or its class's)" },
	{ "pellets", "number", "rounds in one shot (a shotgun); damage is each one's" },
	{ "pelletSpread", "number", "degrees the pellets spread" },
	{ "fireRate", "number", "rounds a minute" },
	{ "isAuto", "bool", "fires while the button is held" },
	{ "fireMode", "text", "charge or burst (normal: neither)", { charge = true, burst = true, normal = true } },
	{ "burst.count", "number", "rounds in a burst (burst guns)" },
	{ "burst.delay", "number", "seconds after a burst before the next" },
	{ "charge.time", "number", "seconds to a full charge (charge guns)" },
	{ "charge.minimum", "number", "share of a full charge it fires at, at least" },
	{ "charge.damageMin", "number", "share of damage at the least charge" },
	{ "charge.maxHold", "number", "seconds held full before it fires itself (0: never)" },
	{ "magSize", "number", "rounds in a magazine (inf: never reloads)" },
	{ "maxReserve", "number", "rounds it comes with" },
	{ "ammoType", "text", "ammo class: pistol, smg, ar, shotgun, lmg, sniper (and its limb damage)" },
	{ "reloadStyle", "text", "shell: a round at a time, reloadTime unused (magazine: all at once)", { shell = true, magazine = true } },
	{ "reloadTime", "number", "seconds, with rounds left (not used by reloadStyle=shell)" },
	{ "reloadTimeEmpty", "number", "seconds from empty" },
	{ "chamber", "bool", "holds magSize + 1 reloaded with rounds left" },
	{ "reloadStartTime", "number", "shell: seconds before the first round (0.4)" },
	{ "shellTime", "number", "shell: seconds each round (0.5)" },
	{ "reloadFinishTime", "number", "shell: seconds after the last before it fires (0.35)" },
	{ "equipTime", "number", "seconds after drawing before it fires" },
	{ "range", "number", "studs" },
	{ "falloffStart", "number", "studs before damage drops" },
	{ "falloffEnd", "number", "studs where it reaches falloffMin" },
	{ "falloffMin", "number", "share of damage left at falloffEnd" },
	{ "armorRatio", "number", "how much armour lets through" },
	{ "piercesHelmet", "bool", "a headshot through a helmet still counts in full" },
	{ "limbClass", "text", "whose limb damage it has, if not its ammoType's" },
	{ "limbDamage.Head", "number", "times damage to the head (its class's if left out)" },
	{ "limbDamage.Torso", "number", "times damage to the torso" },
	{ "limbDamage.LeftArm", "number", "times damage to the left arm" },
	{ "limbDamage.RightArm", "number", "times damage to the right arm" },
	{ "limbDamage.LeftLeg", "number", "times damage to the left leg" },
	{ "limbDamage.RightLeg", "number", "times damage to the right leg" },
	{ "penetration", "number", "power through walls and bodies (studs of wood)" },
	{ "collateral", "number", "bodies one round goes through at most" },
	{ "maxPlayerSpeed", "number", "studs a second while held" },
	{ "meleeDamage", "number", "the quick melee's hit with it as your knife" },
	{ "recoil.scale", "number", "the recoil pattern, scaled" },
	{ "recoil.variance", "number", "how much each spray differs" },
	{ "recoil.jitterDegrees", "number", "degrees of random wobble a shot" },
	{ "recoil.cooldownMul", "number", "times the wait before recoil settles" },
	{ "recoil.firstShotKick", "number", "degrees the view jolts on the first shot" },
	{ "accuracy.base", "number", "cone standing still, radians" },
	{ "accuracy.moving", "number", "added at a full run" },
	{ "accuracy.air", "number", "added in the air" },
	{ "accuracy.crouchMul", "number", "times this crouched" },
	{ "accuracy.perShot", "number", "added each shot" },
	{ "accuracy.max", "number", "the cone at its widest" },
	{ "accuracy.min", "number", "the least firing makes of it (below 0: firing steadies it, with perShot below 0)" },
	{ "accuracy.recovery", "number", "radians a second it settles" },
	{ "accuracy.maxSpeed", "number", "studs a second that count as a full run" },
	{ "scope.zoom", "number", "field of view scoped" },
	{ "scope.spread", "number", "times the cone while scoped" },
	{ "ballistic", "bool", "rounds fly (false: they hit at once)" },
	{ "bullet.speed", "number", "studs a second a round leaves at" },
	{ "bullet.drop", "number", "of gravity on a round" },
	{ "bullet.drag", "number", "share of its speed lost a second" },
	{ "ricochet.chance", "number", "of a grazing hit glancing off" },
	{ "ricochet.maxAngle", "number", "degrees off the surface it still glances" },
	{ "ricochet.damage", "number", "share of damage left after a glance" },
	{ "ricochet.bounces", "number", "most glances a round" },
	{ "projectile.speed", "number", "studs a second (a rocket, a thrown knife)" },
	{ "projectile.launchSpeed", "number", "studs a second it leaves the tube at" },
	{ "projectile.ignite", "number", "seconds before its motor lights" },
	{ "projectile.thrust", "number", "studs a second gained each second once lit" },
	{ "projectile.gravity", "number", "of gravity on it" },
	{ "projectile.radius", "number", "how fat it is for hitting, studs" },
	{ "projectile.life", "number", "seconds before it is gone or goes off" },
	{ "projectile.pierce", "number", "bodies it goes through" },
	{ "projectile.heal", "number", "health it gives a teammate" },
	{ "projectile.explode.grade", "text", "blast size: small, medium, large", { small = true, medium = true, large = true } },
	{ "projectile.explode.radius", "number", "studs the blast reaches" },
	{ "projectile.explode.damage", "number", "blast damage at its centre (on top of damage)" },
	{ "projectile.explode.falloff", "number", "how fast the blast weakens outward (1.4)" },
	{ "projectile.explode.selfDamage", "number", "share of your own blast you take" },
	{ "projectile.explode.armorRatio", "number", "how much of the blast armour lets through" },
}
local KIND = {}
local WORDS = {}
local GAME = {}
for _, f in ipairs(Balance.FIELDS) do
	KIND[f[1]] = f[2]
	WORDS[f[1]] = f[4]
	GAME[f[1]] = f[5] == "game"
end
Balance.KIND = KIND

-- `path` ("damage", "accuracy.base", "projectile.explode.damage") read out
-- of a weapon's table.
function Balance.Read(stats, path)
	local at = stats
	for key in string.gmatch(path, "[^%.]+") do
		if type(at) ~= "table" then return nil end
		at = at[key]
	end
	return at
end

-- And put into one, making the tables on the way.
function Balance.Put(stats, path, v)
	local parts = {}
	for key in string.gmatch(path, "[^%.]+") do table.insert(parts, key) end
	local at = stats
	for i = 1, #parts - 1 do
		if type(at[parts[i]]) ~= "table" then at[parts[i]] = {} end
		at = at[parts[i]]
	end
	at[parts[#parts]] = v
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
	-- One word: anything else would not read back as it was.
	if type(v) == "string" and string.match(v, "^[%w_%-]+$") then return v end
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

-- A value for `path`, by the field's kind: a word for a text field (quotes
-- are taken off), else as Parse1.
function Balance.ParseFor(path, text)
	if KIND[path] ~= "text" then return Balance.Parse1(text) end
	local word = string.match(text or "", "^[\"']?([%w_%-]+)[\"']?$")
	if not word then return nil, "not one word" end
	local words = WORDS[path]
	if words then
		word = string.lower(word)
		if not words[word] then
			local list = {}
			for w in pairs(words) do table.insert(list, w) end
			table.sort(list)
			return nil, "not one of: " .. table.concat(list, ", ")
		end
	end
	return word
end

-- What a hit on a limb counts for a weapon: GlacierModules.LimbDamage, put
-- here by whoever has it (the Weapons tab, the test). Without it, the
-- engine's plain numbers: 4 to the head, 1 to the body.
Balance.LimbDamage = nil
local function limb(stats, part, plain)
	local L = Balance.LimbDamage
	return L and tonumber((L.For(stats, part))) or plain
end

-- What a gun costs where its own module has no `price`: GlacierModules.Career,
-- put here in the same way. Priced(name, stats) is its table with that in
-- it, so that the sheet shows it and only another price is a change.
Balance.Career = nil
function Balance.Priced(name, stats)
	local C = Balance.Career
	if type(stats) ~= "table" or stats.price ~= nil or not C then return stats end
	local ok, price = pcall(C.GunPrice, name, stats)
	if not ok or type(price) ~= "number" then return stats end
	local out = {}
	for k, v in pairs(stats) do out[k] = v end
	out.price = price
	return out
end

local BLAST = { small = 55, medium = 98, large = 160 }   -- Explosions' grades

-- Seconds a whole reload takes, and whether it is a round at a time: that
-- one does not use reloadTime at all (Reload.ShellTimes; its defaults).
function Balance.ReloadSeconds(stats)
	if Balance.Read(stats, "reloadStyle") == "shell" then
		local mag = tonumber(Balance.Read(stats, "magSize")) or 1
		return (tonumber(Balance.Read(stats, "reloadStartTime")) or 0.4)
			+ mag * (tonumber(Balance.Read(stats, "shellTime")) or 0.5)
			+ (tonumber(Balance.Read(stats, "reloadFinishTime")) or 0.35), true
	end
	return tonumber(Balance.Read(stats, "reloadTimeEmpty")) or tonumber(Balance.Read(stats, "reloadTime")) or 0, false
end

-- A note on a weapon, worked out from its numbers: how much it does a
-- second firing (its charge or the wait between bursts counted), kept up
-- through its reloads, how long a magazine lasts, and what a blast adds.
function Balance.Note(stats)
	local damage = tonumber(Balance.Read(stats, "damage"))
	local rate = tonumber(Balance.Read(stats, "fireRate"))
	if not (damage and rate and rate > 0) then return nil end
	local pellets = math.max(math.floor(tonumber(Balance.Read(stats, "pellets")) or 1), 1)
	local perShot = damage * pellets
	local interval = 60 / rate
	local mode = Balance.Read(stats, "fireMode")
	if mode == "charge" then
		interval = interval + (tonumber(Balance.Read(stats, "charge.time")) or 0)
	elseif mode == "burst" then
		local count = math.max(tonumber(Balance.Read(stats, "burst.count")) or 3, 1)
		local wait = math.max(tonumber(Balance.Read(stats, "burst.delay")) or 0.3, interval)
		interval = ((count - 1) * interval + wait) / count
	end
	local function whole(n) return num(math.floor(n + 0.5)) end
	local function tenth(n) return num(math.floor(n * 10 + 0.5) / 10) end
	local mag = tonumber(Balance.Read(stats, "magSize")) or 1
	local parts = { ("dps %s"):format(whole(perShot / interval)) }
	if mag ~= math.huge and mag >= 1 then
		local empties = mag * interval
		local reload, shells = Balance.ReloadSeconds(stats)
		table.insert(parts, ("kept up %s"):format(whole(mag * perShot / (empties + reload))))
		table.insert(parts, ("mag %ss"):format(tenth(empties)))
		if shells then table.insert(parts, ("reload %ss a round at a time"):format(tenth(reload))) end
	end
	local body = perShot * limb(stats, "Torso", 1)
	local head = perShot * limb(stats, "Head", 4)
	table.insert(parts, ("%s to kill 100hp (%s head)"):format(num(math.ceil(100 / body)), num(math.ceil(100 / head))))
	local boom = Balance.Read(stats, "projectile.explode")
	if boom then
		boom = type(boom) == "table" and boom or {}
		table.insert(parts, ("blast %s on top"):format(num(tonumber(boom.damage) or BLAST[boom.grade] or 98)))
	end
	return table.concat(parts, ", ")
end

-- The text: a header, the fields, then a line a weapon.
-- entries: { { id = "Pack/Weapon", stats = { ... } } }
function Balance.Format(entries)
	local out = {
		Balance.HEADER,
		"One weapon a line: pack/weapon, a colon, then field=value. Change the",
		"numbers (true/false for yes/no, inf for no limit, a word as it is). Leave a field out to",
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
					local v, why = Balance.ParseFor(key, value)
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
-- that differ from the weapon's own. `mode`: read back from a mode's sheet.
function Balance.Diff(stats, wanted, mode)
	local out = {}
	for _, f in ipairs(Balance.FIELDS) do
		local to = wanted[f[1]]
		if mode and GAME[f[1]] then to = nil end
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
	if type(v) == "string" then return string.format("%q", v) end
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
		if v ~= nil and not GAME[f[1]] then
			Balance.Put(out, f[1], v)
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
		if v ~= nil and not GAME[path] and not same(v, Balance.Read(stats, path)) then
			out[path] = v
			any = true
		end
	end
	return any and out or nil
end

-- WHOSE NUMBERS there are besides the weapon modules' own (the engine's):
-- each pack with game modes has one set, for all of its modes. It is kept in
-- the Balance module of the pack's main mode (its PackInfo's Gamemode; else
-- the one that has a Balance, else the first). roots: the packs; mainOf(root):
-- that mode's name. { { name = the pack's, owner = that mode, unused = other
-- modes with a Balance module, which nothing reads } }: Zombies, Multiplayer.
function Balance.Packs(roots, mainOf)
	local out = {}
	for _, root in ipairs(roots) do
		local folder = root:FindFirstChild("Gamemodes")
		local modes = {}
		for _, mode in ipairs(folder and folder:GetChildren() or {}) do
			if mode:IsA("ModuleScript") or mode:IsA("Folder") then table.insert(modes, mode) end
		end
		table.sort(modes, function(a, b) return a.Name < b.Name end)
		local function has(mode)
			local m = mode:FindFirstChild("Balance")
			return m ~= nil and m:IsA("ModuleScript")
		end
		local main, owner = mainOf(root), nil
		for _, mode in ipairs(modes) do
			if mode.Name == main then owner = mode end
		end
		for _, mode in ipairs(modes) do
			if not owner and has(mode) then owner = mode end
		end
		owner = owner or modes[1]
		if owner then
			local unused = {}
			for _, mode in ipairs(modes) do
				if mode ~= owner and has(mode) then table.insert(unused, mode.Name) end
			end
			table.insert(out, { name = root.Name, owner = owner, unused = unused })
		end
	end
	table.sort(out, function(a, b) return a.name > b.name end)
	return out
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
