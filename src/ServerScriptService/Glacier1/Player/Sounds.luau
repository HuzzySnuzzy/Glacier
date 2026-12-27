-- ModuleScript: Sounds inside Player.lua
-- Movement audio. Reads State, never writes movement state.
--
-- Setup:
--   local Sounds = require(script.Sounds)
--   Sounds.Init()
--   -- in RenderStepped:
--   Sounds.Update(deltaTime)
--
-- Requires in Physics.Step:
--   State.groundMaterial = groundHit and groundHit.Instance.Material or nil
--   Sounds.Push("jump")                    -- in the jump block
--   Sounds.Push("land", impactSpeed)       -- on the airborne -> grounded edge
--
-- Physics pushes into a queue rather than setting a flag, because Physics runs
-- at sv_PhysicsHz and this drains at render rate: a flag set and cleared
-- between two frames would be silently lost.
--
-- Uses Roblox's Advanced Audio API rather than Sound instances, so the engine's
-- Acoustic Simulation applies: occlusion through walls, diffraction around
-- corners, reverb off surrounding geometry. Requires
-- SoundService.AcousticSimulationEnabled = true (set it on the server).
--
-- Three emitter paths:
--   BODY  -- one emitter on the local hull, for sounds you make yourself
--   WORLD -- a pool of free-floating emitters, for relayed one-shots from others
--   LOOPS -- one emitter per looping sound of another player, riding their
--            puppet (see LOOPS)
-- All feed the same listener on the Camera, so all get room acoustics.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local SoundKeys = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("SoundKeys"))
local AssetId = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("AssetId"))
local State = require(script.Parent.State)
local SoundSpace = require(script.Parent.SoundSpace)
local SoundClock = require(script.Parent:WaitForChild("SoundClock"))
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local Conveyors = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Conveyors"))

local Sounds = {}

local queue = {}
local strideAccum = 0
local lastFootIndex = 0
local ladderAccum = 0      -- studs of climbing until the next rung sound
local LADDER_STEP = 0.35   -- seconds of climbing per rung at full climb speed (CS)
local remote 

--------------------------------------------------------------------
-- SOUND SETS
--------------------------------------------------------------------

