-- tools/test_hudmotion.lua: the HUD hung in front of the camera (GlacierModules/
-- HudMotion) and its lettering (HudFont), the real modules, outside Roblox. Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_hudmotion.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
local function read(p) local f = assert(io.open(root .. "/" .. p, "rb")) local s = f:read("*a") f:close() return s end
local GM = "src/ReplicatedStorage/GlacierModules/"
function math.clamp(v, a, b) return math.max(a, math.min(b, v)) end
Color3 = { fromRGB = function(r, g, b) return { r, g, b } end, new = function(r, g, b) return { r, g, b } end }
Vector2 = { zero = {}, new = function(x, y) return { X = x, Y = y } end }
local M = assert(loadstring(read(GM .. "HudMotion.luau"), "@HudMotion"))()
local F = assert(loadstring(read(GM .. "HudFont.luau"), "@HudFont"))()

-- THE PANE ---------------------------------------------------------------------------
local HIGH, X, Y = 900, 600, 340           -- a corner, bottom right
local function see(t)
	local s = { yaw = 0, pitch = 0, roll = 0, right = 0, up = 0, ahead = 0 }
	for k, v in pairs(t or {}) do s[k] = v end
	return s
end
local function go(t, seconds, s, dt)
	s, dt = s or M.New(), dt or 1 / 60
	for _ = 1, math.floor(seconds / dt + 0.5) do M.Step(s, dt, see(t)) end
	return s
end
local function corner(s, x, y) local _, _, turn, gx, gy = M.Place(s, x or X, y or Y, HIGH) return gx, gy, turn end

local s = go(nil, 1)
local over, down, turn = M.Place(s, X, Y, HIGH)
check(s.still and over == 0 and down == 0 and turn == 0, "nothing moves: exactly where it was put")

local left, right = corner(go({ yaw = 120 }, 0.6)), corner(go({ yaw = -120 }, 0.6))
check(left > 8 and right < -8, "it hangs back as you look round: right as you turn left, and the other way")
local _, up = corner(go({ pitch = 120 }, 0.6))
local _, dn = corner(go({ pitch = -120 }, 0.6))
check(up > 6 and dn < -6, "down as you look up, up as you look down")
local a, _, lean = corner(go({ right = 16 }, 1), -X, Y)
check(a < 0 and lean < 0 and lean > -1.5, "strafing: it leans, a little")
local _, rise = corner(go({ up = 40 }, 0.3))
local _, fall = corner(go({ up = -60 }, 0.5))
check(rise > 5 and fall < -8, "pressed down as you jump, up as you fall")
local out = corner(go({ ahead = 20 }, 1))
check(out > 1 and corner(go({ ahead = 20 }, 1), -X, Y) < -1, "nearer as you run: outward, on both sides")

-- However hard: never far, and back again.
for _, t in ipairs({ { yaw = 4000 }, { yaw = -4000, pitch = 3000, roll = 2000, right = 250, up = -250, ahead = 250 } }) do
	local h = go(t, 1)
	local gx, gy, r = corner(h)
	check(math.abs(gx) < 60 and math.abs(gy) < 60 and math.abs(r) < 4, ("a corner goes only so far (%d, %d px)"):format(gx, gy))
	go(nil, 1.6, h)
	check(h.still and corner(h) == 0, "and is back, and still, soon after")
end
local swing, h = 0, go({ yaw = 150 }, 0.5)
for _ = 1, 60 do go(nil, 1 / 60, h) swing = math.min(swing, (corner(h))) end
check(swing < -0.3 and swing > -8, "it swings a little past, as a thing on a spring does")

-- The same at any frame rate; and one long frame does no harm.
local slow, fast = corner(go({ yaw = 120 }, 0.5, nil, 1 / 30)), corner(go({ yaw = 120 }, 0.5, nil, 1 / 240))
check(math.abs(slow - fast) < 1.2, ("30 and 240 frames a second (%.1f, %.1f)"):format(slow, fast))
local long = M.Step(M.New(), 3, see({ yaw = 500 }))
check(math.abs((corner(long))) < 60 and corner(long) == corner(long), "a frame of three seconds")

-- Less down the sights, by the setting, none at 0.
local function by(aim, much) local t = see({ yaw = 120, aim = aim, much = much }) local q = M.New() for _ = 1, 36 do M.Step(q, 1 / 60, t) end return (corner(q)) end
check(by(1) < by(0) * 0.7 and by(1) > 1 and by(0, 2) > by(0, 1) * 1.7 and by(0, 0) == 0, "less down the sights; as much as the setting has it")

