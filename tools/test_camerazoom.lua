-- The camera's zoom (GlacierModules/CameraZoom), tried without Roblox:
--   lua5.1 tools/test_camerazoom.lua .
local root = arg[1] or "."
local Zoom = dofile(root .. "/src/ReplicatedStorage/GlacierModules/CameraZoom.luau")
local bad, n = 0, 0
local function ok(v, what)
	n = n + 1
	if not v then bad = bad + 1 print("FAIL: " .. what) end
end
local function near(a, b, e) return math.abs(a - b) <= (e or 0.01) end
local function run(z, seconds, fps, limit)
	local third
	for _ = 1, math.floor(seconds * (fps or 60) + 0.5) do third = Zoom.Step(z, 1 / (fps or 60), limit) end
	return third
end

-- Out of your eyes: one notch, over the shoulder; the way there is smooth.
local z = Zoom.New()
ok(not Zoom.Step(z, 1 / 60), "it starts in your eyes")
Zoom.Notch(z, true, 0)
ok(near(z.want, Zoom.NEAR), "a notch out: over the shoulder")
local last, worst = 0, 0
for _ = 1, 60 do
	ok(Zoom.Step(z, 1 / 60), "outside you on the way")
	worst = math.max(worst, math.abs(z.shown - last))
	last = z.shown
end
ok(worst < 0.8, "no jump in it: " .. worst)
ok(near(z.shown, Zoom.NEAR, 0.05), "there in a second")

-- Further with each, and never past the end.
local was = z.want
Zoom.Notch(z, true, 10)
local one = z.want / was
ok(near(one, Zoom.STEP), "a notch is a share")
for i = 1, 60 do Zoom.Notch(z, true, 20 + i) end
ok(near(z.want, Zoom.FAR), "as far as it goes")
Zoom.Step(z, 1 / 60, 20)
ok(near(z.want, 20), "a nearer limit pulls it in")

-- Quick notches pile up.
local a, b = Zoom.New(), Zoom.New()
for i = 1, 4 do Zoom.Notch(a, true, i) Zoom.Notch(b, true, i * 0.05) end
ok(b.want > a.want * 1.3, "a flick goes further")
Zoom.Notch(b, false, 0.25)
ok(b.run == 0, "turning round starts again")
-- The player's own speed, and part of a notch (a pinch).
local c = Zoom.New()
Zoom.To(c, 10)
Zoom.Notch(c, true, 0, 2)
ok(near(c.want, 10 * Zoom.STEP ^ 2), "twice the speed")
Zoom.To(c, 10)
Zoom.Notch(c, true, 5, 1, nil, 0.5)
ok(near(c.want, 10 * Zoom.STEP ^ 0.5), "half a notch")

-- In: it stops at the shoulder, then goes into your eyes, and ends exactly there.
z = Zoom.New()
Zoom.To(z, 5)
run(z, 2)
Zoom.Notch(z, false, 0)
Zoom.Notch(z, false, 1)
ok(z.want == Zoom.NEAR or z.want == 0, "shoulder")
while z.want > 0 do Zoom.Notch(z, false, 2) end
local third, least = true, math.huge
for _ = 1, 120 do
	third = Zoom.Step(z, 1 / 60)
	least = math.min(least, z.shown)
	if not third then break end
end
ok(not third and z.shown == 0, "first person at the end of it")
ok(least >= 0, "never in front of your eyes")