-- Assets now live in ReplicatedStorage/GlacierModules/SoundKeys so the server can validate
-- keys without knowing IDs. Resolve a key to one of its samples, avoiding
-- the same sample twice running.
-- SOUNDS THAT DO NOT LOAD -- taken down, made private, the wrong kind of
-- asset -- are found out once each (ContentProvider) and passed over: a key
-- with several ids plays the ones that work, and a key with none left plays
-- its FALLBACK -- its def's `fallback` key, or for feet the default track
-- (step_default, step_default_sprint) -- rather than nothing, with one
-- warning naming it. An asset not yet checked is tried, and when nothing in
-- the chain is left the key's own is tried anyway: a wrong verdict must
-- never be what silences a sound. A key with no ids at all is silent on
-- purpose (Air) and falls back to nothing.
--
-- Checked through a Sound holding the id, never the bare id: PreloadAsync
-- loads a content STRING as an image, so every sound "failed" ("Asset type
-- does not match requested type") and everything went quiet.
local ContentProvider = game:GetService("ContentProvider")
local assetState = {}   -- [asset] = "checking" | "ok" | "bad"
local deadWarned = {}

local function checkAsset(asset)
	if assetState[asset] then return end
	assetState[asset] = "checking"
	task.spawn(function()
		local probe = Instance.new("Sound")
		probe.SoundId = asset
		pcall(function()
			ContentProvider:PreloadAsync({ probe }, function(_, status)
				if status == Enum.AssetFetchStatus.Failure then
					assetState[asset] = "bad"
				elseif status == Enum.AssetFetchStatus.Success then
					assetState[asset] = "ok"
				end
			end)
		end)
		probe:Destroy()
		if assetState[asset] == "checking" then assetState[asset] = "ok" end
	end)
end

-- Normalised here: this is where a SoundKeys id becomes a value, and
-- SoundKeys is edited by hand as often as a weapon module is.
local function usable(id)
	local asset = AssetId.Resolve(id)
	if not asset then return nil end
	if Config.snd_checkAssets == false then return asset end
	checkAsset(asset)
	return assetState[asset] ~= "bad" and asset or nil
end

local function fallbackOf(key, def)
	if type(def.fallback) == "string" then return def.fallback end
	if key:sub(1, 5) == "step_" and key ~= "step_default" and key ~= "step_default_sprint" then
		return key:match("_sprint$") and "step_default_sprint" or "step_default"
	end
	return nil
end

-- The asset a key plays and the def it plays by: its own, or its
-- fallback's (whose volume and pace suit its own track). `pick` chooses at
-- random among several ids, never the same twice running (one-shots);
-- otherwise the first that works (loops).
local function resolveKey(key, pick, depth)
	local def = SoundKeys.Get(key)
	if not def then return nil end
	local ids = def.ids or {}
	if #ids == 0 then return nil end
	local first = pick and math.random(1, #ids) or 1
	if pick and #ids > 1 and first == lastFootIndex then first = (first % #ids) + 1 end
	for n = 0, #ids - 1 do
		local idx = ((first - 1 + n) % #ids) + 1
		local asset = usable(ids[idx])
		if asset then
			if pick then lastFootIndex = idx end
			return asset, def, key
		end
	end
	local fb = fallbackOf(key, def)
	depth = (depth or 0) + 1
	if fb and fb ~= key and depth <= 4 then
		local asset, fdef, fkey = resolveKey(fb, pick, depth)
		if asset then
			if not deadWarned[key] then
				deadWarned[key] = true
				warn(("[Sounds] %s does not load -- playing %s instead (SoundKeys)"):format(key, fkey or fb))
			end
			return asset, fdef, fkey
		end
	end
	-- Nothing in the chain loads, or the verdicts are wrong: its own, anyway.
	local own = AssetId.Resolve(ids[1])
	if own then return own, def, key end
	return nil
end

local function pickSample(key)
	local asset, def, usedKey = resolveKey(key, true)
	return asset, def, usedKey
end

-- PLAYED ONCE IT HAS LOADED. An AudioPlayer handed a new Asset and told to
-- Play at once plays nothing, or late, until the asset is in -- so a pooled
-- player switched to a sound not heard yet missed it, and every first play
-- of a sound was a gamble. Waits up to a quarter second for it.
local function playWhenReady(p)
	local okReady, ready = pcall(function() return p.IsReady end)
	if not okReady or ready then
		p:Play()
		return
	end
	local asset = p.Asset
	local done = false
	local conn
	conn = p:GetPropertyChangedSignal("IsReady"):Connect(function()
		if done or not p.IsReady then return end
		done = true
		conn:Disconnect()
		if p.Asset == asset then
			p.TimePosition = 0
			p:Play()
		end
	end)
	task.delay(0.25, function()
		if done then return end
		done = true
		conn:Disconnect()
		if p.Asset == asset then p:Play() end
	end)
end

local warned = {}
local function warnOnce(key, msg, ...)
	if warned[key] then return end
	warned[key] = true
	warn("[Sounds] " .. msg:format(...))
end

--------------------------------------------------------------------
-- SIGNAL GRAPH
--------------------------------------------------------------------
-- AudioPlayer -> AudioEmitter -> (engine acoustics) -> AudioListener -> Output

local graph        -- Folder under SoundService holding the graph
local deviceOut    -- the sink
local listener     -- on the Camera
local underwater   -- the low-pass between them, bypassed until your view goes under
local duckFader    -- the last step out: all of it, lowered while someone talks (Sounds.Duck)
local duckTo, duckUntil = 1, 0
local emitter      -- on the local body
local emitterAtt
local anchor       -- host part for the world emitter attachments

local function trySet(inst, prop, value)
	pcall(function() inst[prop] = value end)
end

local function wire(from, to)
	local w = Instance.new("Wire")
	w.SourceInstance = from
	w.TargetInstance = to
	w.Parent = from
	return w
end

-- A gunshot's (`reach` given): the same close in, then a long, slow tail
-- out to its reach instead of nothing past its range -- a shot is loud, and
-- is still heard far off.
local function curveFor(range, reach)
	if not reach or reach <= range then
		return {
			[0]            = 1.0,
			[range * 0.25] = 0.70,
			[range * 0.60] = 0.30,
			[range]        = 0.0,
		}
	end
	local curve = { [0] = 1.0, [range * 0.25] = 0.70, [range * 0.60] = 0.30, [range] = 0.28 }
	if range * 2 < reach then curve[range * 2] = 0.20 end
	if range * 4 < reach then curve[range * 4] = 0.14 end
	curve[reach] = 0.08
	curve[reach * 1.2] = 0.0
	return curve
end

--------------------------------------------------------------------
-- PLAYBACK: BODY POOL
--------------------------------------------------------------------

-- Pool so rapid footsteps don't cut each other off. A single reused player
-- restarts on every Play, which at high speed sounds like a stutter rather
-- than footsteps.
local pool = {}
local POOL_SIZE = 8
local poolIndex = 1

local function acquire()
	local p = pool[poolIndex]
	poolIndex = (poolIndex % POOL_SIZE) + 1
	return p
end

-- SLOW MOTION LOWERS EVERY SOUND, as in Source: its speed (and so its pitch)
-- times host_timescale, all the while it plays (SoundClock.Set).

local function play(id, volume, pitch)
	-- NORMALISED, the same way animation ids are. A weapon or item written
	-- with a bare number here used to assign it straight onto the player and
	-- play nothing -- no warning, no sound, nothing to go on.
	local asset = AssetId.Resolve(id)
	if not asset then
		if not AssetId.IsBlank(id) then
			warnOnce("badsound_" .. tostring(id),
				"Unusable SoundId: %s -- expected an asset id, a number, or a " ..
				"roblox.com link", tostring(id))
		end
		return
	end
	if Config.cl_soundsEnabled == false then return end

	local p = acquire()
	p.Asset = asset
	p.Volume = math.clamp(volume * (Config.volume or 1), 0, 10)
	SoundClock.Set(p, math.clamp(pitch, 0.05, 20))
	-- AudioPlayer:Play() resumes from TimePosition; Sound:Play() rewound.
	p.TimePosition = 0
	playWhenReady(p)
	return p
end

--------------------------------------------------------------------
-- PLAYBACK: WORLD POOL
--------------------------------------------------------------------

-- Same round-robin idea as the body pool, but each slot owns its own emitter
-- so it can sit anywhere in the world. Reused rather than created per sound:
-- churning emitters would mean churning the acoustic solver's state too.
local worldPool = {}
local WORLD_POOL_SIZE = 24   -- room for bullet impacts and whizzes alongside the rest
local worldIndex = 1

local function acquireWorld(range, reach)
	local slot = worldPool[worldIndex]
	worldIndex = (worldIndex % WORLD_POOL_SIZE) + 1

	-- Re-curving is not free, so only when the curve actually differs.
	local curveKey = reach and (tostring(range) .. "/" .. tostring(reach)) or range
	if slot.range ~= curveKey then
		slot.emitter:SetDistanceAttenuation(curveFor(range, reach))
		slot.range = curveKey
	end
	return slot
end

-- Where you hear from: the camera (the listener is on it).
local function earPos()
	local cam = Workspace.CurrentCamera
	return cam and cam.CFrame.Position or nil
end

-- A slot's equalizer, set for one sound: its def's eq { low, mid, high }
-- (dB), or none.
local function equalize(slot, eq)
	if not slot.eq then return end
	pcall(function()
		slot.eq.Bypass = eq == nil
		if eq then
			slot.eq.LowGain = eq.low or 0
			slot.eq.MidGain = eq.mid or 0
			slot.eq.HighGain = eq.high or 0
		end
	end)
end

-- A slot's filter and echo, set for one sound: a cutoff (Hz) or none, an
-- echo { delay, wet } or none.
local function shape(slot, cutoff, echo)
	if slot.filter then
		pcall(function()
			slot.filter.Bypass = cutoff == nil
			if cutoff then slot.filter.Frequency = math.clamp(cutoff, 200, 20000) end
		end)
	end
	if slot.echo then
		pcall(function()
			slot.echo.Bypass = echo == nil
			if echo then
				slot.echo.DelayTime = echo.delay
				slot.echo.WetLevel = echo.wet
				slot.echo.DryLevel = 0
				slot.echo.Feedback = 0.3
			end
		end)
	end
	-- Ours does what the engine's acoustic simulation would: not both.
	trySet(slot.emitter, "AcousticSimulationEnabled",
		Config.snd_acousticSim ~= false and Config.snd_raytrace == false)
end

-- A WEAPON'S OWN DISTANT SHOT: its sounds.FireDistant -- an id (or ids), or
-- a netKey -- kept by its Fire's netKey, read from the weapon modules along
-- with the netKeys (refreshNetKeys, below) every ten seconds at most.
local weaponDistant = {}   -- [Fire's netKey] = a sound key, or a def { ids, volume }
local weaponVolume = {}    -- [netKey] = the volume its weapon module gives that sound
local netKeys, netKeysAt = {}, -math.huge
local refreshNetKeys

-- What a gunshot sounds like past its range: its SoundKeys distant sound
-- (distant = "<key>", or <key>_distant), else its weapon's FireDistant.
local function distantOf(key)
	local named = SoundKeys.DistantOf(key)
	if named then return named end
	if os.clock() - netKeysAt > 10 then refreshNetKeys() end
	return weaponDistant[key]
end

-- The distant sound's asset -- only one that will play: one known not to
-- load gives nil, and the shot itself is played instead.
local function pickDistant(variant)
	if type(variant) == "string" then
		local asset, def, used = pickSample(variant)
		if asset and assetState[asset] ~= "bad" then return asset, def, used end
		return nil
	end
	local ids = variant.ids
	local first = math.random(1, #ids)
	for n = 0, #ids - 1 do
		local asset = usable(ids[((first - 1 + n) % #ids) + 1])
		if asset then return asset, variant, "FireDistant" end
	end
	return nil
end

-- Plays a keyed sound at a world position. Used by the relay handler, and
-- available directly for anything detached (grenade bounce, bullet impact).
--
-- On its way to you (Player/SoundSpace): it arrives late by the distance
-- (snd_delay), quieter and duller through walls unless it comes round
-- (snd_raytrace), and a gunshot past its range is heard as distant gunfire
-- (snd_distant). opts.now: no delay (a round's whiz arrives with the round).
-- opts.real: at its own speed, however slow the game is.
function Sounds.PlayAt(key, position, pitch, volScale, opts)
	if not worldPool[1] then return end
	if Config.cl_soundsEnabled == false then return end
	if typeof(position) ~= "Vector3" then return end

	local baseDef = SoundKeys.Get(key)
	local ear = earPos()
	-- Not from inside a part (a door's middle, a turret's box, the face a
	-- round hit): it would be heard through it.
	if ear then position = SoundSpace.Lift(position, ear) end
	local distance = ear and (position - ear).Magnitude or 0
	local range = baseDef and baseDef.range or 60

	-- DISTANT GUNFIRE: a gunshot is heard out to its reach, on a long tail;
	-- past its range, as its distant sound (SoundKeys', or its weapon's
	-- FireDistant), or as itself made dull when it has none, or that one
	-- will not load.
	local far = nil
	local gun = ear ~= nil and baseDef ~= nil and SoundKeys.IsGunshot(key)
	local reach = gun and SoundKeys.Reach(key) or nil
	local variant = nil
	if gun then
		far = SoundSpace.Distant(distance, range, reach)
		variant = far and distantOf(key) or nil
	end

	local id, def, usedKey
	if variant then
		id, def, usedKey = pickDistant(variant)
		if id then far.cutoff = nil end   -- it already sounds far
	end
	if not id then id, def, usedKey = pickSample(key) end
	if not id then return end
	local curve = gun and range or def.range

	local path = (ear and distance > 2) and SoundSpace.Path(position, ear) or nil
	local gain = (path and path.gain or 1) * (far and far.gain or 1)
	local cutoff = path and path.cutoff or nil
	if far and far.cutoff then cutoff = cutoff and math.min(cutoff, far.cutoff) or far.cutoff end
	local echo = far and far.echo or nil
	local volume = math.clamp(def.volume * (volScale or 1) * (Config.volume or 1) * gain, 0, 10)
	-- Its own playback speed (SoundKeys' speed), times the pitch it was sent.
	local speed = math.clamp((pitch or 1) * (tonumber(def.speed) or 1), 0.05, 20)
	local pace = opts and opts.real and SoundClock.Real or SoundClock.Set
	local eq = def.eq

	local function start()
		local slot = acquireWorld(curve, reach)
		slot.att.Position = position
		shape(slot, cutoff, echo)
		equalize(slot, eq)
		local p = slot.player
		p:Stop()
		p.Asset = id
		p.Volume = volume
		pace(p, speed)
		p.TimePosition = 0
		playWhenReady(p)
	end

	-- THE TIME IT TAKES to get here, slowed with the game (host_timescale).
	local delay = (ear and not (opts and opts.now)) and SoundSpace.Delay(position, ear) or 0
	if delay > 0.02 then
		GameClock.Delay(delay, start)
	else
		start()
	end
	return id, usedKey
end

--------------------------------------------------------------------
-- WEAPON SOUNDS
--------------------------------------------------------------------
-- Which keys are a weapon's -- for others' gunfire to follow your Weapons
-- volume (cl_weaponVolume) as your own does: a key whose def says
-- weapon = true (or false), one named like one (fire_, reload_, inspect_,
-- equip_, charge, scope, melee_, swing_, dryfire), or one any weapon or
-- item module names as a sound's netKey (looked at again every ten seconds).
local WEAPON_PREFIXES = { "fire_", "reload_", "inspect_", "equip_", "draw_", "charge", "scope", "melee_", "swing_", "dryfire" }
refreshNetKeys = function()
	netKeysAt = os.clock()
	table.clear(netKeys)
	table.clear(weaponDistant)
	table.clear(weaponVolume)
	local ok, ItemRegistry = pcall(require, (ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):WaitForChild("ItemRegistry", 1))
	if not (ok and type(ItemRegistry) == "table" and ItemRegistry.All) then return end
	local okAll, all = pcall(ItemRegistry.All)
	if not (okAll and type(all) == "table") then return end
	for _, stats in pairs(all) do
		if type(stats) == "table" and type(stats.sounds) == "table" then
			for _, sd in pairs(stats.sounds) do
				if type(sd) == "table" and type(sd.netKey) == "string" then
					netKeys[sd.netKey] = true
					if tonumber(sd.volume) then weaponVolume[sd.netKey] = tonumber(sd.volume) end
				end
			end
			-- Its distant shot, by its Fire's netKey.
			local fire = stats.sounds.Fire or stats.sounds.fire
			local farSound = stats.sounds.FireDistant
			local fireKey = type(fire) == "table" and fire.netKey or nil
			if type(fireKey) == "string" and type(farSound) == "table" then
				if type(farSound.netKey) == "string" and SoundKeys.Defs[farSound.netKey] then
					weaponDistant[fireKey] = farSound.netKey
				else
					local ids = {}
					for _, v in ipairs(type(farSound.ids) == "table" and farSound.ids or { farSound.id }) do
						if AssetId.Resolve(v) then table.insert(ids, v) end
					end
					if #ids > 0 then
						local base = SoundKeys.Defs[fireKey]
						weaponDistant[fireKey] = { ids = ids,
							volume = tonumber(farSound.volume) or (base and base.volume) or 0.8 }
					end
				end
			end
		end
	end
end

-- A weapon sound heard from someone else plays at the volume its weapon
-- module gives it (Dev Tools' volume box), as the shooter hears their own:
-- that volume over the sound key's.
function Sounds.WeaponVolumeScale(key)
	if os.clock() - netKeysAt > 10 then refreshNetKeys() end
	local want = weaponVolume[key]
	local def = SoundKeys.Get(key)
	if not want or not def or not (tonumber(def.volume) and def.volume > 0) then return 1 end
	return math.clamp(want / def.volume, 0, 10)
end

function Sounds.IsWeaponKey(key)
	if type(key) ~= "string" then return false end
	local def = SoundKeys.Get(key)
	if def and def.weapon ~= nil then return def.weapon == true end
	for _, prefix in ipairs(WEAPON_PREFIXES) do
		if string.sub(key, 1, #prefix) == prefix then return true end
	end
	if os.clock() - netKeysAt > 10 then refreshNetKeys() end
	return netKeys[key] == true
end

--------------------------------------------------------------------
-- CHECKING
--------------------------------------------------------------------

-- Each id of every key, checked (and so loaded) as the client starts,
-- rather than the first time each is wanted: a sound's first play is
-- then on time, and a dead id is known before it is needed.
local function prewarm()
	task.spawn(function()
		local n = 0
		for _, def in pairs(SoundKeys.Defs) do
			for _, id in ipairs(def.ids or {}) do
				local asset = AssetId.Resolve(id)
				if asset and not assetState[asset] then
					checkAsset(asset)
					n += 1
					if n % 8 == 0 then task.wait() end
				end
			end
		end
	end)
end

-- What `key` plays now: each id and whether it loads, and the key it ends
-- up on (its own, or a fallback's).
function Sounds.Describe(key)
	local def = SoundKeys.Defs[key]
	if not def then return nil end
	local states = {}
	for _, id in ipairs(def.ids or {}) do
		local asset = AssetId.Resolve(id)
		local state = asset and (assetState[asset] or "unchecked") or "not an id"
		table.insert(states, ("%s %s"):format(tostring(asset or id):gsub("rbxassetid://", ""), state == "bad" and "BAD" or state))
	end
	local _, _, usedKey = resolveKey(key, false)
	return states, usedKey
end

Config.Command("sound_check", {
	args = { "string?" },
	help = "sound_check [filter] -- each sound key's ids, whether each loads (ok / BAD / checking), and what the key plays",
	run = function(ctx, filter)
		local keys = {}
		for key in pairs(SoundKeys.Defs) do
			if not filter or string.find(string.lower(key), string.lower(filter), 1, true) then table.insert(keys, key) end
		end
		table.sort(keys)
		local lines = { ("[sounds] %d key(s)%s"):format(#keys, filter and (" matching " .. filter) or "") }
		for _, key in ipairs(keys) do
			local states, usedKey = Sounds.Describe(key)
			if states then
				local plays = (usedKey == nil and "nothing") or (usedKey == key and "its own") or ("FALLBACK " .. tostring(usedKey))
				table.insert(lines, ("  %s -> %s:  %s"):format(key, plays, table.concat(states, ", ")))
			end
		end
		if ctx and ctx.reply then ctx.reply(table.concat(lines, "\n")) else print(table.concat(lines, "\n")) end
		return true
	end,
})

--------------------------------------------------------------------
-- NETWORK
--------------------------------------------------------------------

-- Tells the server "I made this sound here"; the server clamps the position,
-- culls by range and relays to everyone else. Does NOT play locally -- your
-- own copy already went out through the body emitter. One-shots only: a
-- looping sound is a state, and goes through Sounds.SetLoop.
function Sounds.Broadcast(key, position, pitch, volScale)
	if not remote or not position then return end
	if Config.snd_broadcast == false then return end
	remote:FireServer("shot", key, position, pitch or 1, volScale or 1)
end

-- Feet, not centre: a crouched player behind a low wall should occlude, and
-- a centre-mounted source wouldn't.
local function feetPos()
	local body = State.playerBody
	if not body then return nil end
	return body.Position - Vector3.new(0, body.Size.Y * 0.5 - 0.2, 0)
end

--------------------------------------------------------------------
-- EVENT QUEUE
--------------------------------------------------------------------

-- Position is captured here rather than at drain time, because Push is called
-- from the physics step and this is the position at that tick -- the render
-- frame that drains the queue may be several studs later.
-- Your view under water: muffled (cl_underwater_fx). And DEAFENED by a
-- blast close by (Player/Explosions): the same low-pass, shut right down and
-- opening up again over `seconds` -- `depth` 0..1, how hard it hit. Both
-- are applied each frame (applyMuffle, from Sounds.Update).
local isUnderwater = false
local deafenAt, deafenFor, deafenDepth = -math.huge, 0, 0

function Sounds.SetUnderwater(on)
	isUnderwater = on == true
end

function Sounds.Deafen(seconds, depth)
	seconds = math.clamp(tonumber(seconds) or 2, 0.2, 10)
	depth = math.clamp(tonumber(depth) or 1, 0, 1)
	local now = os.clock()
	-- The worse of this and what is left of the last.
	local left = math.max(deafenAt + deafenFor - now, 0) / math.max(deafenFor, 1e-3)
	if depth >= deafenDepth * left then
		deafenAt, deafenFor, deafenDepth = now, seconds, depth
	end
end

-- HELD MUFFLING (0..1), for as long as something says so: near death
-- (Player/LowHealth). The worse of this and a blast's deafening wins.
local muffleFloor = 0
function Sounds.SetMuffle(amount)
	muffleFloor = math.clamp(tonumber(amount) or 0, 0, 1)
end

local function applyMuffle()
	if not underwater then return end
	if isUnderwater then
		trySet(underwater, "Bypass", false)
		trySet(underwater, "Frequency", 600)
		return
	end
	local freq = 20000
	local t = (os.clock() - deafenAt) / math.max(deafenFor, 1e-3)
	if t < 1 and deafenDepth > 0 then
		-- Shut to a few hundred Hz, opening up slowly at first.
		local open = t * t
		local low = 250 + (1 - deafenDepth) * 2500
		freq = low + (20000 - low) * open
	end
	if muffleFloor > 0 then
		freq = math.min(freq, 20000 - (20000 - 900) * muffleFloor)
	end
	if freq < 19990 then
		trySet(underwater, "Bypass", false)
		trySet(underwater, "Frequency", freq)
	else
		trySet(underwater, "Bypass", true)
	end
end

-- DUCKING: the game's sound lowered to `level` (0..1) for `seconds`, so a
-- line someone says can be heard over the fighting (a game mode's voices:
-- Zombies' four). Down quickly, back up gently once it's over; two at
-- once hold the lower level the longer time.
function Sounds.Duck(level, seconds)
	level = math.clamp(tonumber(level) or 0.5, 0, 1)
	local now = os.clock()
	local untilT = now + math.clamp(tonumber(seconds) or 2, 0, 30)
	duckTo = now < duckUntil and math.min(duckTo, level) or level
	duckUntil = math.max(duckUntil, untilT)
end

local function applyDuck(dt)
	if not duckFader then return end
	local want = os.clock() < duckUntil and duckTo or 1
	local v = duckFader.Volume
	if v == want then return end
	v += (want - v) * math.clamp(dt * (want < v and 10 or 1.5), 0, 1)
	if math.abs(v - want) < 0.005 then v = want end
	duckFader.Volume = v
end

-- speed: a weapon sound played faster or slower (a reload at the pace its
-- animation was played: Visuals.PlayAnim's), and so heard by others too.
function Sounds.Push(kind, value, speed)
	queue[#queue + 1] = {kind = kind, value = value, pos = feetPos(), speed = speed}
end

--------------------------------------------------------------------
-- INIT
--------------------------------------------------------------------

function Sounds.Init()
	if pool[1] then return end
	prewarm()
	SoundSpace.Start()

	graph = Instance.new("Folder")
	graph.Name = "GlacierAudio"
	graph.Parent = SoundService

	deviceOut = Instance.new("AudioDeviceOutput")
	deviceOut.Name = "Output"
	deviceOut.Parent = graph

	listener = Instance.new("AudioListener")
	listener.Name = "Listener"
	listener.AudioInteractionGroup = "Default"
	trySet(listener, "AcousticSimulationEnabled", Config.snd_acousticSim ~= false)
	listener.Parent = Workspace.CurrentCamera

	-- THE ROOM YOU ARE IN (Player/SoundSpace): a reverb on all you hear,
	-- shaped to the space round you, between the listener and the rest.
	local heard = listener
	local okReverb, reverb = pcall(function()
		local r = Instance.new("AudioReverb")
		r.Name = "Room"
		r.WetLevel = -60
		r.DryLevel = 0
		r.Bypass = Config.snd_reverb == false
		return r
	end)
	if okReverb and reverb then
		reverb.Parent = graph
		wire(listener, reverb)
		heard = reverb
		SoundSpace.SetReverb(reverb)
	end

	-- UNDER WATER, everything you hear goes through a low-pass on its way
	-- out, bypassed while your view is dry (Sounds.SetUnderwater). Wired
	-- straight through if this client cannot make one.
	local ok, filter = pcall(function()
		local f = Instance.new("AudioFilter")
		f.Name = "Underwater"
		f.FilterType = Enum.AudioFilterType.Lowpass12dB
		f.Frequency = 600
		f.Bypass = true
		return f
	end)
	-- DUCKED, last of all: everything above lowered for a moment so a
	-- voice can be heard over it (Sounds.Duck; a voice itself plays
	-- outside this graph and is never lowered).
	local out = deviceOut
	local okD, fader = pcall(function()
		local f = Instance.new("AudioFader")
		f.Name = "Duck"
		f.Volume = 1
		return f
	end)
	if okD and fader then
		fader.Parent = graph
		wire(fader, deviceOut)
		duckFader = fader
		out = fader
	end
	if ok and filter then
		underwater = filter
		underwater.Parent = graph
		wire(heard, underwater)
		wire(underwater, out)
	else
		wire(heard, out)
	end

	-- ---- body emitter ----
	-- Parked on the Camera until the body exists, so the wiring below can be
	-- done once and never touched again -- Update just reparents the
	-- attachment when State.playerBody shows up.
	emitterAtt = Instance.new("Attachment")
	emitterAtt.Name = "GlacierAudioSource"
	emitterAtt.Parent = Workspace.CurrentCamera

	emitter = Instance.new("AudioEmitter")
	emitter.Name = "Emitter"
	emitter.AudioInteractionGroup = "Default"
	trySet(emitter, "AcousticSimulationEnabled", Config.snd_acousticSim ~= false)
	-- Short curve: these are your own sounds, they shouldn't fall off with
	-- distance in any meaningful way, but the emitter still needs a curve.
	emitter:SetDistanceAttenuation({[0] = 1, [20] = 1, [60] = 0})
	emitter.Parent = emitterAtt

	for i = 1, POOL_SIZE do
		local p = Instance.new("AudioPlayer")
		p.Name = "MoveSfx" .. i
		p.Volume = 1
		p.Parent = graph
		wire(p, emitter)
		pool[i] = p
	end

	-- ---- world emitters ----
	-- One anchor part hosting every world attachment. CanQuery is off so it
	-- never shows up in a Blockcast sweep; AudioCanCollide is off so it never
	-- occludes anything.
	anchor = Instance.new("Part")
	anchor.Name = "GlacierAudioAnchors"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.1, 0.1, 0.1)
	anchor.CFrame = CFrame.new()  -- identity, so Attachment.Position IS world
	trySet(anchor, "AudioCanCollide", false)
	anchor.Parent = Workspace

	for i = 1, WORLD_POOL_SIZE do
		local att = Instance.new("Attachment")
		att.Name = "World" .. i
		att.Parent = anchor

		local em = Instance.new("AudioEmitter")
		em.Name = "Emitter"
		em.AudioInteractionGroup = "Default"
		trySet(em, "AcousticSimulationEnabled", Config.snd_acousticSim ~= false)
		em:SetDistanceAttenuation(curveFor(90))
		em.Parent = att

		local p = Instance.new("AudioPlayer")
		p.Name = "WorldSfx" .. i
		p.Volume = 1
		p.Parent = graph

		-- Player -> its equalizer -> muffle -> echo -> emitter (Player/
		-- SoundSpace), each bypassed until a sound needs it; straight through
		-- if this client cannot make them.
		local okFx, lowpass, echo, eq = pcall(function()
			local f = Instance.new("AudioFilter")
			f.Name = "Muffle" .. i
			f.FilterType = Enum.AudioFilterType.Lowpass12dB
			f.Frequency = 20000
			f.Bypass = true
			local e = Instance.new("AudioEcho")
			e.Name = "Echo" .. i
			e.Bypass = true
			local q = Instance.new("AudioEqualizer")
			q.Name = "Eq" .. i
			q.Bypass = true
			return f, e, q
		end)
		if okFx and lowpass and echo and eq then
			eq.Parent = graph
			lowpass.Parent = graph
			echo.Parent = graph
			wire(p, eq)
			wire(eq, lowpass)
			wire(lowpass, echo)
			wire(echo, em)
		else
			lowpass, echo, eq = nil, nil, nil
			wire(p, em)
		end

		worldPool[i] = {att = att, emitter = em, player = p, range = 90, filter = lowpass, echo = echo, eq = eq}
	end

	-- ---- relay receiver ----
	remote = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("SoundFX", 10)
	if remote then
		remote.OnClientEvent:Connect(function(kind, ...)
			if kind == "shot" then
				-- Someone else's -- a player's, an NPC's: a gunshot or a
				-- reload follows your Weapons volume, as your own does.
				local key, position, pitch, volScale = ...
				if Sounds.IsWeaponKey(key) then
					volScale = (tonumber(volScale) or 1) * (tonumber(Config.cl_weaponVolume) or 1)
						* Sounds.WeaponVolumeScale(key)
				end
				Sounds.PlayAt(key, position, pitch, volScale)
			elseif kind == "loop" then
				Sounds.OnRemoteLoop(...)
			end
		end)
	else
		warn("[Sounds] SoundFX remote missing -- relayed audio disabled")
	end

	Players.PlayerRemoving:Connect(function(plr)
		Sounds.DropRemote(plr.UserId)
	end)
end

--------------------------------------------------------------------
-- LOOPS
--------------------------------------------------------------------
-- A looping sound is a STATE, not an event: "my feet are making this sound,
-- at this pitch, until I say otherwise". Sent as events -- one "play" per
-- stride -- a looping walking track was started from the top every few
-- studs, so everyone else heard a pile of overlapping copies of it.
--
-- So loops go over the wire as state, on the same unreliable remote:
-- SetLoop(channel, key, pitch, volScale), key nil to stop, sent when it
-- changes and again every LOOP_KEEPALIVE while it plays. Unreliable means any
-- one packet can be lost, so nothing depends on one: a lost start is repaired
-- by the next keepalive, a lost stop by the receiver timing the loop out
-- (LOOP_TIMEOUT) -- a loop cannot be left stuck on. Every packet carries a
-- sequence number, so one that arrives late cannot undo a newer one.
--
-- A receiver plays it from an emitter on the sender's puppet, so the sound
-- moves with them between packets instead of sitting where they last were.
-- A key is a loop when its SoundKeys def says `loop = true`.

local LOOP_KEEPALIVE = 0.5   -- re-sent this often while it plays
local LOOP_TIMEOUT   = 1.5   -- a receiver stops a loop it has not heard about for this long
local LOOP_MIN_GAP   = 0.1   -- pitch and volume changes go out at most this often

local localLoops = {}    -- [channel] = { player, sent = { key, pitch, vol, t, repeatStop } }
local remoteLoops = {}   -- [userId] = { [channel] = { key, pitch, vol, seq, heard, player, att, emitter, wire, range } }
local loopSeq = 0

local function sendLoop(channel, key, pitch, vol)
	if not remote or Config.snd_broadcast == false then return end
	loopSeq += 1
	-- false, not nil, for "stopped": a nil in the middle of a remote's
	-- arguments is not something to depend on.
	remote:FireServer("loop", channel, key or false, pitch, vol, loopSeq)
end

local function localLoop(channel)
	local loop = localLoops[channel]
	if not loop then
		local p = Instance.new("AudioPlayer")
		p.Name = "Loop_" .. channel
		p.Looping = true
		p.Volume = 0
		p.Parent = graph
		wire(p, emitter)
		loop = { player = p, sent = {} }
		localLoops[channel] = loop
	end
	return loop
end

-- What one of YOUR looping sounds is doing now: `key` from SoundKeys (nil to
-- stop), its `pitch`, and `volScale` 0..1 -- the part of its loudness other
-- players should hear too. `gain` is your own mix of it (cl_footstepVolume
-- for feet) and stays here. Call it every frame with the current answer; it
-- decides what is worth sending.
function Sounds.SetLoop(channel, key, pitch, volScale, gain)
	if not graph then return end
	local loop = localLoop(channel)

	local asset, def = resolveKey(key)
	if not asset then key = nil end
	-- Wide: a floor's track can be tuned well over 2 (salt, snow: 2.5).
	pitch = math.clamp(pitch or 1, 0.25, 4)
	volScale = math.clamp(volScale or 1, 0, 1)

	-- What you hear.
	local p = loop.player
	if key and Config.cl_soundsEnabled ~= false then
		if p.Asset ~= asset then
			p.Asset = asset
			p.TimePosition = 0
		end
		SoundClock.Set(p, pitch)
		p.Volume = math.clamp(volScale * (gain or def.volume) * (Config.volume or 1), 0, 10)
		if not p.IsPlaying then p:Play() end
	elseif p.IsPlaying then
		p:Stop()
	end

	-- What everyone else is told.
	local now = os.clock()
	local sent = loop.sent
	if key ~= sent.key then
		sendLoop(channel, key, pitch, volScale)
		sent.key, sent.pitch, sent.vol, sent.t = key, pitch, volScale, now
		-- A stop goes out twice: losing both is the only way a receiver ends
		-- up waiting for its timeout.
		sent.repeatStop = (key == nil) and now + 0.25 or nil
	elseif key then
		local changed = math.abs(pitch - sent.pitch) > 0.05 or math.abs(volScale - sent.vol) > 0.1
		if (changed and now - sent.t >= LOOP_MIN_GAP) or now - sent.t >= LOOP_KEEPALIVE then
			sendLoop(channel, key, pitch, volScale)
			sent.pitch, sent.vol, sent.t = pitch, volScale, now
		end
	elseif sent.repeatStop and now >= sent.repeatStop then
		sendLoop(channel, nil, 1, 0)
		sent.repeatStop = nil
	end
end

-- Where another player's loop plays from: their feet, on the puppet this
-- client draws them with, or the hull while there is no puppet.
local function anchorFor(userId)
	local body = Workspace:FindFirstChild(userId .. "RawBody")
	if not body then return nil end
	local puppet = body:FindFirstChild("Puppet")
	local root = puppet and puppet.PrimaryPart
	if root then return root, Vector3.new(0, -2.5, 0) end
	return body, Vector3.new(0, -body.Size.Y * 0.5 + 0.2, 0)
end

-- Rebuilt rather than assumed: a respawn destroys the puppet, and the
-- attachment and emitter with it.
local function placeRemote(loop, userId, def)
	local anchor, offset = anchorFor(userId)
	if not anchor then return false end

	if not (loop.att and loop.att.Parent) then
		local att = Instance.new("Attachment")
		att.Name = "GlacierLoop"
		local em = Instance.new("AudioEmitter")
		em.Name = "Emitter"
		em.AudioInteractionGroup = "Default"
		trySet(em, "AcousticSimulationEnabled", Config.snd_acousticSim ~= false)
		em.Parent = att
		loop.att, loop.emitter, loop.range = att, em, nil

		if not loop.player then
			local p = Instance.new("AudioPlayer")
			p.Name = "RemoteLoop" .. userId
			p.Looping = true
			p.Volume = 0
			p.Parent = graph
			loop.player = p
		end
		-- The old wire, if any, points at the emitter that was destroyed.
		if loop.wire then loop.wire:Destroy() end
		loop.wire = wire(loop.player, em)
	end

	if loop.att.Parent ~= anchor then loop.att.Parent = anchor end
	loop.att.Position = offset
	if loop.range ~= def.range then
		loop.emitter:SetDistanceAttenuation(curveFor(def.range))
		loop.range = def.range
	end
	return true
end

local function applyRemote(userId, loop)
	local asset, def = resolveKey(loop.key)
	if not asset or Config.cl_soundsEnabled == false or not placeRemote(loop, userId, def) then
		if loop.player and loop.player.IsPlaying then loop.player:Stop() end
		return
	end

	local p = loop.player
	if p.Asset ~= asset then
		p.Asset = asset
		p.TimePosition = 0
	end
	SoundClock.Set(p, math.clamp(loop.pitch, 0.25, 4))
	-- Someone's held weapon's loop (a minigun's spin) follows your Weapons volume.
	local weaponScale = (loop.channel == "weapon" or Sounds.IsWeaponKey(loop.key))
		and (tonumber(Config.cl_weaponVolume) or 1) or 1
	p.Volume = math.clamp(def.volume * loop.vol * weaponScale * (Config.volume or 1), 0, 10)
	if not p.IsPlaying then p:Play() end
end

-- From the relay: another player's loop state, by channel.
function Sounds.OnRemoteLoop(userId, channel, key, pitch, vol, seq)
	if type(userId) ~= "number" or type(channel) ~= "string" then return end
	seq = tonumber(seq) or 0

	local loops = remoteLoops[userId]
	if not loops then
		loops = {}
		remoteLoops[userId] = loops
	end
	local loop = loops[channel]
	if not loop then
		loop = { seq = -math.huge, heard = 0, channel = channel }
		loops[channel] = loop
	end

	-- Late and superseded -- unless the loop had gone quiet, in which case a
	-- low number is a sender that started counting again, not an old packet.
	local now = os.clock()
	if seq <= loop.seq and now - loop.heard < LOOP_TIMEOUT then return end

	loop.seq = seq
	loop.heard = now
	loop.key = SoundKeys.Get(key) and key or nil
	loop.pitch = tonumber(loop.key and pitch) or 1
	loop.vol = math.clamp(tonumber(vol) or 1, 0, 1)
	applyRemote(userId, loop)
end

function Sounds.DropRemote(userId)
	local loops = remoteLoops[userId]
	if not loops then return end
	for _, loop in pairs(loops) do
		if loop.player then loop.player:Destroy() end
		if loop.att then loop.att:Destroy() end
	end
	remoteLoops[userId] = nil
end

-- Every frame: time out the loops nobody stopped, and keep the rest on
-- their owner's current puppet.
local function updateRemoteLoops()
	local now = os.clock()
	for userId, loops in pairs(remoteLoops) do
		for _, loop in pairs(loops) do
			if loop.key and now - loop.heard > LOOP_TIMEOUT then
				loop.key = nil
			end
			if loop.key then
				applyRemote(userId, loop)
			elseif loop.player and loop.player.IsPlaying then
				loop.player:Stop()
			end
		end
	end
end

--------------------------------------------------------------------
-- NPC FEET
--------------------------------------------------------------------
-- An NPC's steps are this client's own work: it draws the NPC (Player's
-- updateRemotePuppets calls NPCStep each frame), so it knows how fast it
-- goes and what it walks on, and nothing is sent. The same tracks as a
-- player's (SoundKeys.MaterialSteps), from its feet, paced by its speed;
-- quicker and louder past a player's run (a sprint). Off with
-- cl_npcFootsteps 0.
local npcSteps = {}   -- [puppet] = { pos, speed, material, castAt, seen, att, emitter, wire, player, range }
local npcRay = RaycastParams.new()
npcRay.FilterType = Enum.RaycastFilterType.Exclude
npcRay.IgnoreWater = true

local function dropNpcSteps(puppet)
	local st = npcSteps[puppet]
	if not st then return end
	if st.player then st.player:Destroy() end
	if st.att then st.att:Destroy() end
	npcSteps[puppet] = nil
end

-- The furthest any step carries (SoundKeys; metal, at a sprint): an NPC beyond
-- it is not asked about.
Sounds.STEPS_HEARD = 0
for key, def in pairs(SoundKeys.Defs) do
	if string.sub(key, 1, 5) == "step_" then
		Sounds.STEPS_HEARD = math.max(Sounds.STEPS_HEARD, tonumber(def.range) or 0)
	end
end

-- `position` is where the NPC's root is drawn this frame; `dt` the real
-- time since the last.
function Sounds.NPCStep(puppet, position, dt)
	if not graph or typeof(puppet) ~= "Instance" or typeof(position) ~= "Vector3" then return end
	if not dt or dt <= 0 then return end
	local st = npcSteps[puppet]
	if not st then
		st = { speed = 0 }
		npcSteps[puppet] = st
	end
	local now = os.clock()
	st.seen = now
	local last = st.pos
	st.pos = position
	if not last then return end

	-- Its drawn speed, in game units (slow motion draws it slower).
	local flat = Vector3.new(position.X - last.X, 0, position.Z - last.Z).Magnitude / dt
	flat /= math.max(State.timeScale or 1, 0.05)
	-- Carried by a conveyor is not walking: what it does more than the belt.
	if st.belt then
		local v = Vector3.new(position.X - last.X, 0, position.Z - last.Z) / dt / math.max(State.timeScale or 1, 0.05) - st.belt
		flat = math.min(flat, v.Magnitude)
	end
	st.speed += (math.min(flat, 100) - st.speed) * (1 - math.exp(-10 * dt))

	-- What it stands on: a short cast down from the root, a few times a
	-- second. Nothing under it (a jump, a fall): no steps.
	if not st.castAt or now - st.castAt > 0.25 then
		st.castAt = now
		npcRay.FilterDescendantsInstances = { puppet }
		local hit = Workspace:Raycast(position, Vector3.new(0, -6, 0), npcRay)
		st.material = hit and hit.Material or nil
		local belt, slips = nil, nil
		if hit then belt, slips = Conveyors.Of(hit.Instance, hit.Normal) end
		if slips then st.material = nil end   -- (nobody walks down a slide)
		st.belt = belt and Vector3.new(belt.X, 0, belt.Z) or nil
	end

	local run = Config.sv_maxspeed or 20
	local key = (st.material and st.speed > 1.5)
		and SoundKeys.StepFor(st.material, st.speed > run * 1.08) or nil
	local asset, def = resolveKey(key)
	local root = puppet.PrimaryPart
	if not asset or not root or Config.cl_soundsEnabled == false or Config.cl_npcFootsteps == false then
		if st.player and st.player.IsPlaying then st.player:Stop() end
		return
	end

	-- At its feet, on its root; rebuilt if the root was.
	if not (st.att and st.att.Parent == root) then
		if st.att then st.att:Destroy() end
		local att = Instance.new("Attachment")
		att.Name = "GlacierNPCSteps"
		att.Position = Vector3.new(0, -2.5, 0)
		local em = Instance.new("AudioEmitter")
		em.Name = "Emitter"
		em.AudioInteractionGroup = "Default"
		trySet(em, "AcousticSimulationEnabled", Config.snd_acousticSim ~= false)
		em.Parent = att
		att.Parent = root
		st.att, st.emitter, st.range = att, em, nil
		if not st.player then
			local p = Instance.new("AudioPlayer")
			p.Name = "NPCSteps"
			p.Looping = true
			p.Volume = 0
			p.Parent = graph
			st.player = p
		end
		if st.wire then st.wire:Destroy() end
		st.wire = wire(st.player, em)
	end
	if st.range ~= def.range then
		st.emitter:SetDistanceAttenuation(curveFor(def.range))
		st.range = def.range
	end

	local p = st.player
	if p.Asset ~= asset then
		p.Asset = asset
		p.TimePosition = 0
	end
	local ratio = st.speed / run
	SoundClock.Set(p, math.clamp((0.75 + ratio * 0.25) * (def.rate or 1), 0.25, 4))
	p.Volume = math.clamp(def.volume * math.clamp(ratio, 0.3, 1) * (Config.volume or 1), 0, 10)
	if not p.IsPlaying then p:Play() end
end

-- Every frame: quiet the NPCs no longer drawn (dead, out of the stream),
-- and let go of the ones that are gone.
local function sweepNpcSteps()
	local now = os.clock()
	local playing = 0
	for _, st in pairs(npcSteps) do
		if st.player and st.player.IsPlaying then playing += 1 end
	end
	State.dbgNpcSteps = playing   -- the debug HUD's count
	for puppet, st in pairs(npcSteps) do
		if not puppet.Parent then
			dropNpcSteps(puppet)
		elseif now - (st.seen or 0) > 0.25 then
			if st.player and st.player.IsPlaying then st.player:Stop() end
			st.pos = nil
			st.speed = 0
		end
	end
end

--------------------------------------------------------------------
-- UPDATE
--------------------------------------------------------------------
-- Falls back to these when the weapon doesn't define its own.
local DEFAULT_WEAPON_SOUNDS = {
	DryFire = { id = "rbxasset://sounds/action_get_up.mp3", volume = 0.3, pitch = 2.0 },
}

local function weaponSound(kind)
	local s = State.currentWeaponStats
	local def = s and s.sounds and s.sounds[kind]
	return def or DEFAULT_WEAPON_SOUNDS[kind]
end

-- A HELD weapon sound: one that may have to stop before it ends -- a
-- charge's wind-up (sounds.ChargeStart), cut off when the trigger is let go
-- early or the shot goes. Heard by others too when it has a netKey (theirs
-- plays out). One at a time.
local held = nil   -- { player, asset }

function Sounds.StopHeld()
	local h = held
	held = nil
	-- Only if that pooled player is still playing it, not something since.
	if h and h.player and h.player.Asset == h.asset then
		pcall(function() h.player:Stop() end)
	end
end

-- YOUR RELOAD'S SOUND, cut off with the reload (Weapons.CancelReload): what is
-- playing of it, and any of it waiting to. Others hear theirs out.
local reloadSound = nil   -- { player, asset }

function Sounds.StopReload()
	for i = #queue, 1, -1 do
		local e = queue[i]
		if e.kind == "weapon" and tostring(e.value):find("^Reload") then table.remove(queue, i) end
	end
	local r = reloadSound
	reloadSound = nil
	if r and r.player.Asset == r.asset then
		pcall(function() r.player:Stop() end)
	end
end

function Sounds.HoldWeapon(kind)
	Sounds.StopHeld()
	local def = weaponSound(kind)
	if not def then return end
	local var = def.pitchVar or 0
	local pitch = (def.pitch or 1) + (math.random() - 0.5) * 2 * var
	local p = play(def.id, (def.volume or 0.5) * (Config.cl_weaponVolume or 1), pitch)
	if p then held = { player = p, asset = p.Asset } end
	local netKey = SoundKeys.NetKeyFor(State.currentWeaponStats, kind)
	if not netKey and def.netKey and SoundKeys.Get(def.netKey) then netKey = def.netKey end
	if netKey then Sounds.Broadcast(netKey, feetPos(), pitch, 1) end
end

-- Keeps the ear on the current Camera and the mouth on the current body.
-- Both can be swapped at runtime (respawn, spectate), so this is checked
-- rather than bound once.
local function followBody()
	local cam = Workspace.CurrentCamera
	if listener and cam and listener.Parent ~= cam then
		listener.Parent = cam
	end

	local body = State.playerBody
	if body and emitterAtt.Parent ~= body then
		emitterAtt.Parent = body
		-- Your own collision hull would otherwise occlude your own footsteps.
		trySet(body, "AudioCanCollide", false)
	end
	if body then
		emitterAtt.Position = Vector3.new(0, -body.Size.Y * 0.5 + 0.2, 0)
	end
end

local function crouchScale()
	return (State.isCrouching or State.isProne) and 0.4 or 1
end


function Sounds.Update(deltaTime)
	--print("SND update, pool:", pool[1] ~= nil, "queued:", #queue)
	if not pool[1] then return end

	followBody()
	sweepNpcSteps()
	-- The room round you, for the reverb on all you hear (Player/SoundSpace).
	SoundSpace.Update(deltaTime, earPos())
	applyMuffle()
	applyDuck(deltaTime)

	local vel = State.velocity or Vector3.zero
	local speed = Vector3.new(vel.X, 0, vel.Z).Magnitude
	-- Not a number, endless, or absurd: no steps at all. The stride loop
	-- below counts strides covered, and an endless speed never ran out.
	if not (speed < 1e4) then speed = 0 end

	-- ---- discrete events ----
	for _, e in ipairs(queue) do
		if e.kind == "jump" then
			local pitch = 0.95 + math.random() * 0.1
			play(select(1, pickSample("jump")), Config.cl_jumpVolume or 0.5, pitch)
			Sounds.Broadcast("jump", e.pos, pitch, 1)

		elseif e.kind == "splash" then
			-- Into water: louder the harder you went in.
			local t = math.clamp(math.abs(e.value or 0) / 40, 0.3, 1)
			local id, def = pickSample("splash")
			if id then
				local pitch = 0.9 + math.random() * 0.2
				play(id, def.volume * t * (Config.cl_landVolume or 0.6) / 0.6, pitch)
				Sounds.Broadcast("splash", e.pos, pitch, t)
			end

		elseif e.kind == "land" then

			-- Scale with impact so a hop off a kerb and a long fall differ.
			local impact = math.abs(e.value or 0)
			local ref = Config.sv_jump_impulse
			local t = math.clamp(impact / (ref * 2), 0, 1)
			if impact > ref * 0.3 then
				local pitch = 1.1 - t * 0.3
				local id = select(1, pickSample("land"))
				play(id, (Config.cl_landVolume or 0.6) * (0.3 + t), pitch)
				Sounds.Broadcast("land", e.pos, pitch, 0.3 + t)
			end
			-- A landing that hurts: the fall-damage sound as well, for you and
			-- for anyone near. The same test Physics uses to report the damage
			-- (over sv_falldamage_safe, fall damage on), so it sounds exactly
			-- when health is taken -- predicted here rather than waiting a
			-- round trip for the server to say so, as Source does it.
			if Config.sv_falldamage ~= false and (tonumber(Config.sv_falldamage_scale) or 1) > 0
				and impact > (tonumber(Config.sv_falldamage_safe) or 52.7) then
				local id, def = pickSample("falldamage")
				if id then
					local pitch = 0.95 + math.random() * 0.1
					play(id, def.volume * (Config.cl_falldamageVolume or 1), pitch)
					Sounds.Broadcast("falldamage", e.pos, pitch, 1)
				end
			end
			-- A landing resets the stride so the next footstep isn't
			-- immediate -- otherwise landing mid-stride double-taps.
			strideAccum = 0

		elseif e.kind == "weapon" then
			local def = weaponSound(e.value)
			if def then
				local var = def.pitchVar or 0
				local pitch = ((def.pitch or 1) + (math.random() - 0.5) * 2 * var)
					* math.clamp(tonumber(e.speed) or 1, 0.25, 4)
				local p = play(def.id, (def.volume or 0.5) * (Config.cl_weaponVolume or 1), pitch)
				if p and tostring(e.value):find("^Reload") then reloadSound = { player = p, asset = p.Asset } end
				-- Others hear it by its key, at its full range rather than the
				-- viewmodel's close mix: the module's netKey, else the one the
				-- weapon's own sound is given (SoundKeys.NetKeyFor).
				local netKey = SoundKeys.NetKeyFor(State.currentWeaponStats, e.value)
				if not netKey and def.netKey and SoundKeys.Get(def.netKey) then netKey = def.netKey end
				if netKey then
					Sounds.Broadcast(netKey, e.pos, pitch, 1)
				end
			end
		end
	end
	table.clear(queue)

	-- ---- ladder ----
	-- A rung every LADDER_STEP of climbing, in place of steps (and of the
	-- stroke: a ladder in the water is climbed). Measured as distance at
	-- the climb speed, so the rungs keep time with how fast you go; the
	-- first sounds as soon as you move.
	if State.onLadder and not State.inVehicle then
		strideAccum = 0
		Sounds.SetLoop("steps", nil)
		local v = (State.velocity or Vector3.zero).Magnitude
		if v > 1 then
			ladderAccum -= v * deltaTime
			if ladderAccum <= 0 then
				ladderAccum = math.max(ladderAccum + (Config.mv_ladderClimbSpeed or 18.2) * LADDER_STEP, 0)
				local id, def = pickSample("ladder")
				if id then
					local pitch = 0.95 + math.random() * 0.1
					play(id, def.volume * (Config.cl_footstepVolume or 0.5) / 0.5, pitch)
					Sounds.Broadcast("ladder", feetPos(), pitch, 1)
				end
			end
		else
			ladderAccum = 0
		end
		updateRemoteLoops()
		return
	end
	ladderAccum = 0

	-- ---- swimming ----
	-- Waist-deep or more (Physics: State.waterLevel): the stroke, looped
	-- while you move through the water -- up, down or across -- in place of
	-- steps, and quicker the faster you go.
	if (State.waterLevel or 0) >= 2 and not State.inVehicle then
		strideAccum = 0
		local v = (State.velocity or Vector3.zero).Magnitude
		if v > 1.5 and SoundKeys.Defs.swim then
			Sounds.SetLoop("steps", "swim", 0.9 + math.clamp(v / 20, 0, 1) * 0.2,
				math.clamp(v / 15, 0.4, 1), Config.cl_footstepVolume or 0.5)
		else
			Sounds.SetLoop("steps", nil)
		end
		updateRemoteLoops()
		return
	end

	-- ---- footsteps ----
	-- The def decides how feet sound, because it is a property of the ASSET:
	-- a walking TRACK (loop = true) is one loop pitched to the pace, and is
	-- networked as a loop; single STEPS are one sample per stride, here and
	-- for everyone else. Playing either the other way round is wrong both
	-- ways -- a looped step sample machine-guns, a track restarted per
	-- stride piles up on itself.
	-- SPRINTING has keys of its own (SoundKeys, step_*_sprint): louder, heard
	-- further, a quicker stride. Off with sv_sprintsteps 0, and only on a real
	-- sprint (Physics says so) -- not a fast slide or a fall.
	local sprinting = State.isSprinting == true and Config.sv_sprintsteps ~= false
	local key = SoundKeys.StepFor(State.groundMaterial, sprinting)
	local _, def, playsAs = resolveKey(key)   -- the track that will play: its fallback's, if its own is dead
	-- For the debug HUD: the floor's key, and what plays in its place.
	State.dbgStepKey = key
	State.dbgStepPlays = playsAs
	local body = State.playerBody
	local moving = body ~= nil and body.Parent ~= nil and not State.inVehicle
		and State.isGrounded and speed > 1 and not State.sliding
	local silent = Config.cl_silentCrouch
		and (State.isCrouching or State.isProne or State.isWalking)
	local volScale = math.clamp(speed / Config.sv_maxspeed, 0.3, 1) * crouchScale()
	-- Your own mix: the key's volume (as tuned per floor, SoundKeys), at
	-- cl_footstepVolume's default 0.5 exactly that.
	local gain = ((Config.cl_footstepVolume or 0.5) / 0.5) * ((def and def.volume) or 0.5)

	if def and def.loop then
		strideAccum = 0
		if moving and not silent then
			-- Pitch tracks speed so the stride rate matches how fast you
			-- move; a sprint key's `rate` quickens it on top.
			-- At a full run the key's own pace (its `rate`, the Sound's
			-- PlaybackSpeed it was tuned at), slower as you walk slower.
			local ratio = (speed / Config.sv_maxspeed) * (Config.cl_footstepRatio or 1)
			Sounds.SetLoop("steps", key, (0.75 + ratio * 0.25) * (def.rate or 1), volScale, gain)
		else
			Sounds.SetLoop("steps", nil)
		end
	else
		Sounds.SetLoop("steps", nil)
		if moving then
			-- Distance-based, like GoldSrc: the interval falls out of speed
			-- rather than being a timer, so steps stay in time at any pace.
			strideAccum += speed * deltaTime
			-- A sprint's stride is shorter for its pace: quicker steps.
			local strideLen = math.max((tonumber(Config.cl_strideLength) or 4.5) / ((def and def.rate) or 1), 0.25)
			-- Two steps a frame at most: a teleport or a hitch is not a
			-- drum roll of footsteps.
			if strideAccum > strideLen * 2 then strideAccum = strideLen * 2 end
			while strideAccum >= strideLen do
				strideAccum -= strideLen
				if not silent then
					local pitch = 0.9 + math.random() * 0.2
					play(select(1, pickSample(key)), volScale * gain, pitch)
					Sounds.Broadcast(key, feetPos(), pitch, volScale)
				end
			end
		else
			strideAccum = 0
		end
	end

	updateRemoteLoops()
end

return Sounds