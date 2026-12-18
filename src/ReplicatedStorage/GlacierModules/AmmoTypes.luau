-- ModuleScript: ReplicatedStorage.GlacierModules.AmmoTypes
--
-- AMMO BY WEAPON CLASS. A gun says which class of round it takes
-- (`ammoType = "ar"` in its module), and every gun of that class draws on
-- the same pool the player carries: pick up rifle rounds once and both
-- rifles reload from them. Deliberately not calibres -- one type per class
-- of weapon keeps the list short enough to remember.
--
--   key       what a weapon module and a map say ("ar")
--   name      what players read ("Rifle Ammo")
--   short     what the HUD shows beside the count ("AR")
--   carry     the most of it one player can carry
--   box       how many one ammo box or pickup holds when it does not say
--
-- A GUN WITHOUT ammoType is as it always was: its reserve is its own and
-- goes where it goes.
--
-- A PACK can add types of its own, in an `Ammo` module at its top level
-- (Packs/<Pack>/Ammo.luau):
--
--   return {
--       plasma = { name = "Plasma Cells", short = "PL", carry = 60, box = 20 },
--   }
--
-- merged in pack install order. A key that is already taken is refused,
-- unless the entry says `replaces = true` -- then it changes that type's
-- name, carry and box for every gun that uses it. What was refused, and
-- why, is kept (AmmoTypes.Problems) and printed with the pack's install.
--
-- SHARED: the server, every client and the plugin read the same table.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AmmoTypes = {}

-- The engine's own, in the order lists show them.
local ENGINE = {
	{ key = "pistol",  name = "Pistol Ammo",    short = "PST", carry = 120, box = 30 },
	{ key = "smg",     name = "SMG Ammo",       short = "SMG", carry = 180, box = 45 },
	{ key = "ar",      name = "Rifle Ammo",     short = "AR",  carry = 180, box = 30 },
	{ key = "shotgun", name = "Shotgun Shells", short = "SG",  carry = 48,  box = 8 },
	{ key = "lmg",     name = "LMG Ammo",       short = "LMG", carry = 300, box = 100 },
	{ key = "sniper",  name = "Sniper Ammo",    short = "SNP", carry = 30,  box = 10 },
}

AmmoTypes.Defs = {}       -- [key] = { key, name, short, carry, box, pack? }
AmmoTypes.Order = {}      -- keys, engine first then packs in install order
AmmoTypes.Owner = {}      -- [key] = pack name, for a pack's own types
AmmoTypes.Problems = {}   -- [pack] = { "message", ... }

local listeners = {}

local function copy(def)
	local out = {}
	for k, v in pairs(def) do out[k] = v end
	return out
end

-- A key is lower case letters, digits and _, starting with a letter: it is
-- typed into weapon modules and map attributes, so it must not need quotes
-- of its own or depend on case.
function AmmoTypes.ValidKey(key)
	return type(key) == "string" and key:match("^[a-z][a-z0-9_]*$") ~= nil and #key <= 24
end

-- A def from a pack, cleaned: numbers in range, strings trimmed. Returns
-- the clean def and a list of what was wrong (empty when nothing).
function AmmoTypes.Clean(key, raw)
	local problems = {}
	if not AmmoTypes.ValidKey(key) then
		table.insert(problems, ("'%s' is not a usable key (lower case letters, digits and _, starting with a letter)"):format(tostring(key)))
		return nil, problems
	end
	if type(raw) ~= "table" then
		table.insert(problems, ("'%s' is not a table"):format(key))
		return nil, problems
	end
	local def = { key = key }
	def.name = type(raw.name) == "string" and raw.name:match("^%s*(.-)%s*$") or ""
	if def.name == "" then
		def.name = key:upper() .. " Ammo"
		table.insert(problems, ("'%s' has no name; it is called '%s'"):format(key, def.name))
	end
	def.short = type(raw.short) == "string" and raw.short:sub(1, 4) or key:upper():sub(1, 4)
	local carry = tonumber(raw.carry)
	if not carry or carry < 1 then
		table.insert(problems, ("'%s' carry must be a number of at least 1; 100 is used"):format(key))
		carry = 100
	end
	def.carry = math.clamp(math.floor(carry), 1, 100000)
	local box = tonumber(raw.box)
	if not box or box < 1 then
		box = math.max(1, math.floor(def.carry / 4))
	end
	def.box = math.clamp(math.floor(box), 1, def.carry)
	return def, problems
end

local function setEngine()
	table.clear(AmmoTypes.Defs)
	table.clear(AmmoTypes.Order)
	table.clear(AmmoTypes.Owner)
	for _, def in ipairs(ENGINE) do
		AmmoTypes.Defs[def.key] = copy(def)
		table.insert(AmmoTypes.Order, def.key)
	end
end

