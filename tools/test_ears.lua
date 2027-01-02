-- tools/test_ears.lua: ears that move (GlacierModules/Ears, the real one), outside Roblox:
-- which accessories are ears, where they are held, and how they go: at rest, at a run, as
-- it stops, lands and turns, and by themselves. Run by tools/check_place.py; prints FAIL:.
--
--   lua5.1 tools/test_ears.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
local T = assert(loadfile(root .. "/tools/test_r15skin.lua"))(root, "dump")
local vec = T.vec
local E = dofile(root .. "/src/ReplicatedStorage/GlacierModules/Ears.luau")

-- WHICH
for _, name in ipairs({ "Ears", "CatEars", "Black Cat Ears", "catears", "FoxEars_v2", "Fluffy Bunny Ears (White)", "wolf-ears", "Kitty Ear", "ELF EARS", "Accessory (BearEars)", "Ears of the Gears" }) do
	check(E.Called(name), name .. " are ears")
end
for _, name in ipairs({ "Earrings", "Ear Ring", "Ear Piercing", "Earmuffs", "Ear Muffs", "Ears Chain", "Teddy Bears", "Steampunk Gears", "New Years Hat", "Tears", "Pearl Crown", "Early Bird", "Bearserk", "Heart", "Accessory", "", "Earbuds", "Beard" }) do
	check(not E.Called(name), name .. " are not")
end
check(not E.Called(nil), "nor the nameless")
check(E.Much("Cat Ears", "Hat") == 1 and E.Much("Cat Ears Beanie", "Hat") < 0.5 and E.Much("Black CatEarHoodie", "Hat") < 0.5 and E.Much("Cat Ears", "Hair") < 0.5, "a hat or hair with ears moves less")
check(E.Much("Shatter Ears", "Hat") == 1 and E.Much(nil, "Hat") == 1, "...only a whole word counts")

-- WHERE THEY ARE HELD
local HEAD = vec(1.2, 1.2, 1.2)
local at = E.Root("Head", HEAD, CFrame.new(vec(0, 0.9, 0)), vec(1.4, 0.8, 0.3))
check((at - vec(0, 0.6, 0)).Magnitude < 1e-6, "standing ears by their foot, on the crown")
at = E.Root("Head", HEAD, CFrame.new(vec(0, 1.3, 0)), vec(1.4, 0.8, 0.3))
check((at - vec(0, 0.9, 0)).Magnitude < 1e-6, "...or by their lowest, if they start over it")
at = E.Root("Head", HEAD, CFrame.new(vec(0, 0, 0)) * CFrame.Angles(0, math.rad(90), 0), vec(0.3, 1, 1.8))
check((at - vec(0, 0.5, 0)).Magnitude < 1e-6, "hanging ones by their top, whichever way their mesh lies: " .. tostring(at.Y))

-- HOW THEY GO. Ears on a head that is carried about; how far back and to the side, in degrees.
local UP = vec(0, 1, 0)
local function wearer(hang, seed)
	local w = { x = 0, y = 4.5, z = 0, yaw = 0, pitch = 0, vz = 0, vy = 0, vx = 0 }
	w.e = E.New(vec(0, 0.6, 0), vec(0, hang and 0.1 or 0.95, 0), seed or 0.3)
	function w.head() return CFrame.new(vec(w.x, w.y, w.z)) * CFrame.Angles(0, w.yaw, 0) * CFrame.Angles(w.pitch, 0, 0) end
	function w.run(seconds, each, fps)
		local dt = 1 / (fps or 60)
		for _ = 1, math.floor(seconds / dt + 0.5) do
			w.x, w.y, w.z = w.x + w.vx * dt, w.y + w.vy * dt, w.z + w.vz * dt
			E.Step(w.e, dt, w.head())
			local turn = E.Turn(w.e, 1)
			w.turn = turn
			-- (The tip, over the root: where it has gone.)
			local tip = turn * vec(0, hang and -0.4 or 1.6, 0) - w.e.root
			w.back = math.deg(math.atan2(tip.Z, math.abs(tip.Y)))
			w.side = math.deg(math.atan2(tip.X, math.abs(tip.Y)))
			if each then each(w) end
		end
	end
	-- (Nothing by themselves, for what the head alone does.)
	function w.quiet() w.e.flick, w.e.prick, w.e.pricked = math.huge, math.huge, 0 return w end
	return w
