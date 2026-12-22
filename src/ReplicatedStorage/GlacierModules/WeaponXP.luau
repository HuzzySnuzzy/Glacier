-- ModuleScript: WeaponXP
-- WEAPON LEVELS, shared (docs/WEAPON_LEVELS.md): how much XP each level
-- takes, what level an amount of XP is, and what a gun unlocks when -- all
-- read from the game's own settings, ReplicatedStorage.GlacierModules.WeaponLevels (one
-- for the whole game; Dev Tools' Gunsmith tab writes it).
--
-- XP belongs to the gun a gun was made from (ItemRegistry.BaseOf): an AK
-- with a red dot, or upgraded, levels the AK. The server keeps it in the
-- player's save (WeaponXPServer); the client is sent it (Player/WeaponXP).
--
-- Plain Lua 5.1 (tools/test_weapon_xp.lua runs it outside Roblox).

local WeaponXP = {}

local DEFAULTS = {
	maxLevel = 20,
	first = 1000,
	step = 250,
	kill = 100,
	headshot = 50,
	unlisted = "open",
	unlocks = {},
}

local settings = nil     -- the game's, with the defaults under it
local settingsFrom = nil -- the module they came from

local function fill(t)
	local out = {}
	for k, v in pairs(DEFAULTS) do out[k] = v end
	if type(t) == "table" then
		for k, v in pairs(t) do out[k] = v end
	end
	out.maxLevel = math.max(1, math.floor(tonumber(out.maxLevel) or DEFAULTS.maxLevel))
	out.first = math.max(1, tonumber(out.first) or DEFAULTS.first)
	out.step = math.max(0, tonumber(out.step) or DEFAULTS.step)
	out.kill = math.max(0, tonumber(out.kill) or DEFAULTS.kill)
	out.headshot = math.max(0, tonumber(out.headshot) or DEFAULTS.headshot)
	if out.unlisted ~= "locked" then out.unlisted = "open" end
	if type(out.unlocks) ~= "table" then out.unlocks = {} end
	return out
end

-- Settings to use instead of the game's (a test; Dev Tools' preview).
function WeaponXP.Use(t)
	settings = fill(t)
	settingsFrom = false
end

-- The game's settings (ReplicatedStorage.GlacierModules.WeaponLevels), defaults filled in.
function WeaponXP.Settings()
	if settingsFrom == false then return settings end
	local module = nil
	if game then
		local rs = game:GetService("ReplicatedStorage")
		module = (rs:FindFirstChild("GlacierModules") or rs):FindFirstChild("WeaponLevels")
	end
	if settings and module == settingsFrom then return settings end
	local t = nil
	if module and module:IsA("ModuleScript") then
		local ok, got = pcall(require, module)
		if ok and type(got) == "table" then t = got end
	end
	settings = fill(t)
	settingsFrom = module
	return settings
end

-- XP to go from `level` to the next (math.huge at the top).
function WeaponXP.Need(level)
	local s = WeaponXP.Settings()
	level = math.floor(tonumber(level) or 1)
	if level >= s.maxLevel then return math.huge end
	return s.first + s.step * (math.max(level, 1) - 1)
end

-- XP from nothing to reach `level`.
function WeaponXP.TotalFor(level)
	local s = WeaponXP.Settings()
	level = math.min(math.floor(tonumber(level) or 1), s.maxLevel)
	local n = math.max(level - 1, 0)
	return n * s.first + s.step * n * (n - 1) / 2
end

-- level, XP into it, XP the next one takes (math.huge at the top).
function WeaponXP.Level(xp)
	local s = WeaponXP.Settings()
	xp = math.max(tonumber(xp) or 0, 0)
	local level = 1
	while level < s.maxLevel do
		local need = WeaponXP.Need(level)
		if xp < need then return level, xp, need end
		xp = xp - need
		level = level + 1
	end
	return s.maxLevel, xp, math.huge
end

-- XP a kill gives (before sv_weapon_xp_scale).
function WeaponXP.KillXP(headshot)
	local s = WeaponXP.Settings()
	return s.kill + (headshot and s.headshot or 0)
end

local function key(kind, name)
	if kind == "camo" then return "camo:" .. tostring(name) end
	return tostring(name)
end

-- A gun's own list, by its name as written or in any case.
local function ownList(gun)
	local u = WeaponXP.Settings().unlocks
	if type(gun) ~= "string" then return nil end
	if type(u[gun]) == "table" then return u[gun] end
	local lower = string.lower(gun)
	for k, v in pairs(u) do
		if type(k) == "string" and k ~= "*" and string.lower(k) == lower and type(v) == "table" then return v end
	end
	return nil
end

local function levelIn(list, want)
	if type(list) ~= "table" then return nil end
	local best = nil
	for level, names in pairs(list) do
		local l = tonumber(level)
		if l and type(names) == "table" then
			for _, n in ipairs(names) do
				if n == want and (best == nil or l < best) then best = l end
			end
		end
	end
	return best
end

-- The level `gun` unlocks the attachment (kind "attachment") or camo (kind
-- "camo") `name` at: 1 is from the start; nil is never.
function WeaponXP.UnlockLevel(gun, kind, name)
	local want = key(kind, name)
	local own = levelIn(ownList(gun), want)
	if own then return math.max(own, 1) end
	local every = levelIn(WeaponXP.Settings().unlocks["*"], want)
	if every then return math.max(every, 1) end
	if WeaponXP.Settings().unlisted == "locked" then return nil end
	return 1
end

-- Whether a gun at `level` has it, and the level it needs (nil: never).
function WeaponXP.IsUnlocked(gun, kind, name, level)
	local need = WeaponXP.UnlockLevel(gun, kind, name)
	if not need then return false, nil end
	return (tonumber(level) or 1) >= need, need
end

-- What `gun` unlocks at exactly `level`: { { kind = "attachment" | "camo", name } }.
function WeaponXP.UnlocksAt(gun, level)
	local out, seen = {}, {}
	local function from(list, isOwn)
		local names = type(list) == "table" and (list[level] or list[tostring(level)]) or nil
		for _, n in ipairs(type(names) == "table" and names or {}) do
			if type(n) == "string" and not seen[n] then
				local kind, name = "attachment", n
				if string.sub(n, 1, 5) == "camo:" then kind, name = "camo", string.sub(n, 6) end
				-- The every-gun entry, unless the gun's own puts it elsewhere.
				if isOwn or levelIn(ownList(gun), n) == nil then
					seen[n] = true
					table.insert(out, { kind = kind, name = name })
				end
			end
		end
	end
	from(ownList(gun), true)
	from(WeaponXP.Settings().unlocks["*"], false)
	return out
end

-- The next thing `gun` unlocks after `level`: its level and what, or nil.
function WeaponXP.NextUnlock(gun, level)
	local s = WeaponXP.Settings()
	for l = math.floor(tonumber(level) or 1) + 1, s.maxLevel do
		local got = WeaponXP.UnlocksAt(gun, l)
		if #got > 0 then return l, got end
	end
	return nil
end

return WeaponXP