-- Merges every installed pack's Ammo module (ReplicatedStorage.GlacierContent.PackAmmo,
-- one ModuleScript per pack, Order attribute = install order).
function AmmoTypes.Refresh()
	setEngine()
	table.clear(AmmoTypes.Problems)

	local root = ReplicatedStorage:FindFirstChild("GlacierContent")
	local folder = (root and root:FindFirstChild("PackAmmo")) or ReplicatedStorage:FindFirstChild("PackAmmo")
	local modules = {}
	if folder then
		for _, m in ipairs(folder:GetChildren()) do
			if m:IsA("ModuleScript") then table.insert(modules, m) end
		end
	end
	table.sort(modules, function(a, b)
		local oa, ob = tonumber(a:GetAttribute("Order")) or 0, tonumber(b:GetAttribute("Order")) or 0
		if oa ~= ob then return oa < ob end
		return a.Name < b.Name
	end)

	for _, m in ipairs(modules) do
		local pack = m:GetAttribute("Pack") or m.Name
		local problems = {}
		AmmoTypes.Problems[pack] = problems
		local ok, list = pcall(require, m)
		if not ok then
			table.insert(problems, "does not load: " .. tostring(list))
		elseif type(list) ~= "table" then
			table.insert(problems, "does not return a table of types")
		else
			local keys = {}
			for key in pairs(list) do table.insert(keys, key) end
			table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
			for _, key in ipairs(keys) do
				local raw = list[key]
				local def, why = AmmoTypes.Clean(key, raw)
				for _, w in ipairs(why) do table.insert(problems, w) end
				if def then
					local taken = AmmoTypes.Defs[key]
					if taken and not (type(raw) == "table" and raw.replaces == true) then
						table.insert(problems, ("'%s' is already %s's type; add replaces = true to change it"):format(
							key, AmmoTypes.Owner[key] or "the engine"))
					else
						def.pack = pack
						AmmoTypes.Defs[key] = def
						if not taken then table.insert(AmmoTypes.Order, key) end
						AmmoTypes.Owner[key] = pack
					end
				end
			end
		end
	end

	for _, fn in ipairs(listeners) do task.spawn(fn) end
end

-- Called after every Refresh (a pack installed or removed).
function AmmoTypes.Changed(fn)
	table.insert(listeners, fn)
end

function AmmoTypes.Def(key)
	return key and AmmoTypes.Defs[key] or nil
end

-- The type a weapon's stats ask for, or nil (its own reserve, the old way).
-- An unknown key is nil too, with a warning once: a typo should not silently
-- give a gun a pool nobody can fill.
local warned = {}
function AmmoTypes.Of(stats)
	local key = type(stats) == "table" and stats.ammoType or nil
	if type(key) ~= "string" or key == "" then return nil end
	key = key:lower()
	if AmmoTypes.Defs[key] then return key end
	if not warned[key] then
		warned[key] = true
		warn(("[Ammo] '%s' asks for ammo type '%s', which nothing defines -- it keeps its own reserve"):format(
			tostring(stats.name), key))
	end
	return nil
end

function AmmoTypes.Carry(key)
	local def = AmmoTypes.Defs[key]
	return def and def.carry or 0
end

function AmmoTypes.Name(key)
	local def = AmmoTypes.Defs[key]
	return def and def.name or tostring(key)
end

-- Every type, in list order: { key, name, short, carry, box, pack? }.
function AmmoTypes.List()
	local out = {}
	for _, key in ipairs(AmmoTypes.Order) do table.insert(out, AmmoTypes.Defs[key]) end
	return out
end

setEngine()

-- Kept current on its own wherever it is required (server, client): a pack's
-- module arriving or leaving re-merges.
local function watch()
	local root = ReplicatedStorage:FindFirstChild("GlacierContent")
	local folder = (root and root:FindFirstChild("PackAmmo")) or ReplicatedStorage:FindFirstChild("PackAmmo")
	if not folder then return false end
	local pending = false
	local function later()
		if pending then return end
		pending = true
		task.defer(function()
			pending = false
			AmmoTypes.Refresh()
		end)
	end
	folder.ChildAdded:Connect(later)
	folder.ChildRemoved:Connect(later)
	AmmoTypes.Refresh()
	return true
end

if game:GetService("RunService"):IsRunning() then
	if not watch() then
		-- (It comes in ReplicatedStorage.GlacierContent, or at the root.)
		local conns = {}
		local function arrived(child)
			if child.Name == "PackAmmo" and watch() then
				for _, c in ipairs(conns) do c:Disconnect() end
			end
		end
		table.insert(conns, ReplicatedStorage.ChildAdded:Connect(arrived))
		local root = ReplicatedStorage:FindFirstChild("GlacierContent")
		if root then table.insert(conns, root.ChildAdded:Connect(arrived)) end
	end
end

return AmmoTypes
