-- tools/test_tails.lua: tails that sway (GlacierModules/Tails, the real one), outside
-- Roblox: which accessories are tails, where each is held, and how it swings as the body
-- runs, stops, turns, falls and stands -- at any frame rate, never into the body, never
-- flying off. Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_tails.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
local T = assert(loadfile(root .. "/tools/test_r15skin.lua"))(root, "dump")
local vec, Y = T.vec, T.Y
local M = dofile(root .. "/src/ReplicatedStorage/GlacierModules/Tails.luau")

-- WHICH ONES
for _, name in ipairs({ "Tail", "Fox Tail", "FluffyFoxTail", "WOLF TAIL (White)", "Accessory (cat_tail)", "Nine Tails", "Dragon's tail", "Tailed Demon Wings" }) do
	check(M.Called(name), name .. " is a tail")
end
for _, name in ipairs({ "Ponytail", "Long Pony Tail", "Pigtails", "Cocktail Dress Bow", "Detailed Backpack", "Retail Bag", "Tailor's Kit", "Black Tailcoat", "Wings", "", "Backpack" }) do
	check(not M.Called(name), name .. " is not")
end
check(not M.Called(nil), "nameless is not")
check(M.Called("Fox Tail with detail"), "a detailed tail is a tail")
check(M.Spot("Waist") == "hip" and M.Spot("Back") == "back", "the hip and the back")
for _, t in ipairs({ "Hat", "Hair", "Neck", "Front", "Shoulder", "Jacket" }) do check(M.Spot(t, { "BodyBackAttachment" }) == nil, t .. " is neither") end
check(M.Spot("Unknown", { "WaistBackAttachment" }) == "hip" and M.Spot("Unknown", { "BodyBackAttachment" }) == "back", "put on by hand: by what it hangs from")
check(M.Spot("Unknown", { "HatAttachment" }) == nil and M.Spot(nil, {}) == nil, "or not at all")

-- WHERE IT IS HELD: a hanging tail at its top, one that stands at its foot, one worn on
-- the back all the same at the hips.
local torso = vec(2, 2, 1)
local at = M.Root("Torso", torso, CFrame.new(vec(0, -1.8, 1)), vec(0.6, 2.2, 1))
check(math.abs(at.X) < 0.01 and math.abs(at.Y + 0.8) < 0.11 and math.abs(at.Z - 0.5) < 0.01, "hanging: held at the small of the back " .. tostring(at))
at = M.Root("Torso", torso, CFrame.new(vec(0, 0.6, 1.4)), vec(0.6, 2.4, 1.6))
check(at.Y < -0.5 and at.Z < 0.7, "standing up: at its foot " .. tostring(at))
at = M.Root("UpperTorso", vec(2, 1.6, 1), CFrame.new(vec(0, -0.9, 1.2)), vec(0.8, 1.4, 1.2))
check(math.abs(at.Y + 1) < 0.01, "on an R15 back: down at the hips " .. tostring(at))
at = M.Root("LowerTorso", vec(2, 0.4, 1), CFrame.new(vec(0, 0.4, 1.5)) * T.rot(T.X, 40), vec(0.5, 0.5, 2.4))
check(at.Z > 0.4 and at.Z < 1.1, "sticking out: where it is nearest " .. tostring(at))

-- HOW IT SWINGS
local HANG, STAND, OUT = vec(0, -0.9, 0.35), vec(0, 0.9, 0.5), vec(0, 0.1, 1)
local function angle(tail)
	local _, a = M.Turn(tail, 1):ToAxisAngle()
	return math.deg(a)
