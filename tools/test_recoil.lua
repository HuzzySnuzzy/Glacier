-- tools/test_recoil.lua: a spray past the end of its recoil pattern
-- (ReplicatedStorage.GlacierModules.Recoil), outside Roblox. Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_recoil.lua <repo root>

local root = arg[1] or "."
local fails = 0
local function check(cond, what) if not cond then fails = fails + 1 print("FAIL: " .. what) end end

function math.clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
local V = {}
local function vec(x, y) return setmetatable({ X = x, Y = y }, V) end
V.__index = function(t, k) if k == "Magnitude" then return math.sqrt(t.X * t.X + t.Y * t.Y) end end
V.__add = function(a, b) return vec(a.X + b.X, a.Y + b.Y) end
V.__sub = function(a, b) return vec(a.X - b.X, a.Y - b.Y) end
V.__mul = function(a, b) return vec(a.X * b, a.Y * b) end
Vector2 = { new = vec, zero = vec(0, 0) }

-- The module's Luau, as plain Lua: types off, += spelt out.
local f = assert(io.open(root .. "/src/ReplicatedStorage/GlacierModules/Recoil.luau")); local src = f:read("*a"); f:close()
local out, inType = {}, false
for line in (src .. "\n"):gmatch("(.-)\n") do
	line = line:gsub("%-%-.*$", "")
	if line:match("^export type") then inType = not line:match("}%s*$"); line = ""
	elseif inType then inType = not line:match("^}"); line = "" end
	line = line:gsub("^(local shapes): .- = .*$", "%1 = {}")
	line = line:gsub("= if (.-) then (.-) else (.+)$", "= (%1) and (%2) or (%3)")
	line = line:gsub("^(%s*)([%w_%.]+) ([%+%*])= (.+)$", "%1%2 = %2 %3 (%4)")
	line = line:gsub("then ([%w_]+) %*= (.-) end", "then %1 = %1 * (%2) end")
	local head, args = line:match("^(l?o?c?a?l? ?function [%w%.]+)(%b())")
	if head then line = head .. args:gsub(":%s*[%w]+%??", "") end
	table.insert(out, line)
end
local Recoil = assert(loadstring(table.concat(out, "\n"), "Recoil"))()

local function cfg(sustain) return { scale = 1.5, variance = 0, cooldown = 0.25, resetRate = 14, decayExp = 2,
	decayLin = 6, sustain = sustain, accuracyDelay = 0.15 } end
local climber, curved = {}, {}
for i = 1, 12 do climber[i] = vec(math.sin(i - 1) * 0.5, (i - 1) * 0.6) end
for i = 1, 30 do curved[i] = vec(i > 10 and math.sin(i / 4) * 3 or 0, math.min(i - 1, 10) * 0.9) end

local function spray(pattern, rpm, shots, c, aim)
	local s, w = Recoil.newState(), { recoil = { pattern = pattern, scale = 1 }, accuracy = {} }
	local t, seen = 0, {}
	for i = 1, shots do
		Recoil.step(s, t, w, c)
		local before = s.punch
		Recoil.fire(s, t, w, c, i, aim)
		seen[i] = { y = s.punch.Y, x = s.punch.X, kick = s.punch.Y - before.Y, step = (s.punch - before).Magnitude }
		t = t + 60 / rpm
	end
	return seen, s, w, t
end

for name, pattern in pairs({ climber = climber, curved = curved }) do
	for _, rpm in ipairs({ 400, 600, 900, 1500 }) do
		local what = name .. " at " .. rpm
		local n = #pattern
		local old, new = spray(pattern, rpm, 150, cfg(0)), spray(pattern, rpm, 150, cfg(0.9))
		local peak, low, left, right, kicks, biggest = 0, math.huge, 0, 0, 0, 0
		for i = 1, n do
			peak = math.max(peak, new[i].y)
			check(old[i].y == new[i].y and old[i].x == new[i].x, what .. ": the pattern itself changed")
		end
		for i = n + 8, 150 do
			low, left, right = math.min(low, new[i].y), math.min(left, new[i].x), math.max(right, new[i].x)
			if new[i].kick > 0 then kicks = kicks + 1 end
			check(new[i].y <= peak * 1.01, what .. ": climbs past its peak")
		end
		for i = 2, n do biggest = math.max(biggest, (pattern[i] - pattern[i - 1]).Magnitude * 1.5) end
		for i = n + 1, 150 do check(new[i].step <= biggest * 1.45, what .. ": a shot jumps") end
		check(old[150].y < 0.01, what .. ": sank to centre before")
		check(low > peak * 0.6, ("%s: holds its height (%.2f of %.2f)"):format(what, low, peak))
		check(left < 0 and right > 0, what .. ": sways both ways")
		check(kicks > (150 - n - 7) * 0.95, what .. ": every shot still kicks (" .. kicks .. ")")
		if arg[2] then print(what, ("peak %.2f low %.2f sway %.2f..%.2f kick %.2f"):format(peak, low, left, right, new[120].kick)) end
	end
end
-- Let go: it settles, and the next spray starts at the pattern's start.
local _, s, w, t = spray(climber, 600, 150, cfg(0.9))
Recoil.step(s, t + 1.5, w, cfg(0.9))
check(s.punch.Magnitude == 0 and s.index == 0, "settles after a long spray")
-- No recoil stays none.
local none = spray(climber, 600, 40, cfg(0.9), 0)
check(none[40].y == 0 and none[40].x == 0, "no recoil: none past the pattern either")

print(("recoil: %d failures"):format(fails))
