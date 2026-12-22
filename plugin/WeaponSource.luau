-- ModuleScript: WeaponSource
--
-- A WEAPON MODULE AS TEXT, for the Weapons tab: find its fields, change one
-- in place, add one that is missing, and write a whole new module. Text in,
-- text out, no Studio, so it is tested outside Studio
-- (tools/test_plugin_code.lua).
--
-- WHAT IT READS. The table the module returns (`return { ... }`, the last
-- one in the file), its named fields (`damage = 36,`) and those of the
-- tables directly inside it (`accuracy = { base = 0.0025 }` is
-- "accuracy.base"). Strings and comments are read past, so a `}` in a
-- comment or a string is not the end of anything; function bodies
-- (`OnReloadStart = function(s) ... end`) are one value.
--
-- WHAT IT WRITES. A field's value, exactly where it is: everything between
-- its `=` and its `,` (or the table's `}`) is replaced and nothing else on
-- the line -- a comment after it stays. A field it does not have goes in
-- as a line of its own before the closing `}` of its table, indented like
-- the line above. Nothing else in the module changes.
--
-- Plain Lua 5.1, like the rest of the plugin.

local WeaponSource = {}

--=====================================================================
-- READING
--=====================================================================

-- The text with every comment and the inside of every string turned to
-- spaces (newlines kept), the same length: what the scanner reads, so a
-- brace in a comment is not a brace. Values are cut from the real text.
local function mask(src)
	local out = {}
	local i, n = 1, #src
	local function blank(a, b)
		for k = a, b do
			if string.sub(src, k, k) == "\n" then out[#out + 1] = "\n" else out[#out + 1] = " " end
		end
	end
	while i <= n do
		local c = string.sub(src, i, i)
		if c == "-" and string.sub(src, i, i + 1) == "--" then
			local level = string.match(src, "^%[(=*)%[", i + 2)
			local stop
			if level then
				local close = "]" .. level .. "]"
				local e = string.find(src, close, i + 4 + #level, true)
				stop = e and (e + #close - 1) or n
			else
				local e = string.find(src, "\n", i, true)
				stop = e and (e - 1) or n
			end
			blank(i, stop)
			i = stop + 1
		elseif c == "\"" or c == "'" then
			local j = i + 1
			while j <= n do
				local d = string.sub(src, j, j)
				if d == "\\" then
					j = j + 2
				elseif d == c or d == "\n" then
					break
				else
					j = j + 1
				end
			end
			out[#out + 1] = c
			blank(i + 1, math.min(j - 1, n))
			if j <= n then out[#out + 1] = string.sub(src, j, j) end
			i = j + 1
		elseif c == "[" and string.match(src, "^%[=*%[", i) then
			local level = string.match(src, "^%[(=*)%[", i)
			local close = "]" .. level .. "]"
			local e = string.find(src, close, i + 2 + #level, true)
			local stop = e and (e + #close - 1) or n
			out[#out + 1] = "\""
			blank(i + 1, stop - 1)
			out[#out + 1] = "\""
			i = stop + 1
		else
			out[#out + 1] = c
			i = i + 1
		end
	end
	return table.concat(out)
end
WeaponSource.Mask = mask

local OPENERS = { ["function"] = true, ["if"] = true, ["do"] = true, ["repeat"] = true }
local CLOSERS = { ["end"] = true, ["until"] = true }

-- The named fields of the table whose `{` is at `open`, and the index of its
-- closing `}`. Each: { key, keyStart, valueStart, valueEnd, sep (its `,`
-- or nil), children (a table value's own fields), close (that table's `}`) }.
local function scanTable(m, open)
	local entries = {}
	local depth = 0        -- brackets and blocks inside the current value
	local i, n = open + 1, #m
	local fresh = true     -- at the start of an entry: a name here is a field
	local cur = nil
	local function finish(at)
		if cur then
			local e = at
			while e >= cur.valueStart and string.match(string.sub(m, e, e), "%s") do e = e - 1 end
			cur.valueEnd = e
			table.insert(entries, cur)
			cur = nil
		end
	end
	while i <= n do
		local c = string.sub(m, i, i)
		if depth == 0 and c == "}" then
			finish(i - 1)
			return entries, i
		elseif depth == 0 and (c == "," or c == ";") then
			if cur then cur.sep = i end
			finish(i - 1)
			fresh = true
			i = i + 1
		elseif c == "{" or c == "(" or c == "[" then
			fresh = false
			depth = depth + 1
			i = i + 1
		elseif c == "}" or c == ")" or c == "]" then
			depth = depth - 1
			i = i + 1
		elseif string.match(c, "[%a_]") then
			local word = string.match(m, "^[%a_][%w_]*", i)
			local after = i + #word
			if OPENERS[word] then
				depth = depth + 1
				fresh = false
			elseif CLOSERS[word] then
				depth = depth - 1
			elseif depth == 0 and fresh then
				local eq = string.match(m, "^%s*()=", after)
				if eq and string.sub(m, eq + 1, eq + 1) ~= "=" then
					local vs = string.match(m, "^%s*()", eq + 1)
					cur = { key = word, keyStart = i, valueStart = vs }
					fresh = false
					if string.sub(m, vs, vs) == "{" then
						local kids, close = scanTable(m, vs)
						cur.children = kids
						cur.close = close
						after = (close or n) + 1
					else
						after = vs
					end
				end
			end
			fresh = false
			i = after
		else
			if not string.match(c, "%s") then fresh = false end
			i = i + 1
		end
	end
	finish(n)
	return entries, nil
end

-- The parsed module: { text, masked, open, close, fields = { [path] = entry } }
-- or nil and why. Paths: "damage", "accuracy.base",
-- "projectile.explode.damage", as deep as its tables go.
function WeaponSource.Parse(text)
	text = text or ""
	local m = mask(text)
	-- The module's own return is the one whose table ends the file: a
	-- `return {` inside a function field is not it.
	local opens = {}
	local from = 1
	while true do
		local s, e = string.find(m, "%f[%w_]return%s*{", from)
		if not s then break end
		table.insert(opens, e)
		from = e + 1
	end
	if #opens == 0 then return nil, "no `return {` -- this module does not return a table" end
	local open, entries, close = nil, nil, nil
	for i = #opens, 1, -1 do
		local en, cl = scanTable(m, opens[i])
		if cl and not string.match(string.sub(m, cl + 1), "%S") then
			open, entries, close = opens[i], en, cl
			break
		end
	end
	if not open then return nil, "the table it returns is not the end of the module, or has no closing `}`" end
	local fields = {}
	local order = {}
	local function index(list, prefix)
		for _, e in ipairs(list) do
			fields[prefix .. e.key] = e
			if e.children then index(e.children, prefix .. e.key .. ".") end
		end
	end
	index(entries, "")
	for _, e in ipairs(entries) do table.insert(order, e.key) end
	return { text = text, masked = m, open = open, close = close, entries = entries, fields = fields, order = order }
end

-- The written value of a path, as text, or nil when it has none.
function WeaponSource.Get(text, path)
	local p = WeaponSource.Parse(text)
	local e = p and p.fields[path]
	if not e then return nil end
	return string.sub(text, e.valueStart, e.valueEnd)
end

--=====================================================================
-- WRITING
--=====================================================================

local function lineStart(text, at)
	local s = at
	while s > 1 and string.sub(text, s - 1, s - 1) ~= "\n" do s = s - 1 end
	return s
end

local function indentAt(text, at)
	return string.match(text, "^[ \t]*", lineStart(text, at)) or ""
end

-- A new field `key = value,` into the table whose fields are `entries` and
-- whose `}` is at `close`. `inner` is the indent for a field when there
-- are none to copy.
local function insertInto(text, masked, entries, close, key, value, inner)
	local last = entries[#entries]
	local indent = last and indentAt(text, last.keyStart) or inner
	local line = indent .. key .. " = " .. value .. ","
	-- The last field gets its comma, if it has none.
	if last and not last.sep then
		text = string.sub(text, 1, last.valueEnd) .. "," .. string.sub(text, last.valueEnd + 1)
		masked = string.sub(masked, 1, last.valueEnd) .. "," .. string.sub(masked, last.valueEnd + 1)
		close = close + 1
	end
	local ls = lineStart(masked, close)
	if string.match(string.sub(masked, ls, close - 1), "^%s*$") then
		-- `}` starts its line: the new line goes above it.
		return string.sub(text, 1, ls - 1) .. line .. "\n" .. string.sub(text, ls)
	end
	-- `{ a = 1 }` on one line: in before the brace.
	local before = string.sub(text, 1, close - 1)
	before = string.gsub(before, "%s+$", "")
	local sep = (string.sub(before, -1) == "{" or string.sub(before, -1) == ",") and " " or ", "
	return before .. sep .. key .. " = " .. value .. " " .. string.sub(text, close)
end

-- The module's text with `path` set to `value` (Lua source: "36",
-- "true", "\"ar\"", "CFrame.new(0, 1, 0)"). Returns the new text, or nil
-- and why.
function WeaponSource.Set(text, path, value)
	local p, why = WeaponSource.Parse(text)
	if not p then return nil, why end
	local e = p.fields[path]
	if e then
		if e.valueEnd < e.valueStart then return nil, path .. " has no value to change" end
		return string.sub(text, 1, e.valueStart - 1) .. value .. string.sub(text, e.valueEnd + 1)
	end
	local parent, key = string.match(path, "^([%a_][%w_%.]*)%.([%a_][%w_]*)$")
	if parent then
		local holder = p.fields[parent]
		if holder and holder.children and holder.close then
			local inner = indentAt(text, holder.keyStart) .. "\t"
			return insertInto(text, p.masked, holder.children, holder.close, key, value, inner)
		elseif holder then
			return nil, parent .. " is not a table here -- change it by hand"
		end
		-- Its table is not there either: made with this in it.
		return WeaponSource.Set(text, parent, "{ " .. key .. " = " .. value .. " }")
	end
	if not string.match(path, "^[%a_][%w_]*$") then return nil, path .. " is not a field name" end
	return insertInto(text, p.masked, p.entries, p.close, path, value, "\t")
end

-- The `id` of an entry like `Fire = { id = "rbxassetid://1", ... }` at
-- `path` ("viewmodelAnims.Fire", "sounds.Reload") set to `id` (a string),
-- the rest of the entry as written; an entry that is a bare string is
-- replaced. Missing: made as `make(literal)`. Returns the new text, or nil
-- and why.
function WeaponSource.SetEntryId(text, path, id, make)
	local p, why = WeaponSource.Parse(text)
	if not p then return nil, why end
	local literal = string.format("%q", id)
	local e = p.fields[path]
	if not e then return WeaponSource.Set(text, path, make(literal)) end
	if e.valueEnd < e.valueStart then return nil, path .. " has no value to change" end
	local vm = string.sub(p.masked, e.valueStart, e.valueEnd)
	if string.match(vm, "^[\"']") then
		return string.sub(text, 1, e.valueStart - 1) .. literal .. string.sub(text, e.valueEnd + 1)
	end
	local q = string.match(vm, "%f[%w_]id%s*=%s*()[\"']")
	if not q then return nil, path .. " has no id = \"...\" in it -- change it by hand" end
	local qs = e.valueStart + q - 1
	local quote = string.sub(text, qs, qs)
	local qe = string.find(p.masked, quote, qs + 1, true)
	if not qe then return nil, path .. "'s id has no closing quote" end
	return string.sub(text, 1, qs - 1) .. literal .. string.sub(text, qe + 1)
end

-- A number (`key = n`) inside the table entry at `path` -- a sound's volume
-- -- changed, or added before its closing brace. A bare id ("...") becomes
-- { id = "...", key = n }. Only the entry's own field, never one inside a
-- table within it; one that is not a plain number is left to change by hand.
function WeaponSource.SetEntryNumber(text, path, key, value)
	local p, why = WeaponSource.Parse(text)
	if not p then return nil, why end
	local e = p.fields[path]
	if not e then return nil, path .. " is not in the module" end
	if e.valueEnd < e.valueStart then return nil, path .. " has no value to change" end
	local num = WeaponSource.Number(value)
	local vm = string.sub(p.masked, e.valueStart, e.valueEnd)
	local vt = string.sub(text, e.valueStart, e.valueEnd)
	if string.match(vm, "^[\"']") then
		return string.sub(text, 1, e.valueStart - 1) .. "{ id = " .. vt .. ", " .. key .. " = " .. num .. " }"
			.. string.sub(text, e.valueEnd + 1)
	end
	if not string.match(vm, "^{") or not string.match(vm, "}$") then
		return nil, path .. " is not a table -- change it by hand"
	end
	-- Its own `key =`: at depth 1, inside the entry's braces only.
	local pos = 1
	while true do
		local s, f = string.find(vm, "%f[%w_]" .. key .. "%s*=%s*", pos)
		if not s then break end
		local depth = 0
		for i = 1, s - 1 do
			local c = string.sub(vm, i, i)
			if c == "{" then depth = depth + 1 elseif c == "}" then depth = depth - 1 end
		end
		if depth == 1 and string.sub(vm, f + 1, f + 1) ~= "=" then
			local numText = string.match(vm, "^%-?[%d%.]+[eE]?[%-+]?%d*", f + 1)
			if not numText then return nil, path .. "." .. key .. " is not a plain number -- change it by hand" end
			local at = e.valueStart + f
			return string.sub(text, 1, at - 1) .. num .. string.sub(text, at + #numText)
		end
		pos = f + 1
	end
	-- None yet: before the closing brace.
	local body = string.sub(vm, 1, #vm - 1)
	local trailing = string.match(body, "%s*$")
	local cut = #body - #trailing
	local prev = string.sub(body, cut, cut)
	local sep = (prev == "," or prev == "{") and " " or ", "
	local at = e.valueStart + cut
	return string.sub(text, 1, at - 1) .. sep .. key .. " = " .. num .. string.sub(text, at)
end

-- The indent of the line the field at `path` is on ("" when it has none).
function WeaponSource.IndentOf(text, path)
	local p = WeaponSource.Parse(text)
	local e = p and p.fields[path]
	if not e then return nil end
	return indentAt(text, e.keyStart)
end

-- A recoil pattern ({ {x, y}, ... }, degrees) as the source the engine
-- reads: three Vector2s a line, inside braces at `indent`.
function WeaponSource.PatternLiteral(points, indent)
	indent = indent or "\t\t"
	local N = WeaponSource.Number
	local lines, row = {}, {}
	for i, p in ipairs(points) do
		local x = math.floor((tonumber(p[1]) or 0) * 100 + 0.5) / 100
		local y = math.floor((tonumber(p[2]) or 0) * 100 + 0.5) / 100
		table.insert(row, ("Vector2.new(%s, %s)"):format(N(x), N(y)))
		if #row == 3 or i == #points then
			table.insert(lines, indent .. "\t" .. table.concat(row, ", ") .. ",")
			row = {}
		end
	end
	return "{\n" .. table.concat(lines, "\n") .. "\n" .. indent .. "}"
end

-- The text without the field at `path` (its whole line, when it has one
-- to itself). Unchanged when there is none.
function WeaponSource.Remove(text, path)
	local p, why = WeaponSource.Parse(text)
	if not p then return nil, why end
	local e = p.fields[path]
	if not e then return text end
	local from, to = e.keyStart, e.sep or e.valueEnd
	local ls = lineStart(text, from)
	if string.match(string.sub(p.masked, ls, from - 1), "^%s*$") then
		local nl = string.find(text, "\n", to + 1, true)
		local rest = string.sub(p.masked, to + 1, (nl or #text + 1) - 1)
		if string.match(rest, "^%s*$") then
			from, to = ls, nl or #text
		end
	end
	return string.sub(text, 1, from - 1) .. string.sub(text, to + 1)
end

-- A field set, or put in, in a module that returns a table of entries --
-- an `Ammo` module's `plasma = { ... },`. Makes `template` when the text
-- is empty.
function WeaponSource.Upsert(text, key, value, template)
	if not string.match(text or "", "%S") then text = template end
	return WeaponSource.Set(text, key, value)
end

--=====================================================================
-- VALUES, AS SOURCE
--=====================================================================

function WeaponSource.Number(n)
	n = tonumber(n) or 0
	if n == math.huge then return "math.huge" end
	if n == math.floor(n) and math.abs(n) < 1e9 then return string.format("%d", n) end
	local t = string.format("%.4f", n)
	t = string.gsub(t, "0+$", "")
	t = string.gsub(t, "%.$", "")
	return t
end

-- A value as Lua source: number, boolean, string -- or an offset
-- { x, y, z, rx, ry, rz } (studs, degrees) as the CFrame the engine reads.
function WeaponSource.Literal(v)
	local t = type(v)
	if t == "number" then return WeaponSource.Number(v) end
	if t == "boolean" then return tostring(v) end
	if t == "string" then return string.format("%q", v) end
	if t == "table" then
		local x, y, z = v[1] or 0, v[2] or 0, v[3] or 0
		local rx, ry, rz = v[4] or 0, v[5] or 0, v[6] or 0
		local N = WeaponSource.Number
		if x == 0 and y == 0 and z == 0 and rx == 0 and ry == 0 and rz == 0 then return "CFrame.identity" end
		local pos = string.format("CFrame.new(%s, %s, %s)", N(x), N(y), N(z))
		if rx == 0 and ry == 0 and rz == 0 then return pos end
		return string.format("%s * CFrame.Angles(math.rad(%s), math.rad(%s), math.rad(%s))", pos, N(rx), N(ry), N(rz))
	end
	return "nil"
end

-- An offset written the way Literal writes one (or Vector3.new, or
-- CFrame.identity), back to { x, y, z, rx, ry, rz }; nil for anything else
-- -- the tab then reads it from the module itself.
function WeaponSource.ReadOffset(valueText)
	if not valueText then return nil end
	local v = string.gsub(valueText, "%s+", "")
	if v == "CFrame.identity" or v == "CFrame.new()" then return { 0, 0, 0, 0, 0, 0 } end
	local a, b, c = string.match(v, "^Vector3%.new%(([^,]+),([^,]+),([^,%)]+)%)$")
	if a then
		a, b, c = tonumber(a), tonumber(b), tonumber(c)
		if a and b and c then return { a, b, c, 0, 0, 0 } end
		return nil
	end
	local px, py, pz, rest = string.match(v, "^CFrame%.new%(([^,]+),([^,]+),([^,%)]+)%)(.*)$")
	if not px then return nil end
	px, py, pz = tonumber(px), tonumber(py), tonumber(pz)
	if not (px and py and pz) then return nil end
	if rest == "" then return { px, py, pz, 0, 0, 0 } end
	local rx, ry, rz = string.match(rest, "^%*CFrame%.Angles%(math%.rad%(([^%)]+)%),math%.rad%(([^%)]+)%),math%.rad%(([^%)]+)%)%)$")
	rx, ry, rz = tonumber(rx), tonumber(ry), tonumber(rz)
	if not (rx and ry and rz) then return nil end
	return { px, py, pz, rx, ry, rz }
end

--=====================================================================
-- A NEW WEAPON
--=====================================================================

-- Where each kind starts. A starting point to tune, not a balance pass:
-- rounded from the example guns (docs/examples/Base/Weapons).
WeaponSource.KINDS = {
	{ key = "pistol", bulletDrag = 0.45, bulletSpeed = 1300, label = "Pistol", slot = "secondary", isAuto = false, fireRate = 400, magSize = 12, maxReserve = 36,
		reloadTime = 2.2, equipTime = 0.8, damage = 30, range = 300, armorRatio = 0.5, speed = 21.25,
		falloff = { 80, 300, 0.6 }, ammoType = "pistol", climb = 1.4,
		accuracy = { 0.004, 0.03, 0.2, 0.85, 0.004, 0.2, 0.03, 16 } },
	{ key = "smg", bulletDrag = 0.4, bulletSpeed = 1400, label = "SMG", slot = "primary", isAuto = true, fireRate = 800, magSize = 30, maxReserve = 90,
		reloadTime = 2.4, equipTime = 0.9, damage = 24, range = 250, armorRatio = 0.6, speed = 20.5,
		falloff = { 60, 250, 0.5 }, ammoType = "smg", climb = 0.7,
		accuracy = { 0.006, 0.02, 0.2, 0.85, 0.002, 0.18, 0.03, 16 } },
	{ key = "rifle", bulletDrag = 0.2, bulletSpeed = 2400, label = "Rifle", slot = "primary", isAuto = true, fireRate = 600, magSize = 30, maxReserve = 90,
		reloadTime = 2.4, equipTime = 1, damage = 33, range = 500, armorRatio = 1.4, speed = 19.8,
		falloff = { 200, 550, 0.62 }, ammoType = "ar", climb = 1,
		accuracy = { 0.0025, 0.055, 0.28, 0.75, 0.0015, 0.25, 0.02, 16 } },
	{ key = "shotgun", bulletDrag = 0.6, bulletSpeed = 1100, label = "Shotgun", slot = "primary", isAuto = false, fireRate = 70, magSize = 7, maxReserve = 28,
		reloadTime = 3, equipTime = 1, damage = 90, range = 120, armorRatio = 1, speed = 20,
		falloff = { 15, 60, 0.25 }, ammoType = "shotgun", climb = 4,
		accuracy = { 0.02, 0.04, 0.25, 0.85, 0.01, 0.2, 0.05, 16 } },
	{ key = "lmg", bulletDrag = 0.2, bulletSpeed = 2300, label = "LMG", slot = "primary", isAuto = true, fireRate = 750, magSize = 100, maxReserve = 200,
		reloadTime = 5.5, equipTime = 1.2, damage = 32, range = 500, armorRatio = 1.5, speed = 18,
		falloff = { 180, 500, 0.6 }, ammoType = "lmg", climb = 0.6,
		accuracy = { 0.006, 0.06, 0.3, 0.7, 0.0012, 0.25, 0.02, 16 } },
	{ key = "sniper", bulletDrag = 0.1, bulletSpeed = 3200, label = "Sniper", slot = "primary", isAuto = false, fireRate = 45, magSize = 5, maxReserve = 20,
		reloadTime = 3.5, equipTime = 1.2, damage = 100, range = 1000, armorRatio = 1.9, speed = 18,
		falloff = { 500, 1000, 0.85 }, ammoType = "sniper", climb = 6, kick = 3, scoped = true,
		accuracy = { 0.0008, 0.12, 0.35, 0.6, 0.02, 0.3, 0.05, 16 } },
	{ key = "charge", bulletDrag = 0.05, bulletSpeed = 3600, label = "Charge", slot = "primary", isAuto = false, fireRate = 60, magSize = 4, maxReserve = 16,
		reloadTime = 3.2, equipTime = 1.1, damage = 120, range = 1000, armorRatio = 1.9, speed = 18,
		falloff = { 600, 1000, 0.9 }, ammoType = "sniper", climb = 7, kick = 3.5, scoped = true,
		accuracy = { 0.0006, 0.1, 0.3, 0.6, 0.01, 0.25, 0.04, 16 },
		charge = { time = 1.2, minimum = 0.3, damageMin = 0.35, maxHold = 0 } },
	{ key = "melee", label = "Melee", slot = "melee", isAuto = false, fireRate = 90, melee = true,
		equipTime = 0.6, damage = 55, range = 6, armorRatio = 1, speed = 22.7 },
}

function WeaponSource.Kind(key)
	for _, k in ipairs(WeaponSource.KINDS) do
		if k.key == key then return k end
	end
	return WeaponSource.KINDS[3]
end

-- A name a module can have and code can type: letters, digits, _ and -,
-- starting with a letter.
function WeaponSource.ValidName(name)
	return type(name) == "string" and #name <= 40 and string.match(name, "^[%a][%w_%-]*$") ~= nil
end

-- The whole source of a new weapon module. f: name, kind (a KINDS key),
-- and any of: slot, isAuto, fireRate, magSize, maxReserve, reloadTime,
-- damage, range, ammoType (a class, or "" for its own reserve), fireId
-- (a sound id), fireKey (the sound key others hear it by).
function WeaponSource.Template(f)
	local k = WeaponSource.Kind(f.kind)
	local N, L = WeaponSource.Number, WeaponSource.Literal
	local function pick(field, default)
		if f[field] ~= nil and f[field] ~= "" then return f[field] end
		return default
	end
	local name = f.name
	local out = {}
	local function add(s) out[#out + 1] = s end

	add("-- ModuleScript: " .. name)
	add("-- Made by Glacier Dev Tools (Weapons tab) from its " .. k.label .. " starting numbers. Tune")
	add("-- it there or by hand; every field is explained in")
	add("-- docs/examples/Base/Weapons/ak47.luau.")
	add("")
	add("local Name = " .. L(name))
	add("")
	add("return {")
	add("\tname = Name,")
	add("\tslot = " .. L(pick("slot", k.slot)) .. ",")
	add("\tmaxPlayerSpeed = " .. N(k.speed) .. ",   -- studs/second while this is in hand")
	add("\tisAuto = " .. tostring(pick("isAuto", k.isAuto)) .. ",")
	if k.charge then
		local c = k.charge
		add("\t-- Hold the trigger to charge, let go to fire (ReplicatedStorage.GlacierModules.WeaponCharge).")
		add("\tfireMode = \"charge\",")
		add("\tcharge = {")
		add("\t\ttime = " .. N(c.time) .. ",        -- seconds to a full charge")
		add("\t\tminimum = " .. N(c.minimum) .. ",     -- of a full charge to fire at all; let go sooner and it cancels")
		add("\t\tdamageMin = " .. N(c.damageMin) .. ",  -- damage at the minimum, times damage; full: all of it")
		add("\t\tmaxHold = " .. N(c.maxHold) .. ",       -- seconds held full before it fires itself; 0: as long as you like")
		add("\t},")
	end
	add("\tfireRate = " .. N(pick("fireRate", k.fireRate)) .. ",      -- rounds a minute")
	if k.melee then
		add("\tmagSize = math.huge,   -- melee: never reloads")
	else
		add("\tmagSize = " .. N(pick("magSize", k.magSize)) .. ",")
		add("\tmaxReserve = " .. N(pick("maxReserve", k.maxReserve)) .. ",   -- the rounds it comes with")
		local ammo = pick("ammoType", k.ammoType)
		if ammo and ammo ~= "" and ammo ~= "none" then
			add("\t-- Which pool of rounds it reloads from, shared by every gun of the class")
			add("\t-- (pistol, smg, ar, shotgun, lmg, sniper, or a pack's own).")
			add("\tammoType = " .. L(ammo) .. ",")
		end
		add("\treloadTime = " .. N(pick("reloadTime", k.reloadTime)) .. ",")
	end
	add("\tequipTime = " .. N(k.equipTime) .. ",      -- seconds after drawing before it fires")
	add("\tdamage = " .. N(pick("damage", k.damage)) .. ",")
	add("\trange = " .. N(pick("range", k.range)) .. ",")
	add("\tarmorRatio = " .. N(k.armorRatio) .. ",")
	if k.falloff then
		add("\tfalloffStart = " .. N(k.falloff[1]) .. ",   -- studs before damage starts dropping")
		add("\tfalloffEnd = " .. N(k.falloff[2]) .. ",")
		add("\tfalloffMin = " .. N(k.falloff[3]) .. ",")
	end
	add("")
	add("\t-- Where it sits: in first person on top of the player's own settings, and")
	add("\t-- moving a body's arms in third person (Dev Tools' Weapons tab moves these).")
	add("\tviewmodelOffset = CFrame.identity,")
	add("\tbodyOffset = CFrame.identity,")
	if not k.melee then
		add("")
		add("\trecoil = {")
		add("\t\tscale = 1,")
		add("\t\tvariance = 1,")
		add("\t\tjitterDegrees = 0.3,")
		add("\t\tcooldownMul = 1,")
		if k.kick then
			add("\t\t-- The camera's jolt on the first shot of a burst (degrees up; the view")
			add("\t\t-- only -- the round goes where you aimed), and seconds to settle.")
			add("\t\tfirstShotKick = " .. N(k.kick) .. ",")
			add("\t\tkickRecover = 0.35,")
		else
			add("\t\t-- firstShotKick = 2,  -- degrees the camera jolts on a first shot (the view only)")
		end
		add("\t\t-- Absolute view offsets in degrees (X yaw, Y pitch); the first is zero.")
		add("\t\tpattern = {")
		local shots = math.min(tonumber(pick("magSize", k.magSize)) or 10, 30)
		local row = {}
		for i = 1, shots do
			local y = math.min((i - 1) * k.climb, 10)
			local x = (i > 6) and (math.sin(i * 0.9) * 1.5) or 0
			table.insert(row, string.format("Vector2.new(%s, %s)", N(math.floor(x * 100 + 0.5) / 100), N(math.floor(y * 100 + 0.5) / 100)))
			if #row == 3 or i == shots then
				add("\t\t\t" .. table.concat(row, ", ") .. ",")
				row = {}
			end
		end
		add("\t\t},")
		add("\t},")
		local a = k.accuracy
		add("")
		add("\t-- Half-angles in radians (the cone, separate from recoil).")
		add("\taccuracy = {")
		add("\t\tbase = " .. N(a[1]) .. ",")
		add("\t\tmoving = " .. N(a[2]) .. ",")
		add("\t\tair = " .. N(a[3]) .. ",")
		add("\t\tcrouchMul = " .. N(a[4]) .. ",")
		add("\t\tperShot = " .. N(a[5]) .. ",")
		add("\t\tmax = " .. N(a[6]) .. ",")
		add("\t\trecovery = " .. N(a[7]) .. ",")
		add("\t\tmaxSpeed = " .. N(a[8]) .. ",")
		add("\t},")
	end
	add("")
	add("\t-- First-person poses. Any left out use the shared set (AnimDefs).")
	add("\tviewmodelAnims = {},")
	add("\tpuppetAnims = {},")
	add("")
	add("\tsounds = {")
	local fireId = f.fireId
	if fireId and fireId ~= "" then
		add("\t\tFire = { id = " .. L(fireId) .. ", volume = 0.7, pitchVar = 0.08, netKey = " .. L(f.fireKey or ("fire_" .. name)) .. " },")
	else
		add("\t\t-- Fire = { id = \"rbxassetid://...\", volume = 0.7, pitchVar = 0.08, netKey = \"fire_\" .. Name },")
	end
	if k.charge then
		add("\t\t-- ChargeStart = { id = \"rbxassetid://...\", volume = 0.6 },   -- the wind-up, cut off on release")
		add("\t\t-- ChargeReady = { id = \"rbxassetid://...\", volume = 0.6 },   -- fully charged")
		add("\t\t-- ChargeCancel = { id = \"rbxassetid://...\", volume = 0.5 },  -- let go too soon")
	end
	add("\t},")
	if not k.melee then
		add("")
		add("\ttracer = { color = Color3.fromRGB(255, 230, 150), width = 0.05, life = 0.06, chance = 1 },")
		add("\timpact = { particles = 8, holeSize = 0.25 },")
		add("")
		add("\t-- ITS ROUNDS FLY (sv_ballistics): studs/s, how hard they drop (of")
		add("\t-- gravity) and the air's drag (share of speed lost a second: the arc")
		add("\t-- steepens with range). model = a Model's name at the ReplicatedStorage root to")
		add("\t-- draw instead of a small sphere. ballistic = false: hitscan.")
		add("\tbullet = { speed = " .. N(k.bulletSpeed or 2200) .. ", drop = 1, drag = " .. N(k.bulletDrag or 0.2) .. " },")
		add("")
		add("\t-- SPENT SHELLS: thrown on each shot, at the Fire animation's event \"Eject\"")
		add("\t-- (Animation Editor: Add Animation Event); reload = { ... } for a reload.")
		add("\t-- shells = { fire = { marker = \"Eject\", count = 1 } },")
		if k.scoped then
			add("")
			add("\t-- ALT FIRE ZOOMS: field of view at each press; a picture over the screen")
			add("\t-- (image = an image id; a plain lens when left out); slower look, a")
			add("\t-- tight spread in it and a wild one out of it. Animations ScopeIn,")
			add("\t-- ScopeIdle, ScopeFire and ScopeOut, and sounds ScopeIn / ScopeOut.")
			add("\tscope = { zoom = { 40, 15 }, overlay = true, sensitivity = 0.4, spread = 0.2, hipSpread = 4, unscopeOnFire = "
				.. (k.key == "sniper" and "true" or "false") .. " },")
		end
	end
	add("}")
	return table.concat(out, "\n") .. "\n"
end

--=====================================================================
-- ITEMS (the Items tab's New item)
--=====================================================================
-- Where an item's numbers start. `survival`: the pack's items carry an
-- Entropy-style `survival` block (category, stack, consume, place, recipe)
-- -- then a heal is written as survival.consume, which that system turns
-- into a use; otherwise as the engine's own server.OnUse.

WeaponSource.ITEM_KINDS = {
	{ key = "heal", label = "Heal / food", note = "used from the hand: heals (or feeds, with survival)" },
	{ key = "material", label = "Material", note = "stacks; worth `material` scrap at an engineer's depot" },
	{ key = "placeable", label = "Placeable", note = "held as a kit and placed (survival packs)" },
	{ key = "held", label = "Held tool", note = "held, does nothing by itself: a torch, a map" },
	{ key = "gear", label = "Gear", note = "worn: boosts a class (melee, ranged, rogue, healer, engineer)" },
}

WeaponSource.CLASSES = { "melee", "ranged", "rogue", "healer", "engineer" }
WeaponSource.GEAR_SLOTS = { "head", "body", "legs", "accessory" }

function WeaponSource.ItemKind(key)
	for _, k in ipairs(WeaponSource.ITEM_KINDS) do
		if k.key == key then return k end
	end
	return WeaponSource.ITEM_KINDS[1]
end

-- f: { name, kind, survival (bool), heal, class, gearSlot }
function WeaponSource.ItemTemplate(f)
	local k = WeaponSource.ItemKind(f.kind)
	local N, L = WeaponSource.Number, WeaponSource.Literal
	local name = f.name
	local out = {}
	local function add(line) out[#out + 1] = line end
	local survival = f.survival == true

	add("-- ModuleScript: " .. name)
	add("-- Made by Glacier Dev Tools (Items tab) as a " .. k.label .. ". Its world model is the Model")
	add("-- beside this module, of the same name: replace it with real art and nothing")
	add("-- else has to change. docs/examples/Base/Items/Apple.luau explains the hooks.")
	add("")
	if k.key == "heal" and not survival then
		add("local ReplicatedStorage = game:GetService(\"ReplicatedStorage\")")
		add("local Glacier = require(ReplicatedStorage:WaitForChild(\"Glacier\"))")
		add("")
		add("local HEAL = " .. N(tonumber(f.heal) or 25))
		add("")
	end
	add("return {")
	add("\tname = " .. L(name) .. ",")
	add("\tslot = \"utility\",")
	if k.key == "heal" then
		add("\t-- How long a use takes: the animation's window, and the most often it is used.")
		add("\tuseTime = 1,")
	end
	if k.key == "placeable" then
		add("\t-- Carried as a packed kit; held, it is placed.")
		add("\theldModel = \"EntropyKit\",")
	end
	if k.key == "material" then
		add("\t-- What one is worth at an engineer's depot (DroneDepot), in scrap.")
		add("\tmaterial = 1,")
	end
	if k.key == "gear" then
		local class = f.class or "ranged"
		add("\t-- WORN, not held: what it gives the class it is for, while worn")
		add("\t-- (ReplicatedStorage.GlacierModules.Classes: damage, speed, and the class's own).")
		add("\tgear = {")
		add("\t\tslot = " .. L(f.gearSlot or "body") .. ",   -- head, body, legs or accessory")
		add("\t\tbonuses = {")
		add("\t\t\t" .. class .. " = { damage = 0.08 },   -- +8% " .. class .. " damage")
		add("\t\t},")
		add("\t},")
	end
	add("")
	add("\t-- The poses in the hand, by name (Animations & sounds in the Items tab).")
	add("\tviewmodelAnims = {},")
	add("\tsounds = {},")
	if survival then
		local category = ({ heal = "Medical", material = "Resource", placeable = "Build", held = "Tool", gear = "Gear" })[k.key] or "Other"
		local stack = ({ heal = 10, material = 50, placeable = 10, held = 1, gear = 1 })[k.key] or 1
		add("")
		add("\t-- What the survival system reads. Every field is optional.")
		add("\tsurvival = {")
		add("\t\tcategory = " .. L(category) .. ",")
		add("\t\tstack = " .. N(stack) .. ",")
		add("\t\tdescription = \"\",")
		if k.key == "heal" then
			add("\t\tconsume = { heal = " .. N(tonumber(f.heal) or 25) .. " },")
		end
		if k.key == "placeable" then
			add("\t\tplace = { grid = 0.5, rotate = 15 },")
		end
		add("\t\t-- recipe = { inputs = { { \"ScrapMetal\", 2 } } },")
		add("\t},")
	elseif k.key == "heal" then
		add("")
		add("\tserver = {")
		add("\t\tOnUse = function(plr, item, ctx)")
		add("\t\t\tlocal now = Glacier.HealthOf(plr)")
		add("\t\t\t-- At full health: refused, so it is not spent on nothing.")
		add("\t\t\tif now and now.health and now.health >= (now.maxHealth or 100) then return false end")
		add("\t\t\tGlacier.Heal(plr, HEAL)")
		add("\t\t\treturn \"consume\"")
		add("\t\tend,")
		add("\t},")
	end
	add("}")
	return table.concat(out, "\n") .. "\n"
end

--=====================================================================
-- A PACK'S AMMO MODULE
--=====================================================================

WeaponSource.AMMO_TEMPLATE = [[
-- Ammo: this pack's ammo classes (ReplicatedStorage.GlacierModules.AmmoTypes). A gun whose
-- module says ammoType = "<key>" reloads from the player's pool of it.
-- Merged when the pack installs, after the engine's own (pistol, smg, ar,
-- shotgun, lmg, sniper). replaces = true changes one of those instead.
-- Dev Tools' Weapons tab adds classes here; ammo_list in the console shows
-- what was merged.
return {
}
]]

-- The engine's own classes (ReplicatedStorage.GlacierModules.AmmoTypes), for when the
-- place does not have that module to read.
WeaponSource.ENGINE_AMMO = { "pistol", "smg", "ar", "shotgun", "lmg", "sniper" }

-- A new ammo class, checked the way AmmoTypes will take it at install.
-- form: key, name, short, carry, box (text or numbers), replaces. owners:
-- [key] = "engine" or a pack's name, for every class there is. pack: the
-- pack it goes in. Returns { errors = {...}, def }.
function WeaponSource.CheckAmmo(form, owners, pack)
	local r = { errors = {} }
	local function trim(v) return (string.gsub(tostring(v or ""), "^%s*(.-)%s*$", "%1")) end
	local key = trim(form.key)
	local name = trim(form.name)
	local short = trim(form.short)
	if key == "" then
		table.insert(r.errors, "Give it a key: what a gun's ammoType says, like plasma.")
	elseif not string.match(key, "^[a-z][a-z0-9_]*$") or #key > 24 then
		table.insert(r.errors, "A key is lower case letters, digits and _, starting with a letter, up to 24.")
	end
	if name == "" then table.insert(r.errors, "Give it a name players read, like Plasma Cells.") end
	local carry = tonumber(trim(form.carry))
	if not carry or carry < 1 or carry ~= math.floor(carry) then
		table.insert(r.errors, "Carry is a whole number of at least 1: the most one player can hold.")
	end
	local box = tonumber(trim(form.box))
	if not box or box < 1 or box ~= math.floor(box) then
		table.insert(r.errors, "Box is a whole number of at least 1: what one ammo box holds.")
	elseif carry and box > carry then
		table.insert(r.errors, "A box cannot hold more than can be carried.")
	end
	local owner = owners and owners[key]
	if owner and owner ~= pack and not form.replaces then
		table.insert(r.errors, ("%s is already %s's -- turn Replace on to change it."):format(key, owner))
	end
	if short == "" then short = string.sub(string.upper(key), 1, 4) end
	r.def = { key = key, name = name, short = string.sub(short, 1, 4), carry = carry or 0, box = box or 0,
		replaces = (owner ~= nil and owner ~= pack and form.replaces) and true or nil }
	return r
end

-- The line for an ammo class: { name, short, carry, box[, replaces] }.
function WeaponSource.AmmoEntry(def)
	local parts = {
		"name = " .. string.format("%q", def.name),
		"short = " .. string.format("%q", def.short),
		"carry = " .. WeaponSource.Number(def.carry),
		"box = " .. WeaponSource.Number(def.box),
	}
	if def.replaces then table.insert(parts, "replaces = true") end
	return "{ " .. table.concat(parts, ", ") .. " }"
end

--=====================================================================
-- ARMOUR, SETS AND RECIPES (the Items tab's Armour, Armour sets, Recipe)
--=====================================================================

-- What a bonus can say, by class: `all` counts for every class
-- (ReplicatedStorage.GlacierModules.Classes.KEYS, kept in step by the plugin test).
WeaponSource.CLASS_KEYS = {
	all = { "damage", "speed" },
	melee = {},
	ranged = {},
	rogue = { "stealth", "stealthRegen", "stealthStrike" },
	healer = { "heal" },
	engineer = { "drones", "turrets", "buildSpeed" },
}

-- The keys a class's bonus can have: `all`'s, then its own.
function WeaponSource.KeysFor(class)
	local out = {}
	for _, k in ipairs(WeaponSource.CLASS_KEYS.all) do table.insert(out, k) end
	if class ~= "all" then
		for _, k in ipairs(WeaponSource.CLASS_KEYS[class] or {}) do table.insert(out, k) end
	end
	return out
end

local CLASS_ORDER = { all = 0, melee = 1, ranged = 2, rogue = 3, healer = 4, engineer = 5 }

-- Bonus rows ({ { class, key, value } }) as source:
-- { rogue = { damage = 0.1, stealth = 100 } }. Rows with no number are
-- left out; "{}" when none are left.
function WeaponSource.BonusLiteral(rows)
	local byClass, classes = {}, {}
	for _, row in ipairs(rows or {}) do
		local class, key, v = row[1], row[2], tonumber(row[3])
		if type(class) == "string" and type(key) == "string" and v then
			if not byClass[class] then
				byClass[class] = {}
				table.insert(classes, class)
			end
			table.insert(byClass[class], key .. " = " .. WeaponSource.Number(v))
		end
	end
	if #classes == 0 then return "{}" end
	table.sort(classes, function(a, b) return (CLASS_ORDER[a] or 9) < (CLASS_ORDER[b] or 9) end)
	local parts = {}
	for _, class in ipairs(classes) do
		table.insert(parts, class .. " = { " .. table.concat(byClass[class], ", ") .. " }")
	end
	return "{ " .. table.concat(parts, ", ") .. " }"
end

-- A bonuses table as written back to rows: { { class, key, value } }.
function WeaponSource.ParseBonuses(text)
	local rows = {}
	for class, inner in string.gmatch(text or "", "([%a_][%w_]*)%s*=%s*(%b{})") do
		for key, v in string.gmatch(inner, "([%a_][%w_]*)%s*=%s*(%-?[%d%.]+)") do
			table.insert(rows, { class, key, tonumber(v) })
		end
	end
	return rows
end

-- Asset ids out of whatever was pasted: "123, rbxassetid://456,
-- https://www.roblox.com/catalog/789/Hat" -> { 123, 456, 789 }.
function WeaponSource.AssetIds(text)
	local out = {}
	for piece in string.gmatch(tostring(text or ""), "[^,%s]+") do
		local id = string.match(piece, "catalog/(%d+)") or string.match(piece, "(%d+)%D*$")
		if id and tonumber(id) and tonumber(id) > 0 then table.insert(out, tonumber(id)) end
	end
	return out
end

-- A worn look ({ shirt, pants, tshirt = id-or-nil, accessories = { ids } })
-- as source -- the shape an NPC kind's look has (ReplicatedStorage.GlacierModules.NPCLook):
-- { shirt = { 123 }, accessories = { 456, 789 } }. nil when it has nothing.
function WeaponSource.LookLiteral(look)
	local parts = {}
	for _, key in ipairs({ "shirt", "pants", "tshirt" }) do
		local id = look and tonumber(look[key])
		if id and id > 0 then table.insert(parts, key .. " = { " .. WeaponSource.Number(id) .. " }") end
	end
	local acc = {}
	for _, id in ipairs(look and look.accessories or {}) do
		if tonumber(id) then table.insert(acc, WeaponSource.Number(tonumber(id))) end
	end
	if #acc > 0 then table.insert(parts, "accessories = { " .. table.concat(acc, ", ") .. " }") end
	if #parts == 0 then return nil end
	return "{ " .. table.concat(parts, ", ") .. " }"
end

-- A look as written back: { shirt, pants, tshirt = id, accessories = { ids } }.
function WeaponSource.ParseLook(text)
	local look = { accessories = {} }
	for _, key in ipairs({ "shirt", "pants", "tshirt" }) do
		local inner = string.match(text or "", key .. "%s*=%s*(%b{})")
		local id = inner and string.match(inner, "(%d+)")
		if id then look[key] = tonumber(id) end
	end
	local inner = string.match(text or "", "accessories%s*=%s*(%b{})")
	if inner then
		for id in string.gmatch(inner, "(%d+)") do table.insert(look.accessories, tonumber(id)) end
	end
	return look
end

-- A recipe ({ station, count, inputs = { { class, n } } }) as source:
-- { station = "Workbench", inputs = { { "ScrapMetal", 2 } }, count = 2 }.
function WeaponSource.RecipeLiteral(r)
	local parts = {}
	if type(r.station) == "string" and r.station ~= "" then
		table.insert(parts, "station = " .. string.format("%q", r.station))
	end
	local inputs = {}
	for _, pair in ipairs(r.inputs or {}) do
		local n = math.floor(tonumber(pair[2]) or 0)
		if type(pair[1]) == "string" and pair[1] ~= "" and n > 0 then
			table.insert(inputs, ("{ %q, %d }"):format(pair[1], n))
		end
	end
	table.insert(parts, "inputs = { " .. table.concat(inputs, ", ") .. " }")
	local count = math.floor(tonumber(r.count) or 1)
	if count > 1 then table.insert(parts, "count = " .. count) end
	return "{ " .. table.concat(parts, ", ") .. " }"
end

-- A recipe as written back: { station, count, inputs = { { class, n } } }.
function WeaponSource.ParseRecipe(text)
	local r = { station = nil, count = 1, inputs = {} }
	if not text then return r end
	r.station = string.match(text, "station%s*=%s*\"([^\"]*)\"")
	r.count = tonumber(string.match(text, "count%s*=%s*(%d+)")) or 1
	local inner = string.match(text, "inputs%s*=%s*(%b{})")
	if inner then
		for class, n in string.gmatch(inner, "{%s*\"([^\"]+)\"%s*,%s*(%d+)%s*}") do
			table.insert(r.inputs, { class, tonumber(n) })
		end
	end
	return r
end

local function unquote(text)
	local body = text and string.match(text, "^%s*\"(.*)\"%s*$")
	if not body then return text and string.match(text, "^%s*'(.*)'%s*$") or nil end
	body = string.gsub(body, "\\n", "\n")
	body = string.gsub(body, "\\\"", "\"")
	body = string.gsub(body, "\\\\", "\\")
	return body
end
WeaponSource.Unquote = unquote

-- A piece of ARMOUR: worn gear in `slot`, with its bonuses (rows), the set
-- it is in, and how it looks on (LookLiteral's look). f: name, slot,
-- bonuses, set, look, survival (a survival block, as the pack's items
-- have), description.
function WeaponSource.ArmourTemplate(f)
	local L = function(v) return string.format("%q", v) end
	local out = {}
	local function add(line) table.insert(out, line) end
	add(("-- %s -- worn gear (armour). Made by Glacier Dev Tools (Items tab, Armour)."):format(f.name))
	add("-- Worn, not held: the pack decides how it goes on (Entropy Station: Wear in")
	add("-- the bag) and the engine adds its bonuses, its set's when the whole set")
	add("-- is on, and its look on the body (docs/CLASSES.md). Its world model is")
	add("-- the box beside this module: replace it with real art of the same name.")
	add("return {")
	add("\tname = " .. L(f.name) .. ",")
	add("\tslot = \"utility\",")
	add("")
	add("\tgear = {")
	add("\t\tslot = " .. L(f.slot or "body") .. ",   -- head, body, legs or accessory")
	if type(f.set) == "string" and f.set ~= "" then add("\t\tset = " .. L(f.set) .. ",") end
	add("\t\tbonuses = " .. WeaponSource.BonusLiteral(f.bonuses) .. ",")
	local look = WeaponSource.LookLiteral(f.look)
	if look then
		add("\t\t-- On the body when worn: catalog ids, as an NPC's look (shirt, pants,")
		add("\t\t-- tshirt, accessories).")
		add("\t\tlook = " .. look .. ",")
	else
		add("\t\t-- look = { shirt = { 0 }, pants = { 0 }, accessories = { 0 } },")
	end
	add("\t},")
	if f.survival then
		add("")
		add("\tsurvival = {")
		add("\t\tcategory = \"Gear\",")
		add("\t\tstack = 1,")
		add("\t\tdescription = " .. L(f.description or "") .. ",")
		add("\t\t-- recipe = { station = \"Workbench\", inputs = { { \"Cloth\", 2 } } },")
		add("\t},")
	end
	add("}")
	return table.concat(out, "\n") .. "\n"
end

-- One set's entry in a pack's ArmorSets module:
-- { name = "...", pieces = { ... }, bonuses = { ... }, description = "..." }.
function WeaponSource.SetEntry(def)
	local pieces = {}
	for _, p in ipairs(def.pieces or {}) do table.insert(pieces, string.format("%q", p)) end
	return "{\n"
		.. "\t\tname = " .. string.format("%q", def.name or def.id or "") .. ",\n"
		.. "\t\tpieces = { " .. table.concat(pieces, ", ") .. " },\n"
		.. "\t\tbonuses = " .. WeaponSource.BonusLiteral(def.bonuses) .. ",\n"
		.. "\t\tdescription = " .. string.format("%q", def.description or "") .. ",\n"
		.. "\t}"
end

WeaponSource.SETS_TEMPLATE = "-- Armour sets (ReplicatedStorage.GlacierModules.ArmorSets; docs/CLASSES.md): each set's\n"
	.. "-- bonus counts only with every piece on. Made by Glacier Dev Tools.\n"
	.. "return {\n}\n"

-- The sets a pack's ArmorSets module has: { { id, name, pieces, bonuses
-- (rows), description } }, in the order written.
function WeaponSource.ReadSets(text)
	local p = WeaponSource.Parse(text)
	local out = {}
	if not p then return out end
	for _, e in ipairs(p.entries) do
		if e.children then
			local function field(key)
				local f = p.fields[e.key .. "." .. key]
				return f and f.valueEnd >= f.valueStart and string.sub(text, f.valueStart, f.valueEnd) or nil
			end
			local pieces = {}
			for piece in string.gmatch(field("pieces") or "", "\"([^\"]+)\"") do table.insert(pieces, piece) end
			table.insert(out, {
				id = e.key,
				name = unquote(field("name")) or e.key,
				pieces = pieces,
				bonuses = WeaponSource.ParseBonuses(field("bonuses")),
				description = unquote(field("description")) or "",
			})
		end
	end
	return out
end

return WeaponSource
