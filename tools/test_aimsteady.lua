-- tools/test_aimsteady.lua: down the sights, the sights stay on what is shot at (the real
-- Player/ViewBob, Player/ViewSway and GlacierModules/HeadBob, and the piece of
-- Player/Visuals that puts the gun in view), outside Roblox: standing, running, strafing,
-- sprinting into it, turning; for a gun brought up by its own Aim animation, by
-- ads.offset and by its sight. And at the hip it swings. Run by tools/check_place.py;
-- prints FAIL: lines.
--
--   lua5.1 tools/test_aimsteady.lua <repo root> [show]

local root = arg[1] or "."
local show = arg[2] == "show"
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
arg = { [1] = root, [2] = "dump" }
local T = assert(loadfile(root .. "/tools/test_r15skin.lua"))(root, "dump")
local vec = T.vec
local MODULES, PLAYER = root .. "/src/ReplicatedStorage/GlacierModules/", root .. "/src/ServerScriptService/Glacier1/Player/"

CFrame.identity = CFrame.new(0, 0, 0)
Vector3.zero = vec(0, 0, 0)
math.clamp = math.clamp or function(x, a, b) return math.max(a, math.min(b, x)) end
local C = getmetatable(CFrame.new())
local own = C.__index
C.__index = function(c, k)
	if k == "ToObjectSpace" then return function(a, b) return a:Inverse() * b end end
	return own(c, k)
end

-- The settings as Config has them.
local Config = {}
for line in io.lines(MODULES .. "Config.luau") do
	local name, v = line:match('^Define%("([%w_]+)",%s*([^,%)]+)')
	if name then
		if v == "true" then Config[name] = true elseif v == "false" then Config[name] = false else Config[name] = tonumber(v) end
	end
end
check(Config.vm_moveRollMax and Config.cl_bob_amount == 1 and Config.vm_sway == true, "the settings were read")

-- What Visuals does with them, as it is written there.
local text = assert(io.open(PLAYER .. "Visuals.luau")):read("*a")
local from = text:find("\tlocal ads = tonumber(State.adsAmount) or 0\n", 1, true)
local to = from and text:find("\tdesired = desired * meleeOffset\n", from, true)
check(from ~= nil and to ~= nil, "found where Visuals places the gun")
local place = assert(loadstring("local State, ViewBob, ViewSway, cam, base, offset, vm, adsPlace = ...\n" .. text:sub(from, to - 1) .. "\nreturn desired"))

local now = 0
local function game_()
	local State = { velocity = Vector3.zero, isGrounded = true, cameraX = 0, cameraY = 0, adsAmount = 0, aimAmount = 0 }
	local HeadBob = dofile(MODULES .. "HeadBob.luau")
	local has = { Config = Config, HeadBob = HeadBob, State = State, Flip = { OnTurn = function() end, Turn = function(x) return x end } }
	local folder = { WaitForChild = function(_, k) return k end }
	local parent = setmetatable({ WaitForChild = folder.WaitForChild }, { __index = function(_, k) return k end })
	local env = setmetatable({
		os = { clock = function() return now end },
		game = { GetService = function() return { WaitForChild = function() return folder end } end },
		script = { Parent = parent },
		require = function(m) return has[m] or error("not here: " .. tostring(m)) end,
	}, { __index = _G })
	local function load_(name)
		-- (What only Luau has, as Lua 5.1 has it.)
		local src = assert(io.open(PLAYER .. name)):read("*a"):gsub("([%w_%.]+)%s*([%+%-%*/])=%s*", "%1 = %1 %2 ")
		return setfenv(assert(loadstring(src, name)), env)()
	end
	return State, load_("ViewBob.luau"), load_("ViewSway.luau")
end

local HOLD = CFrame.new(-0.8, -1.5, 0.25)
local EYE = vec(0, 0, -1)                -- a sight a stud ahead, on the middle of the view
local cam = { CFrame = CFrame.new(3, 7, -2) * CFrame.Angles(0.2, 1, 0) }
local AFTER = CFrame.new(0.1, -0.2, 0.05)