end
-- The end of it from its root, in the body's own space.
local function tip(tail) return M.Turn(tail, 1).Rotation * tail.way end
local function world(at, yaw) return CFrame.new(at) * CFrame.Angles(0, yaw or 0, 0) end
local HIP = vec(0, -0.8, 0.5)
local function new(way, seed) return M.New(HIP, HIP + way, seed or 0) end
-- Runs `f(t)` (the body's CFrame) for `seconds`; `see(tail, t)` each frame.
-- (Standing in for much: the sums take steps of their own, whatever the frame rate.)
local function go(tail, seconds, fps, f, see)
	for i = 1, math.floor(seconds * fps) do
		M.Step(tail, 1 / fps, f(i / fps))
		if see then see(tail, i / fps) end
	end
	return tail
end

for _, fps in ipairs({ 24, 60, 144 }) do
	local at = (" at %d frames a second"):format(fps)
	for name, way in pairs({ hanging = HANG, standing = STAND, ["straight out"] = OUT }) do
		-- Standing: it wags, a little, and to both sides.
		local least, most, far = 9, -9, 0
		go(new(way), 7, fps, function() return world(vec(5, 3, -8), 0.6) end, function(t)
			local x = tip(t).X
			least, most, far = math.min(least, x), math.max(most, x), math.max(far, angle(t))
		end)
		check(most > 0.05 and least < -0.05 and far < 14, ("%s wags standing%s: %.2f to %.2f, %.0f degrees"):format(name, at, least, most, far))
		-- Whatever the body does, it stays on its rod, out of the body and whole.
		local worst, into = 0, 9
		math.randomseed(11)
		local pos, vel, yaw = vec(0, 0, 0), vec(0, 0, 0), 0
		go(new(way), 8, fps, function()
			if math.random() < 6 / fps then vel = vec(math.random(-40, 40), math.random(-60, 40), math.random(-40, 40)) end
			if math.random() < 4 / fps then yaw = yaw + math.random() * 6 - 3 end
			if math.random() < 0.3 / fps then pos = pos + vec(300, 0, 0) end
			pos = pos + vel * (1 / fps)
			return world(pos, yaw)
		end, function(t)
			local d = tip(t)
			check(d.X == d.X and math.abs(d.Magnitude - 1) < 1e-3, "whole" .. at)
			worst, into = math.max(worst, angle(t)), math.min(into, d.Z - t.way.Z)
		end)
		check(worst <= 61, ("%s never past %.0f degrees%s"):format(name, worst, at))
		check(into > -0.76, name .. " never round into the body" .. at)
	end
	-- Running it trails, the faster the further; stopped, it swings on and settles.
	local function trails(speed)
		local t = go(new(HANG), 4, fps, function(s) return world(vec(0, 0, -speed * s)) end)
		return tip(t).Z - t.way.Z, t
	end
	local walk, run = trails(8), trails(22)
	local _, t = trails(22)
	check(walk > 0.08 and run > walk + 0.1 and run < 0.65, ("running it trails%s: %.2f, %.2f"):format(at, walk, run))
	local back = 9
	local from = vec(0, 0, -22 * 4)
	go(t, 1, fps, function() return world(from) end, function(x) back = math.min(back, tip(x).Z - x.way.Z) end)
	check(back < -0.03, ("stopped, it swings on past where it hangs%s: %.2f"):format(at, back))
	go(t, 3, fps, function() return world(from) end)
	check(angle(t) < 14, "and settles" .. at)
	-- Turned round, it comes after: to the left, its end is still to the right.
	t = go(new(OUT), 2, fps, function() return world(vec(0, 0, 0)) end)
	local late = 0
	go(t, 0.5, fps, function(s) return world(vec(0, 0, 0), s * 5) end, function(x) late = math.min(late, tip(x).X) end)
	check(late < -0.3, ("turning left it comes late%s: %.2f"):format(at, late))
	-- Falling, it lifts.
	t = go(new(OUT), 1.5, fps, function(s) return world(vec(0, -40 * s, 0)) end)
	check(tip(t).Y > t.way.Y + 0.2, "falling it lifts" .. at)
	-- Put somewhere else: as it was, no swing across the map.
	t = go(new(HANG), 1, fps, function() return world(vec(0, 0, 0)) end)
	go(t, 0.1, fps, function() return world(vec(500, 0, 0)) end)
	check(angle(t) < 12, "put somewhere else it does not fly" .. at)
end
-- The same at any frame rate, near enough.
local function mid(fps)
	local t = go(new(HANG), 3, fps, function(s) return world(vec(0, 0, -16 * s)) end)
	return tip(t).Z
end
check(math.abs(mid(30) - mid(240)) < 0.08, ("frame rates agree: %.3f, %.3f"):format(mid(30), mid(240)))
-- Two of them side by side are not in step.
local a, b = new(HANG, 0.1), new(HANG, 0.6)
local apart = 0
go(a, 3, 60, function() return world(vec(0, 0, 0)) end, function(x)
	M.Step(b, 1 / 60, world(vec(0, 0, 0)))
	apart = math.max(apart, math.abs(tip(x).X - tip(b).X))
end)
check(apart > 0.08, "two of them wag each in its own time")
-- How much: none, half, all; its root stays where it is.
local t = go(new(HANG), 3, 60, function(s) return world(vec(0, 0, -20 * s)) end)
local _, none = M.Turn(t, 0):ToAxisAngle()
local _, half = M.Turn(t, 0.5):ToAxisAngle()
check(none < 1e-3 and math.abs(math.deg(half) * 2 - angle(t)) < 0.1, "as much as is asked for")
check((M.Turn(t, 1) * HIP - HIP).Magnitude < 1e-6, "turned about its root")
M.Still(t)
check(angle(t) < 1e-3, "still again")
M.Step(t, 1 / 60, world(vec(9, 9, 9)))
check(angle(t) < 1e-3, "and begins from there")

print(("tails: %d checks, %d failed"):format(n, bad))
if bad > 0 then os.exit(1) end
