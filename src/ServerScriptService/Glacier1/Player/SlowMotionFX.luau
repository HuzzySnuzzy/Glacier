-- ModuleScript: SlowMotionFX
-- Parent: Player
--
-- WHAT GOES WITH A SLOWED MOMENT on this screen (GlacierModules/SlowMotion:
-- the kill that wins it, the bomb, game over): the picture drains and hardens,
-- the view closes in a little, black bars come in for the biggest, and a low
-- hit sounds under it. All of it follows how slow the game is right now
-- (host_timescale), so it comes and goes with it.
--
-- The server says which moment it is (ReplicatedStorage's GlacierSlowMotion,
-- from TimeScaleServer). A time scale set by hand shows none of this.
--
-- cl_slowmo: how much of it, 0..2 (0 none; the slowing itself is the server's).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Config = require(Modules:WaitForChild("Config"))
local SlowMotion = require(Modules:WaitForChild("SlowMotion"))
local State = require(script.Parent.State)
local Sounds = require(script.Parent:WaitForChild("Sounds"))

local SlowMotionFX = {}

local FOLLOW = 16        -- how quickly the look follows the scale, a second
local BAR = 0.09         -- each bar, as a share of the screen's height
local SATURATION, CONTRAST = -0.5, 0.22

local level, push, bars = 0, 0, 0
local kindNow = nil
local cc, gui, top, bottom = nil, nil, nil, nil

local function ensure(cam)
	if not (cc and cc.Parent == cam) then
		if cc then cc:Destroy() end
		cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "GlacierSlowMotion"
		cc.Parent = cam
	end
	if not (gui and gui.Parent) then
		gui = Instance.new("ScreenGui")
		gui.Name = "GlacierSlowMotion"
		gui.IgnoreGuiInset = true
		gui.ResetOnSpawn = false
		gui.DisplayOrder = -10      -- under the HUD
		local function bar(y)
			local f = Instance.new("Frame")
			f.AnchorPoint = Vector2.new(0, y)
			f.Position = UDim2.fromScale(0, y)
			f.BackgroundColor3 = Color3.new(0, 0, 0)
			f.BorderSizePixel = 0
			f.Parent = gui
			return f
		end
		top, bottom = bar(0), bar(1)
		gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	end
end

-- Degrees the view closes in by, now (Visuals, Spectate).
function SlowMotionFX.Push() return push end

function SlowMotionFX.Update(dt)
	local cam = Workspace.CurrentCamera
	if not cam then return end
	local strength = math.clamp(tonumber(Config.cl_slowmo) or 1, 0, 2)
	local kind = ReplicatedStorage:GetAttribute("GlacierSlowMotion")
	local def = strength > 0 and SlowMotion.KINDS[kind] or nil
	if kind ~= kindNow then
		kindNow = kind
		if def and def.boom > 0 then
			-- (At its own pitch, however slow the game already is.)
			Sounds.PlayAt("slowmo", cam.CFrame.Position, 1 / math.max(tonumber(State.timeScale) or 1, 0.05),
				def.boom * math.min(strength, 1), { now = true })
		end
	end

	local depth = def and SlowMotion.Depth(def, State.timeScale) or 0
	local k = 1 - math.exp(-FOLLOW * math.max(dt, 0))
	level += (depth * (def and def.look or 0) * strength - level) * k
	push += (depth * (def and def.push or 0) * math.min(strength, 1) - push) * k
	bars += ((def and def.bars and depth or 0) - bars) * k * 0.6
	if level < 1e-3 and push < 1e-2 and bars < 1e-3 then
		level, push, bars = 0, 0, 0
		if cc then cc.Enabled = false end
		if gui then gui.Enabled = false end
		return
	end
	ensure(cam)
	cc.Enabled = true
	cc.Saturation = SATURATION * math.min(level, 1.6)
	cc.Contrast = CONTRAST * math.min(level, 1.6)
	gui.Enabled = bars > 1e-3
	top.Size = UDim2.fromScale(1, BAR * bars)
	bottom.Size = top.Size
end

return SlowMotionFX