-- o: aimed, right/ahead (studs a second), sprint, turn (degrees a second), how (the gun)
local function go(o)
	local State, Bob, Sway = game_()
	local aimed = o.aimed and 1 or 0
	State.adsAmount, State.aimAmount = aimed, aimed
	local offset, sight = HOLD, EYE
	State.adsSpec = { }
	State.adsAnimated = o.how ~= "sight"
	-- By its sight: it is put there from wherever it is, as adsPlace does.
	local function adsPlace(_, at, amount)
		local there = cam.CFrame * (HOLD * AFTER)
		return at:Lerp(there, amount)
	end
	local rest = o.how == "sight" and aimed == 1 and HOLD * AFTER or HOLD
	local inGun = rest:Inverse() * EYE
	local out = { across = 0, up = 0, over = 0, lo = { X = 9, Y = 9 }, hi = { X = -9, Y = -9 }, back = 0 }
	local vx, vz = 0, 0
	for i = 1, 60 * 5 do
		now = now + 1 / 60
		local r, a = o.right or 0, o.ahead or 0
		if o.weave and i % 60 >= 30 then r = -r end
		vx, vz = vx + (r - vx) * 0.15, vz + (-a - vz) * 0.15
		State.cameraX = State.cameraX + (o.turn or 0) * math.sin(i / 20) / 60
		State.velocity = CFrame.Angles(0, math.rad(State.cameraX), 0) * vec(vx, 0, vz)
		State.isSprinting = o.sprint
		local speed = math.sqrt(vx * vx + vz * vz)
		if o.fire and i % 6 == 0 then Sway.Fire(0) end
		Bob.Update(1 / 60, speed)
		Sway.Update(1 / 60, speed)
		local at = place(State, Bob, Sway, cam, cam.CFrame, offset, {}, adsPlace)
		if i > 20 then
			local seen = cam.CFrame:Inverse() * (at * inGun)
			local x, y = math.deg(math.atan2(seen.X, -seen.Z)), math.deg(math.atan2(seen.Y, -seen.Z))
			out.across, out.up = math.max(out.across, math.abs(x)), math.max(out.up, math.abs(y))
			out.back = math.max(out.back, seen.Z + 1)
			local up = (cam.CFrame.Rotation:Inverse() * at.Rotation * rest.Rotation:Inverse()).UpVector
			out.over = math.max(out.over, math.abs(math.deg(math.atan2(up.X, up.Y))))
			out.lo.X, out.lo.Y = math.min(out.lo.X, seen.X), math.min(out.lo.Y, seen.Y)
			out.hi.X, out.hi.Y = math.max(out.hi.X, seen.X), math.max(out.hi.Y, seen.Y)
		end
	end
	return out
end

local WAYS = { { "standing", {} }, { "running", { ahead = 22.7 } }, { "back", { ahead = -22.7 } }, { "strafing", { right = 20 } },
	{ "side to side", { right = 20, weave = true } }, { "sprinting", { ahead = 29.1, sprint = true } }, { "walking, turning", { ahead = 9, turn = 60 } } }
for _, how in ipairs({ "animation", "sight" }) do
	for _, w in ipairs(WAYS) do
		w[2].aimed, w[2].how = true, how
		local r = go(w[2])
		local what = ("aimed by its %s, %s: %.2f across, %.2f up or down, %.1f over"):format(how, w[1], r.across, r.up, r.over)
		if show then print(what) end
		check(r.across < 0.25 and r.up < 0.25 and r.over < 3.5, what)
	end
	local r = go({ aimed = true, how = how, turn = 300 })
	check(r.across < 0.6 and r.up < 0.3, ("flicked round: %.2f across"):format(r.across))
	r = go({ aimed = true, how = how, fire = true })
	if show then print(("firing: %.2f up, %.2f across, %.3f back"):format(r.up, r.across, r.back)) end
	check(r.up > 0.3 and r.up < 3 and r.across < 0.6 and r.back > 0.02, ("a shot still kicks: %.2f up, %.3f back"):format(r.up, r.back))
end

-- At the hip it is carried and swings, and more the faster you go.
local function swing(o) local r = go(o) return r.hi.X - r.lo.X, r.hi.Y - r.lo.Y end
local sx, sy = swing({})
local wx = swing({ ahead = 9 })
local rx, ry = swing({ ahead = 22.7 })
if show then print(("hip: standing %.3f %.3f, walking %.3f, running %.3f %.3f"):format(sx, sy, wx, rx, ry)) end
check(sx < 0.05 and sy < 0.1, ("at the hip, standing: still (%.3f, %.3f)"):format(sx, sy))
check(rx > 0.15 and ry > 0.08 and wx > 0.05 and wx < rx, ("running it swings: %.2f across, %.2f up and down"):format(rx, ry))

print(("aimsteady: %d checks, %d failed"):format(n, bad))
if bad > 0 then os.exit(1) end