end
local w = wearer().quiet()
w.run(3)
check(math.abs(w.back) < 2 and math.abs(w.side) < 0.5, ("standing, up: %.1f %.1f"):format(w.back, w.side))
check((w.turn * w.e.root - w.e.root).Magnitude < 1e-6, "turned about where they are held")
-- At a run: back, with the steps. (Forward is -Z.)
w.vz = -20
local most = 0
w.run(0.4, function() most = math.max(most, w.back) end)
check(most > 10 and most <= 19.1, ("setting off, left behind: %.0f"):format(most))
w.run(1)
local lo, hi, sum, count = 99, -99, 0, 0
w.run(2, function() lo, hi, sum, count = math.min(lo, w.back), math.max(hi, w.back), sum + w.back, count + 1 end)
check(sum / count > 9 and sum / count < 15 and hi - lo > 2 and hi - lo < 8, ("at a run they lie back and bounce: %.0f, %.0f to %.0f"):format(sum / count, lo, hi))
w.vz = 0
local fore = 99
w.run(0.5, function() fore = math.min(fore, w.back) end)
check(fore < -3 and fore >= -7.1, ("stopping, thrown forward: %.0f"):format(fore))
w.run(1.5)
check(math.abs(w.back) < 2, "and up again")
-- Sideways: they lean the other way.
w.vx = 16
local lean = 0
w.run(0.3, function() if math.abs(w.side) > math.abs(lean) then lean = w.side end end)
check(lean < -4 and lean > -14.1, ("off to the right, they lean left: %.0f"):format(lean))
w.vx = 0
w.run(2)
-- A fall and a landing.
w.vy = -40
w.run(0.5)
check(w.back < -2, ("falling, forward: %.0f"):format(w.back))
w.vy, most = 0, 0
w.run(0.5, function() most = math.max(most, w.back) end)
check(most > 5, ("landing, dropped back: %.0f"):format(most))
w.run(2)
-- Turning the head.
local yawed = 0
w.run(0.3, function() w.yaw = w.yaw + 8 / 60 local look = w.turn.LookVector yawed = math.max(yawed, math.deg(math.atan2(look.X, -look.Z))) end)
check(yawed > 4 and yawed <= 14, ("round to the left, they come after it: %.0f"):format(yawed))
w.run(2)
check(math.abs(w.back) < 2 and math.abs(w.side) < 0.5, "at rest at the end of it")

-- STIFF: a knock is gone in a third of a second, and swings back by less than a sixth.
w = wearer().quiet()
w.run(1)
w.e.vs = math.rad(250)
local far, over, late = 0, 0, 0
local t = 0
w.run(1, function() t = t + 1 / 60 far, over = math.max(far, w.side), math.min(over, w.side) if t > 0.33 then late = math.max(late, math.abs(w.side)) end end)
local way = math.max(far, -over)
check(math.min(far, -over) < way / 6 and late < way / 25, ("a knock of %.1f: back past by %.1f, %.2f left"):format(way, math.min(far, -over), late))

-- BY THEMSELVES: a flick now and then (never a fidget), quick, and gone again.
for seed = 0, 9 do
	w = wearer(false, seed / 10 + 0.01)
	local flicks, up, before, still, peak = 0, false, 0, 0, 0
	w.run(180, function()
		local out = math.abs(w.side)
		peak = math.max(peak, out)
		if out > 4 and not up then flicks, up = flicks + 1, true elseif out < 1 then up = false still = still + 1 end
	end)
	check(flicks >= 5 and flicks <= 18, ("flicks in three minutes: %d (%d)"):format(flicks, seed))
	check(still > 180 * 60 * 0.9, ("still for the most part: %.0f%%"):format(still / 108))
	check(peak > 5 and peak < 14.1, ("a flick is seen: %.0f"):format(peak))
end
local a, b = wearer(false, 0.1), wearer(false, 0.7)
local same = 0
for _ = 1, 600 do a.run(1 / 60) b.run(1 / 60) if math.abs(a.side) > 3 and math.abs(b.side) > 3 then same = same + 1 end end
check(same < 40, "two people's do not flick as one: " .. same)

-- THOSE THAT HANG turn the same way as seen: their tips go back at a run.
w = wearer(true).quiet()
w.vz = -20
w.run(2)
check(w.back > 6, ("hanging ears trail too: %.0f"):format(w.back))

-- AS LITTLE OR AS MUCH AS ASKED, whatever is asked.
w = wearer().quiet()
w.vz = -20
w.run(2)
local function far(much) local _, angle = E.Turn(w.e, much):ToAxisAngle() return math.deg(math.abs(angle)) end
check(far(0) < 1e-6 and far(0.5) < far(1) * 0.6 and far(2) > far(1) * 1.5 and far(50) < 60, "how much")

-- ANY FRAME RATE, and a slow one, a stop, a jump across the map.
for _, fps in ipairs({ 15, 30, 60, 144, 240 }) do
	w = wearer().quiet()
	w.vz = -20
	w.run(1.5, nil, fps)
	sum, count = 0, 0
	w.run(2, function() sum, count = sum + w.back, count + 1 end, fps)
	check(sum / count > 9 and sum / count < 20, ("at %d a second they lie back %.0f"):format(fps, sum / count))
	w.vz = 0
	w.run(2.5, nil, fps)
	check(math.abs(w.back) < 2.5, ("...and come to rest: %.1f"):format(w.back))
end
w = wearer().quiet()
w.run(1)
w.z = w.z - 500
w.run(1 / 60)
w.run(0.5, function() check(math.abs(w.back) < 2.5, "put somewhere else: not thrown about") end)
E.Step(w.e, 0, w.head())
E.Still(w.e)
check(far(1) >= 0 and E.Turn(w.e, 1).Position.Magnitude < 1e-6, "at rest is where they were made")

print(("ears: %d checks, %d failed"):format(n, bad))
if bad > 0 then os.exit(1) end
