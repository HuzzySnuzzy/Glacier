-- ModuleScript: ReplicatedStorage/GlacierModules/HudMotion
-- THE HUD AS A THING IN FRONT OF YOU, not painted on the screen: it hangs back as
-- you look round and swings after you, leans as you strafe, drops as you jump and
-- bounces as you land, is thrown about by what throws your view about (a blast, a
-- hit, recoil), and jumps at you with every shot. For any HUD, the engine's and a
-- pack's: put it in a mount instead of straight into its ScreenGui.
--
--   local hold = G.HudMount(gui, 0.8, 0.8)      -- where on it: -1 left/top to 1 right/bottom
--   panel.Parent = hold                         -- placed in it as it would be in the gui
--   HudMotion.Layer(frame, 0.3)                 -- a part of a panel that stands that much
--                                               -- off it (less than 0: behind it)
--   HudMotion.Kick(much)                        -- 0 to 1: a shot; 0.3 is a rifle's
--
-- It is one flat pane, as wide as the screen, a set way in front of the camera;
-- what is on it is seen in perspective, so the corners go further than the middle
-- and tilt as it turns. A mount is a frame as large as the gui, moved and turned as
-- its spot on the pane is. (Nothing changes size: letters would jump from one size
-- to the next.) At rest it is exactly where it was put.
--
-- What moves it is the camera alone, wherever that is and whatever moves it (on
-- foot, in a car, watching somebody) -- but for the view's own bob at each step: it goes
-- with your head there, and is as still to read at a run as standing. How much:
-- STRENGTH below, for the game; and times that cl_hud_motion, the player's own
-- (Settings > HUD > HUD movement), 0 to 2, 0 not at all; nor with Roblox's Reduce
-- Motion on.

local HudMotion = {}

