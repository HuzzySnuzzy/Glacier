-- How often a body's pose is worked out, and streams kept to a rate
-- (GlacierModules/BodyDetail). Run: lua5.1 tools/test_bodydetail.lua .
local root = arg[1] or "."
local D = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/BodyDetail.luau"))()
local bad, n = 0, 0
local function check(ok, what)
	n = n + 1
	if not ok then bad = bad + 1 print("FAIL: " .. what) end
end

-- A 70 degree view, 16 by 9.
local high = math.tan(math.rad(35))
local wide = high * 16 / 9
local function sees(x, y, ahead) return D.OnScreen(x, y, ahead, wide, high) end
check(sees(0, 0, 50), "straight ahead")
check(sees(50 * wide, 0, 50), "at the very edge")
check(sees(50 * wide + 7, 0, 50), "its arm still in at the edge")
check(not sees(140, 0, 50), "well off to the side")
check(not sees(0, 90, 50), "well above")
check(not sees(0, 0, -20), "behind you")
check(sees(0, 0, -3) and sees(3, -2, 1), "right on top of you, whichever way you look")
-- Nothing with any part of it on the screen is ever called off it: points of a
-- body (up to its reach from the middle) against the bare view.
math.randomseed(7)
for _ = 1, 20000 do
	local x, y, z = math.random() * 300 - 150, math.random() * 120 - 60, math.random() * 300 - 100
	local on = sees(x, y, z)
	for _ = 1, 4 do
		local dx, dy, dz = math.random() - 0.5, math.random() - 0.5, math.random() - 0.5
		local l = math.sqrt(dx * dx + dy * dy + dz * dz)
		local px, py, pz = x + dx / l * D.ROOM, y + dy / l * D.ROOM, z + dz / l * D.ROOM
		if pz > 0.1 and math.abs(px) <= pz * wide and math.abs(py) <= pz * high and not on then
			check(false, ("a body at %.1f %.1f %.1f with a part in view"):format(x, y, z))
		end
	end
end
n = n + 1

-- Every frame while seen, ten a second when not.
local function goes(seconds, fps, seen, far)
	local owed, count, total, gap, longest = {}, 0, 0, 0, 0
	for _ = 1, seconds * fps do
		local due, since = D.Due(owed, 1 / fps, seen, far)
		gap = gap + 1 / fps
		if due then count, total, longest, gap = count + 1, total + since, math.max(longest, gap), 0 end
	end
	return count, total, longest
end
check(goes(10, 60, true, 40) == 600, "every frame in view")
local count, total, longest = goes(10, 60, false, 10)
check(count >= 75 and count <= 125, "about ten a second out of it (" .. count .. ")")
check(total > 9.8 and total <= 10.001, "no time lost between them (" .. total .. ")")
check(longest < 0.2, "never so long that a held pose is let go (" .. longest .. ")")
count = goes(10, 60, true, 400)
check(count >= 200 and count <= 400, "thirty or so far off (" .. count .. ")")
count, total, longest = goes(10, 20, false, 10)
check(longest < 0.2, "nor on a slow screen (" .. longest .. ")")
-- Back on the screen: the very next frame, with all the time it was off.
local owed = {}
D.Due(owed, 1 / 60, false, 10)
D.Due(owed, 1 / 60, false, 10)
local due, since = D.Due(owed, 1 / 60, true, 10)
check(due and since > 2.9 / 60, "at once when it comes into view")
-- A crowd's do not all fall on one frame.
local crowd, most, frames = {}, 0, {}
for i = 1, 24 do crowd[i] = {} end
for f = 1, 600 do
	local c = 0
	for i = 1, 24 do if D.Due(crowd[i], 1 / 60, false, 10) then c = c + 1 end end
	if f > 300 then most = math.max(most, c) end
end
check(most < 20, "a crowd's are spread out (" .. most .. " of 24 in one frame at most)")

-- Streams.
local function sent(fps, rate, seconds, jitter)
	local pace, count, t = {}, 0, 100
	for _ = 1, fps * seconds do
		t = t + 1 / fps * (1 + (math.random() - 0.5) * (jitter or 0))
		if D.Pace(pace, t, rate) then count = count + 1 end
	end
	return count / seconds
end
check(math.abs(sent(60, 60, 20) - 60) < 0.6, "60 frames a second still send 60 (" .. sent(60, 60, 20) .. ")")
check(sent(60, 60, 20, 0.6) > 55, "uneven ones too (" .. sent(60, 60, 20, 0.6) .. ")")
check(math.abs(sent(240, 60, 20) - 60) < 1.5, "240 send no more (" .. sent(240, 60, 20) .. ")")
check(math.abs(sent(30, 60, 20) - 30) < 0.1, "30 send what they have")
check(math.abs(sent(60, 30, 20, 0.6) - 30) < 1.5, "and 30 are passed on (" .. sent(60, 30, 20, 0.6) .. ")")
-- After a gap it makes up for one, not for all it missed.
local pace, c = {}, 0
D.Pace(pace, 0, 30)
for i = 0, 5 do if D.Pace(pace, 50 + i / 240, 30) then c = c + 1 end end
check(c <= 3, "no burst after a silence (" .. c .. ")")

print(("body detail: %d checks, %d failed"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
