-- tools/test_adsidle.lua: the arms hold still while you aim -- on the first
-- frame of the idle -- and move again after (Player/Visuals: holdIdle and the
-- viewmodel part of updateLocomotion, the real code). Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_adsidle.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
local f = assert(io.open(root .. "/src/ServerScriptService/Glacier1/Player/Visuals.luau"))
local src = f:read("*a")
f:close()

local function lift(name)
	local a = assert(src:find("local function " .. name .. "(", 1, true), name)
	return src:sub(a, (select(2, assert(src:find("\nend\n", a, true)))))
end
local from = assert(src:find("	-- ---- viewmodel base layer ----", 1, true))
local layer = src:sub(from, assert(src:find("\nend\n", from, true)))
local code = { "local State, warnOnce, AnimDefs = ...\nlocal baseSpeed, playRate, vmOneShot = {}, {}, nil\n"
	.. assert(src:match("\nlocal HIP_ONLY = [^\n]+")) .. "\n" }
for _, name in ipairs({ "trackAlive", "safePlay", "safeStop", "safeSpeed", "holdIdle", "aimedPose", "aimedNow", "stopHipShots", "playVmOneShot",
	"switchVmTrack", "setVmOverlay", "rescaleSet", "isCycleState" }) do
	table.insert(code, lift(name))