-- The button: a stop at a time, and round.
z = Zoom.New()
local seen = {}
for _ = 1, 4 do Zoom.Next(z) seen[#seen + 1] = z.want end
ok(seen[1] == 7 and seen[2] == 16 and seen[3] == 32 and seen[4] == 0, "stops")
z = Zoom.New()
Zoom.Next(z, 10) Zoom.Next(z, 10)
ok(z.want == 0, "no stop past the limit")
Zoom.To(z, 25)
Zoom.To(z, 0)
ok(z.last == 25, "it remembers how far out you were")

-- The same at any frame rate, and after a hitch.
local f30, f240 = Zoom.New(), Zoom.New()
Zoom.To(f30, 30) Zoom.To(f240, 30)
run(f30, 0.3, 30) run(f240, 0.3, 240)
ok(near(f30.shown, f240.shown, 0.6), ("30 and 240 frames a second: %.2f %.2f"):format(f30.shown, f240.shown))
Zoom.Step(f30, 5)
ok(f30.shown > 0 and f30.shown < 60 and f30.shown == f30.shown, "a hitch does it no harm")

-- WHERE IT IS: at the engine's own distance, the engine's own place.
z = Zoom.New()
z.shown = Zoom.REST
local x, y, back = Zoom.Offset(z)
ok(near(x, 2) and near(y, 0) and near(back, 10), "as third person was")
z.shown = 0
x, y, back = Zoom.Offset(z)
ok(x == 0 and y == 0 and back == 0, "in your eyes")
z.shown = 40
x, y, back = Zoom.Offset(z)
ok(x == 0 and y > 4 and back == 40, "far out: behind and above")
local px = nil
for d = 0, 60, 0.25 do
	z.shown = d
	x = Zoom.Offset(z)
	ok(px == nil or math.abs(x - px) < 0.2, "no step sideways at " .. d)
	px = x
end

-- The view opens going out, closes going in, settles at nothing.
z = Zoom.New()
Zoom.To(z, 40)
local most, least2 = 0, 0
for _ = 1, 240 do Zoom.Step(z, 1 / 60) most = math.max(most, Zoom.Push(z)) end
ok(most > 1 and most <= 7, "opens: " .. most)
ok(Zoom.Push(z) == 0, "settles")
Zoom.To(z, 0)
for _ = 1, 240 do Zoom.Step(z, 1 / 60) least2 = math.min(least2, Zoom.Push(z)) end
ok(least2 < -1 and least2 >= -7 and Zoom.Push(z) == 0, "closes: " .. least2)

-- A CONTROLLER'S STICK PRESSED IN: Roblox's levels, in Roblox's order, from anywhere.
z = Zoom.New()
local seen = {}
for i = 1, 6 do Zoom.Cycle(z) seen[i] = z.want end
ok(table.concat(seen, " ") == "20 10 0 20 10 0", "round Roblox's levels: " .. table.concat(seen, " "))
Zoom.To(z, 60, 60) Zoom.Cycle(z, 60) ok(z.want == 10, "from far out on the wheel, in")
Zoom.To(z, 12) Zoom.Cycle(z) ok(z.want == 0, "from about half way, into your eyes")
Zoom.To(z, 4) Zoom.Cycle(z) ok(z.want == 20, "from the shoulder, out")
Zoom.To(z, 0) Zoom.Cycle(z, 14) ok(z.want == 14, "no further than the mode lets it")

-- LOOSE: which way you are turned under it.
do
	local function wrap(a) return (a + 180) % 360 - 180 end
	local f, t = {}, 0
	local function go(seconds, c)
		local x, y
		for _ = 1, math.floor(seconds * 60 + 0.5) do t = t + 1 / 60 c.now = t x, y = Zoom.Facing(f, 1 / 60, c) end
		return x, y
	end
	local x, y = go(0.1, { loose = false, eyes = true, camX = 30, camY = -10 })
	ok(x == nil and y == nil, "in your eyes: as it looks")
	x, y = go(1 / 60, { loose = true, camX = 30, camY = -20 })
	ok(near(x, 30) and y < 0 and y > -20, "comes loose: turned as you were")
	x, y = go(1, { loose = true, camX = 130, camY = -40 })
	ok(near(x, 30) and near(y, 0, 0.1), "the camera goes round, you stay, your head level: " .. x .. " " .. y)
	x = go(1, { loose = true, camX = 130, camY = -40, way = 170 })
	ok(near(x, 170, 0.1), "you walk: turned the way you go")
	x = go(1 / 60, { loose = true, camX = 130, camY = 0, way = -170 })
	ok(x > 170 and x < 190, "the short way round: " .. x)
	x = go(1, { loose = true, camX = 130, camY = 0, way = -170 })
	ok(near(wrap(x + 170), 0, 0.1), "and there: " .. x)
	x, y = go(0.3, { loose = true, camX = 0, camY = 0, way = -170, acting = true, aimX = 90, aimY = -35 })
	ok(math.abs(wrap(x - 90)) < 1 and near(y, -35, 1), "acting: to what you do it to, whichever way you walk: " .. x .. " " .. y)
	x = go(0.3, { loose = true, camX = 0, camY = 0, way = -170, aimX = 90, aimY = 0 })
	ok(math.abs(wrap(x - 90)) < 1, "and a moment more")
	x = go(1, { loose = true, camX = 0, camY = 0, way = -170, aimX = 90, aimY = 0 })
	ok(math.abs(wrap(x + 170)) < 1, "then the way you walk again")
	-- THE WAY YOU GO: your speed, with a little of the keys in it.
	local function way(...) local d, r = Zoom.Way(...) return d and wrap(d), r end
	ok(way(0, 0, 0, 0) == nil and way(0, -2, 0, 0) == nil, "still, or creeping: no way")
	ok(near(way(0, 0, 0, -1), 0) and near(way(0, 0, 1, 0), -90) and near(way(0, 0, -0.2, 0), 90), "setting off, or at a wall: the keys'")
	ok(near(way(0, -30, 0, 0), 0) and near(way(30, 0, 0, 0), -90), "no key: where you are going")
	local d = way(0, -60, 1, 0)
	ok(d < -5 and d > -20, "fast one way, pressing another: nearly all the first: " .. d)
	ok(near(math.abs(way(0, -10, 0, 1)), 180) and near(way(0, -14, 0, 1), 0), "a skid: turned about once it is slow enough")
	ok(way(0, -12, 0, 1) == nil, "neither: as you were")
	local _, slow = way(0, -5, 0, 0) local _, fast = way(0, -30, 0, 0) local _, key = way(0, -5, 0, -1)
	ok(slow > 0 and slow < fast / 3 and key == fast, "gently at a crawl, briskly at a run or with a key")
	ok(way(0 / 0, 0, 0, 0) == nil, "nonsense is no way")
	f = {}
	go(0.1, { loose = true, camX = 0, camY = 0 })
	local a = go(0.05, { loose = true, camX = 0, camY = 0, way = 90, rate = 4 })
	f = {}
	go(0.1, { loose = true, camX = 0, camY = 0 })
	local b = go(0.05, { loose = true, camX = 0, camY = 0, way = 90, rate = 24 })
	ok(a > 5 and b > a * 2, "as briskly as that says")
	-- Locked: round to the camera, then its own.
	x = go(2 / 60, { loose = false, camX = 20, camY = -30 })
	ok(x and math.abs(wrap(x - 20)) < 170, "locked: on the way round")
	x, y = go(0.6, { loose = false, camX = 20, camY = -30 })
	ok(x == nil and y == nil, "and there it is the camera's")
	go(0.5, { loose = true, camX = 0, camY = 0, way = 90 })
	x = go(1 / 60, { loose = false, eyes = true, camX = 0, camY = 0 })
	ok(x == nil, "into your eyes: at once")
	-- Over the shoulder locked, right behind loose.
	local s = Zoom.New()
	Zoom.To(s, 8) run(s, 2)
	local side = Zoom.Offset(s)
	ok(side > 1.5, "locked, over the shoulder")
	for _ = 1, 90 do Zoom.Loosen(s, 1 / 60, true) end
	ok(Zoom.Offset(s) == 0, "loose, behind you")
	for _ = 1, 90 do Zoom.Loosen(s, 1 / 60, false) end
	ok(near(Zoom.Offset(s), side), "and back")
end

-- Nonsense from settings.
z = Zoom.New()
Zoom.Notch(z, true, 0, "x", "y")
Zoom.Step(z, 0 / 0 == 0 / 0 and 0 or 0.016, 0 / 0)
ok(z.shown == z.shown and z.want >= Zoom.NEAR, "nonsense is as if nothing was said")

if bad == 0 then print("test_camerazoom: " .. n .. " ok") else os.exit(1) end