--=====================================================================
-- HOW IT MOVES (degrees; and shares of the screen's height)
--=====================================================================

HudMotion.STRENGTH = 0.25                   -- OF ALL OF IT: 1 is four times this, 0 none

local LOOK, LOOK_MAX = 0.0075, 1.0          -- a degree a second of turning
local TILT, TILT_MAX = 0.010, 1.2           -- ...of the camera's own roll
local TURN_LEAN, LEAN_MAX = 0.0028, 0.9     -- it leans into a turn,
local STRAFE_LEAN = 0.026                   -- and as you strafe (a stud a second)
local SIDE, SIDE_MAX = 0.00030, 0.008       -- left behind as you go sideways,
local RISE, RISE_MAX = 0.00045, 0.018       -- up and down,
local AHEAD, AHEAD_MAX = 0.0003, 0.009      -- and forward: nearer to you
local AIMED = 0.55                          -- of all that, down the sights
local CUT, JUMPED = 40, 300                 -- degrees in a frame, studs a second: a cut, not a move
local FOCAL = 0.714                         -- how far off the pane is (a 70 degree view)

-- Each on a spring: how fast (times a second), how damped.
local SPRINGS = {
	yaw = { 2.6, 0.62 }, pitch = { 2.8, 0.62 }, roll = { 2.0, 0.60 },
	x = { 2.2, 0.62 }, y = { 2.9, 0.45 }, z = { 3.4, 0.50 },
}

function HudMotion.New()
	local s = { still = true }
	for name in pairs(SPRINGS) do s[name], s["v" .. name] = 0, 0 end
	return s
end

local function clamp(v, a, b) return v < a and a or (v > b and b or v) end

local function toward(s, name, target, dt)
	local w = 2 * math.pi * SPRINGS[name][1]
	local damp = 2 * SPRINGS[name][2] * w
	local steps = clamp(math.ceil(dt * 120), 1, 12)
	local h = dt / steps
	local x, v = s[name], s["v" .. name]
	for _ = 1, steps do
		v = v + ((target - x) * w * w - v * damp) * h
		x = x + v * h
	end
	s[name], s["v" .. name] = x, v
end

-- One frame. `see`: what the camera did -- yaw, pitch, roll (degrees a second, as
-- Roblox turns: left, up, and over to the left are more), right, up, ahead (studs a
-- second, its own way round); aim, 0 to 1; much, how much of it all.
function HudMotion.Step(s, dt, see)
	dt = clamp(dt, 0, 0.1)
	if dt == 0 then return s end
	local k = (see.much or 1) * (1 - (1 - AIMED) * (see.aim or 0))
	toward(s, "yaw", clamp(see.yaw * LOOK, -LOOK_MAX, LOOK_MAX) * k, dt)
	toward(s, "pitch", clamp(-see.pitch * LOOK, -LOOK_MAX, LOOK_MAX) * k, dt)
	local lean = clamp(see.roll * TILT, -TILT_MAX, TILT_MAX) + clamp(-see.yaw * TURN_LEAN - see.right * STRAFE_LEAN, -LEAN_MAX, LEAN_MAX)
	toward(s, "roll", lean * k, dt)
	toward(s, "x", clamp(-see.right * SIDE, -SIDE_MAX, SIDE_MAX) * k, dt)
	toward(s, "y", clamp(see.up * RISE, -RISE_MAX, RISE_MAX) * k, dt)
	toward(s, "z", clamp(-see.ahead * AHEAD, -AHEAD_MAX, AHEAD_MAX) * k, dt)
	-- Next to nothing: none, and it lies still.
	local still = true
	for name in pairs(SPRINGS) do
		local fine = (name == "x" or name == "y" or name == "z") and 2e-5 or 0.004
		if math.abs(s[name]) > fine or math.abs(s["v" .. name]) > fine * 12 then still = false end
	end
	if still then
		for name in pairs(SPRINGS) do s[name], s["v" .. name] = 0, 0 end
	end
	s.still = still
	return s
end

-- A shot, `much` 0 to 1: at you, up, and a little to one side or the other (`side`,
-- -1 to 1). A burst builds up only so far. `k`: how much of it all, 1 if not said.
function HudMotion.Shove(s, much, side, k)
	k = k or 1
	if k <= 0 then return end
	much = much * k
	s.vz = clamp(s.vz - 1.7 * much, -1.6 * k, 1.6 * k)
	s.vpitch = clamp(s.vpitch + 34 * much, -40 * k, 40 * k)
	s.vyaw = clamp(s.vyaw + 14 * much * side, -30 * k, 30 * k)
	s.vroll = clamp(s.vroll + 26 * much * side, -30 * k, 30 * k)
	s.still = false
end

-- Where a spot on the pane is seen: x, y from the middle of the screen, `high` its
-- height, all in px.
function HudMotion.Project(s, x, y, high)
	local f = FOCAL * high
	local a, b, c = math.rad(s.yaw), math.rad(s.pitch), math.rad(s.roll)
	local X, Y, Z = x * math.cos(c) - y * math.sin(c), x * math.sin(c) + y * math.cos(c), f
	Y, Z = Y * math.cos(b) - Z * math.sin(b), Y * math.sin(b) + Z * math.cos(b)
	X, Z = X * math.cos(a) + Z * math.sin(a), Z * math.cos(a) - X * math.sin(a)
	local k = f / math.max(Z + s.z * high, f * 0.2)
	return (X + s.x * high) * k, (Y + s.y * high) * k
end

-- How a frame as large as the screen goes so that what is at x, y on it is where the
-- pane has it: how far over and down, how far round (degrees); and how far that spot
-- itself has gone.
function HudMotion.Place(s, x, y, high)
	local px, py = HudMotion.Project(s, x, y, high)
	local qx, qy = HudMotion.Project(s, x + 10, y, high)
	local turn = math.atan2(qy - py, qx - px)
	local cos, sin = math.cos(turn), math.sin(turn)
	return px - (x * cos - y * sin), py - (x * sin + y * cos), math.deg(turn), px - x, py - y
end

--=====================================================================
-- ON SCREEN
--=====================================================================

local state = HudMotion.New()
local mounts = {}          -- { frame, gui, x, y, layers }
local ofFrame = {}         -- [a mount's frame] = it
local last = nil           -- the camera's CFrame, a frame ago
local reduced, askedAt = false, -10

-- A frame over all of `gui` (a ScreenGui) for what is at x, y on it.
function HudMotion.Mount(gui, x, y)
	local frame = Instance.new("Frame")
	frame.Name, frame.BackgroundTransparency, frame.BorderSizePixel = "Mount", 1, 0
	frame.AnchorPoint, frame.Position, frame.Size = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 1)
	frame.Parent = gui
	local m = { frame = frame, gui = gui, x = x or 0, y = y or 0, layers = {}, still = true }
	table.insert(mounts, m)
	ofFrame[frame] = m
	frame.Destroying:Connect(function()
		ofFrame[frame] = nil
		local i = table.find(mounts, m)
		if i then table.remove(mounts, i) end
	end)
	return frame
end

-- Whether it is on the pane, however deep: it is turned as that turns. (What Roblox cannot
-- do on something turned: cut off what stands out of it, ClipsDescendants; and a picture
-- stretched in nine pieces shows its cuts. HudKit's plates see to it themselves.)
function HudMotion.Holds(inst)
	while inst do
		if ofFrame[inst] then return true end
		inst = inst.Parent
	end
	return false
end

-- `frame`, somewhere in a mount and as large as what it is a part of, stands off it
-- by `depth`. It is this that places it.
function HudMotion.Layer(frame, depth)
	local at = frame.Parent
	while at and not ofFrame[at] do at = at.Parent end
	if not at then return false end
	table.insert(ofFrame[at].layers, { frame = frame, depth = depth })
	return true
end

function HudMotion.Kick(much)
	if last then HudMotion.Shove(state, clamp(tonumber(much) or 0, 0, 1), math.random() * 2 - 1, HudMotion.Much()) end
end

-- How much it moves: the game's strength, times the player's setting.
function HudMotion.Much()
	local now = os.clock()
	if now - askedAt > 2 then
		askedAt = now
		local ok, on = pcall(function() return game:GetService("GuiService").ReducedMotionEnabled end)
		reduced = ok and on == true
	end
	if reduced then return 0 end
	return HudMotion.STRENGTH * clamp(tonumber(HudMotion.setting and HudMotion.setting()) or 1, 0, 2)
end

local LAYER_MAX = 7        -- px a layer goes at most

local function put(m, still)
	if still then
		if m.still then return end
		m.still = true
		m.frame.Position, m.frame.Rotation = UDim2.fromScale(0.5, 0.5), 0
		for _, l in ipairs(m.layers) do l.frame.Position = UDim2.fromScale(0, 0) end
		return
	end
	local size = m.gui.AbsoluteSize
	if size.X < 1 or size.Y < 1 then return end
	m.still = false
	local over, down, turn, gx, gy = HudMotion.Place(state, m.x * size.X / 2, m.y * size.Y / 2, size.Y)
	m.frame.Position, m.frame.Rotation = UDim2.fromScale(0.5 + over / size.X, 0.5 + down / size.Y), turn
	for _, l in ipairs(m.layers) do
		local of = l.frame.Parent and l.frame.Parent.AbsoluteSize
		if of and of.X >= 1 and of.Y >= 1 then
			l.frame.Position = UDim2.fromScale(clamp(gx * l.depth, -LAYER_MAX, LAYER_MAX) / of.X, clamp(gy * l.depth, -LAYER_MAX, LAYER_MAX) / of.Y)
		end
	end
end

local LYING = { yaw = 0, pitch = 0, roll = 0, right = 0, up = 0, ahead = 0 }

-- Every frame, once the camera is where it will be drawn from (Player/init).
-- `aim`: how far down the sights. `steps`: of where the camera is, what is only the
-- bob of your steps (a CFrame, in its own space), or nil.
function HudMotion.Update(dt, aim, steps)
	local cam = workspace.CurrentCamera
	if not cam or #mounts == 0 then return end
	local see, now = LYING, cam.CFrame
	if steps then now = now * steps:Inverse() end
	if last and dt > 0 then
		local pitch, yaw, roll = (last.Rotation:Inverse() * now.Rotation):ToEulerAnglesYXZ()
		pitch, yaw, roll = math.deg(pitch), math.deg(yaw), math.deg(roll)
		local went = now:VectorToObjectSpace(now.Position - last.Position) / dt
		local zoom = clamp(cam.FieldOfView / 70, 0.15, 1.2)
		local cut = math.abs(yaw) + math.abs(pitch) + math.abs(roll) > CUT
		local far = went.Magnitude > JUMPED
		see = {
			yaw = cut and 0 or yaw / dt / zoom, pitch = cut and 0 or pitch / dt / zoom, roll = cut and 0 or roll / dt,
			right = far and 0 or went.X, up = far and 0 or went.Y, ahead = far and 0 or -went.Z,
		}
	end
	last = now
	see.much, see.aim = HudMotion.Much(), aim or 0
	if see.much == 0 and not state.still then
		state = HudMotion.New()
	elseif see.much > 0 then
		HudMotion.Step(state, dt, see)
	end
	for _, m in ipairs(mounts) do
		if m.gui.Enabled then put(m, state.still) end
	end
end

return HudMotion