end
table.insert(code, "local function arms(targetState, ratio, airCrouch)\n" .. layer .. "\nend\n")
-- (The viewmodel's part of Visuals.PlayAnim.)
local play = assert(src:match("\n(	if vmTrack and not vmTrack%.Looped.-\n	end\n)"))
table.insert(code, "local function fitSpeed() end\nlocal function playAnim(name, vmTrack)\nlocal fadeTime, speed, fitSeconds, paced = 0.1, nil, nil, nil\n" .. play .. "\nend\n")
table.insert(code, "return holdIdle, arms, rescaleSet, function(t) vmOneShot = t end, playAnim")

typeof = function(v) return type(v) == "table" and v.IsA and "Instance" or type(v) end
local clock = 0
local function track(name, anim)
	local t = { name = name, Animation = anim, Priority = "Movement", speed = 1, at = 0, IsPlaying = false, plays = 0 }
	function t:IsA(c) return c == "AnimationTrack" end
	function t:Play() self.IsPlaying, self.at, self.speed, self.plays = true, 0, 1, self.plays + 1 end
	function t:Stop() self.IsPlaying = false end
	function t:AdjustSpeed(v) self.speed = v end
	return t
end
local loaded = {}
local animator = { LoadAnimation = function(_, anim) local t = track("held " .. anim, anim) table.insert(loaded, t) return t end }
local State = { timeScale = 1 }
local holdIdle, arms, rescaleSet, oneShot, playAnim = assert(loadstring(table.concat(code, "\n")))(State, function() end, {})
local function run(sec, target, ratio)
	for _ = 1, math.floor(sec * 60) do
		arms(target, ratio or 1, false)
		clock = clock + 1 / 60
		for _, set in ipairs({ State.vmTracks, State.vmWeaponTracks }) do
			for _, t in pairs(set) do if t.IsPlaying then t.at = t.at + t.speed / 60 end end
		end
	end
end
local function playing(set) local out = {} for k, t in pairs(set) do if t.IsPlaying then table.insert(out, k) end end table.sort(out) return table.concat(out, "+") end

local function gun(weapon)
	State.vmTracks = { Idle = track("idle", "arms_idle"), Walk = track("walk", "arms_walk"), Sprint = track("sprint", "arms_sprint"), Fall = track("fall", "arms_fall") }
	State.vmWeaponTracks = weapon
	State.currentVmTrack, State.currentVmOverlay, State.adsSpec, State.scoped = nil, nil, nil, false
	oneShot(nil)
	holdIdle(animator, State.vmTracks)
	holdIdle(animator, State.vmWeaponTracks)
end
local function aim(on) State.adsSpec, State.scoped = {}, on end

local idle = track("gun idle", "gun_idle")
idle.Priority = "Action2"
gun({ Idle = idle, Walk = track("gun walk", "gun_walk"), Fire = track("fire", "gun_fire") })
local held = State.vmWeaponTracks.IdleHeld
check(held and held.Animation == "gun_idle" and held.Priority == "Action2" and held.Looped == true, "a second track of the gun's own idle, as strong as it")
run(1.3, "Idle")
check(playing(State.vmWeaponTracks) == "Idle" and idle.at > 1 and playing(State.vmTracks) == "Idle", "from the hip the idle plays")
aim(true)
run(2, "Idle")
check(playing(State.vmWeaponTracks) == "IdleHeld" and held.at == 0, "aimed: held on its first frame, " .. playing(State.vmWeaponTracks) .. " at " .. held.at)
check(playing(State.vmTracks) == "IdleHeld" and State.vmTracks.IdleHeld.at == 0, "the arms under it too")
check(held.plays == 1, "started once, not every frame")
run(1, "Walk", 1.4)
check(playing(State.vmWeaponTracks) == "IdleHeld" and held.at == 0 and held.speed == 0, "walking, aimed: still")
-- A shot: the fire animation over it, and back to it.
oneShot(State.vmWeaponTracks.Fire)
State.vmWeaponTracks.Fire:Play()
run(0.2, "Idle")
check(held.IsPlaying and held.at == 0, "a shot plays over it")
State.vmWeaponTracks.Fire:Stop()
run(0.2, "Idle")
check(playing(State.vmWeaponTracks) == "IdleHeld", "and it is there after")
-- Slow motion sets every track's speed again.
State.timeScale = 0.3
rescaleSet(State.vmWeaponTracks) rescaleSet(State.vmTracks)
check(held.speed == 0 and math.abs(idle.speed - 0.3) < 1e-9, "slow motion doesn't start it")
State.timeScale = 1
rescaleSet(State.vmWeaponTracks) rescaleSet(State.vmTracks)
-- Let go: at once, not when the gun is back at the hip.
aim(false)
run(0.5, "Idle")
check(playing(State.vmWeaponTracks) == "Idle" and playing(State.vmTracks) == "Idle" and idle.at > 0.4, "let go: the idle plays again")
run(0.5, "Walk")
check(playing(State.vmWeaponTracks) == "Walk" and playing(State.vmTracks) == "Walk", "and walking walks")
-- A scope's own (no ads): as it was.
State.adsSpec, State.scoped = nil, true
run(0.5, "Idle")
check(playing(State.vmWeaponTracks) == "Idle", "a scoped rifle has its ScopeIdle, not this")
-- A gun with a walk and no idle of its own.
gun({ Walk = track("gun walk", "gun_walk") })
run(0.3, "Walk")
aim(true)
run(0.3, "Walk")
check(playing(State.vmWeaponTracks) == "" and playing(State.vmTracks) == "IdleHeld", "no idle of its own: its walk stops, the arms hold")
-- What is only for the hip: a jump or an inspect stops as you aim and does not
-- start while you do; a draw and a shot play out, a reload always starts.
for _, name in ipairs({ "Jump", "Inspect", "Equip", "Fire" }) do
	local cut = name == "Jump" or name == "Inspect"
	local t = track(name, name)
	gun({ Idle = track("gun idle", "gun_idle"), [name] = t })
	playAnim(name, t)
	run(0.2, "Idle")
	check(t.IsPlaying, name .. " plays from the hip")
	aim(true)
	run(0.2, "Idle")
	check(t.IsPlaying == not cut, name .. (cut and " stops as you aim" or " plays out"))
	if cut then
		check(playing(State.vmWeaponTracks) == "IdleHeld", name .. ": and the arms are held at once")
		playAnim(name, t)
		check(not t.IsPlaying, name .. " does not start aimed")
	end
end
local reload = track("reload", "reload")
playAnim("Reload", reload)
check(reload.IsPlaying, "a reload starts, aimed or not")
-- A gun with animations of its own to aim with.
gun({ Idle = track("gun idle", "gun_idle"), AimIdle = track("aim idle", "aim_idle"), AimWalk = track("aim walk", "aim_walk") })
run(0.2, "Idle")
check(playing(State.vmWeaponTracks) == "Idle", "its AimIdle is not for the hip")
aim(true)
run(1, "Idle")
check(playing(State.vmWeaponTracks) == "AimIdle" and State.vmWeaponTracks.AimIdle.at > 0.9, "aimed: its AimIdle plays, not frozen")
check(playing(State.vmTracks) == "IdleHeld", "over arms that are still")
run(1, "Walk", 1.5)
check(playing(State.vmWeaponTracks) == "AimWalk" and State.vmWeaponTracks.AimWalk.speed == 1.5, "walking: its AimWalk, at your pace")
run(0.2, "Idle")
check(playing(State.vmWeaponTracks) == "AimIdle" and State.vmWeaponTracks.AimIdle.speed == 1, "standing again: AimIdle at its own")
aim(false)
run(0.2, "Walk")
check(playing(State.vmWeaponTracks) == "Idle", "let go: back to the hip's")
gun({ Idle = track("gun idle", "gun_idle"), AimIdle = track("aim idle", "aim_idle") })
aim(true)
run(0.5, "Walk", 1.5)
check(playing(State.vmWeaponTracks) == "AimIdle" and State.vmWeaponTracks.AimIdle.speed == 1, "no AimWalk: AimIdle walking too, not hurried")
gun({ Idle = track("gun idle", "gun_idle"), AimWalk = track("aim walk", "aim_walk") })
aim(true)
run(0.5, "Idle")
check(playing(State.vmWeaponTracks) == "IdleHeld", "only an AimWalk: still, standing")

-- THE AIM ANIMATION (Player/Scope) makes way for them once it is in.
do
	local sf = assert(io.open(root .. "/src/ServerScriptService/Glacier1/Player/Scope.luau"))
	local ss = sf:read("*a")
	sf:close()
	local a = assert(ss:find("local function aimTrackOf(", 1, true))
	local b = assert(ss:find("\nlocal function setLevel(", a, true))
	local St = { timeScale = 1, currentWeaponStats = {} }
	local env = setmetatable({ State = St, Enum = { AnimationPriority = { Action3 = { Value = 5 } } } }, { __index = _G })
	local fn = assert(loadstring("local aimTrack, aimDir, aimLast = nil, 0, 0\n" .. ss:sub(a, b)
		.. "\nreturn aimIn, aimOut, stepAim, function() return aimTrack, aimDir end"))
	setfenv(fn, env)
	local aimIn, aimOut, stepAim, now = fn()
	local function aimAnim()
		local t = track("aim", "aim")
		t.Length, t.TimePosition, t.Speed, t.weight, t.Priority = 0.5, 0, 1, 1, { Value = 4 }
		function t:Play() self.IsPlaying, self.weight = true, 1 end
		function t:AdjustSpeed(v) self.Speed = v end
		function t:AdjustWeight(w) self.weight = w end
		return t
	end
	local function frames(sec, t)
		for _ = 1, math.floor(sec * 60) do
			if t.IsPlaying then t.TimePosition = math.max(t.TimePosition + t.Speed / 60, 0) end
			stepAim()
		end
	end
	for _, own in ipairs({ false, true }) do
		local t = aimAnim()
		St.vmWeaponTracks = { Aim = t, AimIdle = own and track("aim idle", "aim_idle") or nil }
		aimIn({ time = 0.2 })
		frames(0.1, t)
		check(t.IsPlaying and t.weight == 1, "going in, the Aim animation shows")
		frames(0.4, t)
		check(t.IsPlaying and t.Speed == 0 and t.TimePosition > 0.49, "held on its last frame")
		check(t.weight == (own and 0.001 or 1), own and "and makes way for the gun's AimIdle" or "and stays, with none")
		aimOut({ time = 0.2 })
		check(t.weight == 1 and t.Speed < 0, "coming out it is back, run backwards")
		frames(0.4, t)
		check(not t.IsPlaying and now() == nil, "and done")
	end
end

-- Nothing in the hands, an idle that would not load.
animator.LoadAnimation = function() error("no") end
gun({})
aim(true)
run(0.3, "Walk")
check(playing(State.vmTracks) == "Walk", "an animation that would not load: as before")

print(("ads idle: %d checks, %d bad"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
