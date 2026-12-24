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
local code = { "local State, warnOnce, AnimDefs = ...\nlocal baseSpeed, playRate, vmOneShot = {}, {}, nil\n" }
for _, name in ipairs({ "trackAlive", "safePlay", "safeStop", "safeSpeed", "holdIdle", "switchVmTrack", "setVmOverlay", "rescaleSet", "isCycleState" }) do
	table.insert(code, lift(name))
end
table.insert(code, "local function arms(targetState, ratio, airCrouch)\n" .. layer .. "\nend\n")
table.insert(code, "return holdIdle, arms, rescaleSet, function(t) vmOneShot = t end")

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
local holdIdle, arms, rescaleSet, oneShot = assert(loadstring(table.concat(code, "\n")))(State, function() end, {})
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
-- Nothing in the hands, an idle that would not load.
animator.LoadAnimation = function() error("no") end
gun({})
aim(true)
run(0.3, "Walk")
check(playing(State.vmTracks) == "Walk", "an animation that would not load: as before")

print(("ads idle: %d checks, %d bad"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
