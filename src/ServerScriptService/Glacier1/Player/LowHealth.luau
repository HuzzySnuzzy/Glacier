-- ModuleScript: Player/LowHealth
--
-- HURT, ON YOUR SCREEN.
--
--   EVERY HIT   the edges of the screen flash red, as much as the hit took
--               from you -- a scratch barely, half your health hard.
--   LOW HEALTH  below cl_lowhealth_at of your health, the edges go dark
--               red and pulse with a heartbeat that quickens as you near
--               death; the colour drains out of the world and what you hear
--               goes muffled. It eases away as you heal.
--
-- The heartbeat is heard only with an id in SoundKeys' `heartbeat` (none
-- ships: paste one in); the pulse on screen keeps time without it.
--
--   cl_lowhealth        0..2: how strong all of it is (1; 0 off)
--   cl_lowhealth_at     the share of your health it starts below (0.4)
--   cl_lowhealth_sound  the heartbeat and the muffling (on)
--
-- Drawn under the HUD, so your health stays readable through it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local SoundKeys = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("SoundKeys"))
local State = require(script.Parent.State)
local Sounds = require(script.Parent.Sounds)
local SoundClock = require(script.Parent:WaitForChild("SoundClock"))
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))

local LowHealth = {}

local plr = Players.LocalPlayer

local EDGE = Color3.fromRGB(120, 0, 6)
local FLASH = Color3.fromRGB(190, 10, 10)
local SLOW_BEAT, FAST_BEAT = 1.05, 0.42    -- seconds between beats, at the threshold and near death
local EASE = 3                             -- how fast the low-health level follows your health, per second

local gui, edges, cc
local level = 0          -- 0..1, eased: how low you are
local flash = 0          -- 0..1, the last hit's flash, fading
local lastHp, lastPuppet = nil, nil
local beatPhase = 0
local lastBeatAt = 0
local heart = nil

local function strength()
	return math.clamp(tonumber(Config.Values.cl_lowhealth) or 1, 0, 2)
end

-- Four bands, one along each edge, each fading toward the middle; where
-- two meet, the corner is darker still -- a vignette from plain frames.
local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "GlacierLowHealth"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = -4          -- under the HUD (1), over the flares (-10)
	gui.Enabled = false
	gui.Parent = plr:WaitForChild("PlayerGui")

	edges = {}
	local SIDES = {
		{ anchor = Vector2.new(0.5, 0), pos = UDim2.fromScale(0.5, 0), rot = 90 },   -- top
		{ anchor = Vector2.new(0.5, 1), pos = UDim2.fromScale(0.5, 1), rot = -90 },  -- bottom
		{ anchor = Vector2.new(0, 0.5), pos = UDim2.fromScale(0, 0.5), rot = 0 },    -- left
		{ anchor = Vector2.new(1, 0.5), pos = UDim2.fromScale(1, 0.5), rot = 180 },  -- right
	}
	for i, side in ipairs(SIDES) do
		local f = Instance.new("Frame")
		f.Name = "Edge" .. i
		f.AnchorPoint = side.anchor
		f.Position = side.pos
		f.BorderSizePixel = 0
		f.BackgroundColor3 = EDGE
		f.BackgroundTransparency = 0
		local g = Instance.new("UIGradient")
		g.Rotation = side.rot
		g.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.35, 0.55),
			NumberSequenceKeypoint.new(1, 1),
		})
		g.Parent = f
		f.Parent = gui
		edges[i] = { frame = f, vertical = i <= 2 }
	end
end

local function heartSound()
	if Config.Values.cl_lowhealth_sound == false then return nil end
	local def = SoundKeys.Defs and SoundKeys.Defs.heartbeat
	local id = def and def.ids and def.ids[1]
	if not id then return nil end
	if not heart then
		heart = Instance.new("Sound")
		heart.Name = "GlacierHeartbeat"
		heart.Parent = SoundService
	end
	if heart.SoundId ~= id then heart.SoundId = id end
	heart.Looped = def.loop == true
	heart.Volume = tonumber(def.volume) or 0.6
	return heart, def.loop == true
end

-- 0..1 at time `t` into a beat: lub, then dub a little after.
local function pulseAt(t, period)
	local lub = math.exp(-((t - 0.06) / 0.07) ^ 2)
	local dub = 0.7 * math.exp(-((t - 0.06 - math.min(0.24, period * 0.3)) / 0.07) ^ 2)
	return math.min(lub + dub, 1)
end

local function hide()
	if gui then gui.Enabled = false end
	if cc then cc.Enabled = false end
	if heart and heart.IsPlaying then heart:Stop() end
	pcall(Sounds.SetMuffle, 0)
end