-- A shot: at you, and up; a burst builds up only so far.
local shot = M.New()
M.Shove(shot, 0.33, 0)
go(nil, 0.06, shot)
local gx = corner(shot)
check(gx > 2 and shot.z < 0, "a shot jumps at you")
for i = 1, 40 do M.Shove(shot, 0.33, i % 2 * 2 - 1) go(nil, 0.08, shot) end
gx = corner(shot)
check(math.abs(gx) < 30, ("forty of them: %.0f px"):format(gx))

local function burst(k) local q = M.New() for i = 1, 12 do M.Shove(q, 0.33, i % 2 * 2 - 1, k) go(nil, 0.08, q) end return (corner(q)) end
check(math.abs(burst(0.5) - burst(1) / 2) < 0.15 and burst(0) == 0 and burst() == burst(1), "half the strength: half as far, a burst too; none at 0")
game = { GetService = function() return { ReducedMotionEnabled = false } end }
M.setting = function() return 1 end
check(M.Much() == M.STRENGTH and M.STRENGTH == 0.25, "the game's strength, with the player's setting at 1")
M.setting = function() return 2 end
check(M.Much() == 2 * M.STRENGTH, "twice it, at the most")
M.setting = function() return 0 end
check(M.Much() == 0, "none, at 0")

-- In a mount, what is at its spot ends up where the pane has that spot, turned as far.
h = go({ yaw = 150, right = 16, up = 20 }, 0.5)
over, down, turn = M.Place(h, X, Y, HIGH)
local c, d = math.cos(math.rad(turn)), math.sin(math.rad(turn))
local px, py = M.Project(h, X, Y, HIGH)
check(math.abs(over + X * c - Y * d - px) < 0.01 and math.abs(down + X * d + Y * c - py) < 0.01, "the mount puts its spot where the pane has it")

-- THE LETTERING ------------------------------------------------------------------------
local INF = "\226\136\158"
for _, size in ipairs({ "LARGE", "GLOW", "SMALL" }) do
	local set, count = F[size], 0
	for c1, p in pairs(set.at) do
		count = count + 1
		check(p[1] >= 0 and p[2] >= 0 and p[1] + p[3] <= 1024 and p[2] + set.line <= 1024 and p[3] > 2 * set.pad, size .. " " .. c1 .. " is on the sheet")
	end
	check(set.line == set.cap + 2 * set.pad and count >= 17, size .. ": as high as its capitals and what is clear round them")
	for c1 in ("0123456789-+/%"):gmatch(".") do check(set.at[c1], size .. " has " .. c1) end
	check(set.at[INF] and set.at.lethal and set.at.tactical, size .. ": no end, and the two icons")
end
for c1 in ("ABCDEFGHIJKLMNOPQRSTUVWXYZ!&'(),.:?"):gmatch(".") do check(F.SMALL.at[c1], "a small " .. c1) end
local sheet = read("assets/hud/hudfont.png")
check(sheet:byte(19) * 256 + sheet:byte(20) == 1024 and sheet:byte(23) * 256 + sheet:byte(24) == 1024, "the picture is 1024 x 1024")

local letters, starts, wide = F.Lay("AK-47")
check(#letters == 5 and letters[1] == "A" and starts[1] == 0 and wide > 2 and wide < 4, "a gun's name")
local low = F.Lay("ak-47")
check(table.concat(low) == "AK-47", "small letters are written as capitals")
local two, at2 = F.Lay("A B")
check(#two == 2 and at2[2] > F.SMALL.at.A[3] / 44 + 0.1, "a space is room, not a letter")
check(F.Lay("K\195\182ln") == nil and F.Lay("\208\144\208\154") == nil and F.Lay("") ~= nil, "what the sheet has not: nil, for the plain face")
local _, _, eleven = F.Lay("111", true)
local _, _, eights = F.Lay("888", true)
check(math.abs(eleven - eights) < 1e-9, "figures as wide as each other: a count does not shake")
local icon = F.Lay({ "lethal" }, true)
check(icon and icon[1] == "lethal" and F.Lay({ "lethal" }) and F.Lay(INF, true)[1] == INF, "an icon; no end of rounds")
F.SHEET = 0
check(not F.Has(), "not without its sheet")

print(("test_hudmotion: %d checks, %d failed"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