function LowHealth.Update(dt)
	dt = math.max(dt or 0, 0)
	local k = strength()
	local puppet = State.playerPuppet
	local alive = State.playerBody ~= nil and puppet ~= nil and puppet.Parent ~= nil
		and puppet:GetAttribute("Dead") ~= true
	if k <= 0 or not alive then
		level, flash, lastHp, lastPuppet = 0, 0, nil, nil
		hide()
		return
	end
	if not gui then build() end

	local hp = tonumber(puppet:GetAttribute("Health")) or 100
	local maxHp = math.max(tonumber(puppet:GetAttribute("MaxHealth")) or 100, 1)
	-- A hit: the edges flash, as much as it took from you.
	if puppet == lastPuppet and lastHp and hp < lastHp - 0.5 then
		flash = math.min(flash + math.clamp((lastHp - hp) / maxHp * 2.2, 0.25, 1), 1)
	end
	lastHp, lastPuppet = hp, puppet
	flash = math.max(flash - dt * 2.2, 0)

	local at = math.clamp(tonumber(Config.Values.cl_lowhealth_at) or 0.4, 0.05, 0.95)
	local want = math.clamp(1 - (hp / maxHp) / at, 0, 1)
	level += (want - level) * math.min(1, EASE * dt)
	if level < 1e-3 and flash < 1e-3 then
		hide()
		return
	end

	-- THE HEARTBEAT, quicker the lower you are: a looping one (SoundKeys'
	-- heartbeat, loop) plays all the while, louder and quicker the lower; a
	-- single beat is played once a beat.
	local period = SLOW_BEAT + (FAST_BEAT - SLOW_BEAT) * level
	beatPhase += GameClock.Delta(dt) / period   -- (slower in slow motion, with its sound)
	local now = os.clock()
	local loopSound, looping = nil, false
	if SoundKeys.Defs.heartbeat and SoundKeys.Defs.heartbeat.loop then loopSound, looping = heartSound() end
	if looping and loopSound then
		if level > 0.05 then
			SoundClock.Set(loopSound, 1 + 0.25 * level)
			loopSound.Volume = (tonumber(SoundKeys.Defs.heartbeat.volume) or 0.6) * math.min(level * 1.5, 1)
			if not loopSound.IsPlaying then loopSound:Play() end
		elseif loopSound.IsPlaying then
			loopSound:Stop()
		end
	end
	if beatPhase >= 1 then
		beatPhase -= math.floor(beatPhase)
		if level > 0.05 and now - lastBeatAt > 0.3 and not looping then
			lastBeatAt = now
			local sound = heartSound()
			if sound then
				SoundClock.Set(sound, 1 + 0.25 * level)
				sound.Volume = (tonumber(SoundKeys.Defs.heartbeat.volume) or 0.6) * math.min(level * 1.5, 1)
				sound:Play()
			end
		end
	end
	local pulse = level > 0.02 and pulseAt(beatPhase * period, period) or 0

	-- THE EDGES: deeper and darker with how low you are, beating, and
	-- flashing bright red with a hit.
	local cam = Workspace.CurrentCamera
	local view = cam and cam.ViewportSize or Vector2.new(1280, 720)
	local depth = math.min(view.X, view.Y) * (0.16 + 0.16 * level + 0.06 * pulse * level + 0.08 * flash)
	local opacity = math.clamp((0.55 * level + 0.25 * pulse * level) * k + 0.7 * flash * math.min(k, 1), 0, 0.95)
	local colour = EDGE:Lerp(FLASH, math.clamp(flash * 1.2, 0, 1))
	for _, e in ipairs(edges) do
		if e.vertical then
			e.frame.Size = UDim2.new(1, 0, 0, depth)
		else
			e.frame.Size = UDim2.new(0, depth, 1, 0)
		end
		e.frame.BackgroundColor3 = colour
		e.frame.BackgroundTransparency = 1 - opacity
	end
	gui.Enabled = not State.menuOpen

	-- THE WORLD DRAINS: colour out, a little darker, as you near death.
	if cam then
		if not (cc and cc.Parent == cam) then
			if cc then cc:Destroy() end
			cc = Instance.new("ColorCorrectionEffect")
			cc.Name = "GlacierLowHealth"
			cc.Parent = cam
		end
		local d = level * math.min(k, 1.5)
		cc.Enabled = d > 1e-3
		cc.Saturation = -0.75 * d
		cc.Contrast = 0.08 * d
		cc.Brightness = -0.05 * d - 0.03 * pulse * d
		cc.TintColor = Color3.new(1, 1 - 0.12 * d, 1 - 0.12 * d)
	end

	-- WHAT YOU HEAR, muffled near the end.
	local muffle = Config.Values.cl_lowhealth_sound ~= false and math.clamp(level ^ 1.5 * 0.85 * k, 0, 0.9) or 0
	pcall(Sounds.SetMuffle, muffle)
end

return LowHealth
