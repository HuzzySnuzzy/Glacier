-- ModuleScript: Player/Cutscene
--
-- A SHOT FOR A FEW SECONDS (client): the camera cut away to `cframe` and
-- held there -- a teleport, a door opening somewhere else, a boss arriving
-- -- with a white flash in and out (opts.flash, on unless false), its own
-- field of view (opts.fov), a shake (opts.shake, studs), and slowly turned
-- to keep `opts.lookAt` (a Vector3) in the middle. Glacier.Cutscene(cf,
-- seconds, opts) from a pack's client; Glacier.Cutscene(nil) ends it early.
--
-- Like the menu's shot (MenuCam): the game's own camera is put back at the
-- start of the next frame (Restore), so nothing that reads it -- the gun,
-- the aim, the movement -- is any the wiser; this is the last thing to
-- touch it each frame (Update). On game time: host_timescale slows it too.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))

local Cutscene = {}

local FLASH_IN = 0.15     -- seconds the white comes up
local FLASH_OUT = 0.7     -- seconds it takes to clear

local shot = nil          -- { cf, fov, untilT, shake, lookAt }
local saved = nil         -- the game's own camera, to put back
local flashAt = nil       -- when the last flash went off (game time)
local white = nil

local function flashFrame()
	if white and white.Parent then return white end
	local plr = Players.LocalPlayer
	local gui = plr and plr:FindFirstChildOfClass("PlayerGui")
	if not gui then return nil end
	local sg = Instance.new("ScreenGui")
	sg.Name = "GlacierCutscene"
	sg.IgnoreGuiInset = true
	sg.DisplayOrder = 950
	sg.ResetOnSpawn = false
	white = Instance.new("Frame")
	white.Size = UDim2.fromScale(1, 1)
	white.BorderSizePixel = 0
	white.BackgroundColor3 = Color3.new(1, 1, 1)
	white.BackgroundTransparency = 1
	white.Parent = sg
	sg.Parent = gui
	return white
end

local function flash()
	flashAt = GameClock.Now()
	flashFrame()
end

function Cutscene.Play(cframe, seconds, opts)
	opts = type(opts) == "table" and opts or {}
	if typeof(cframe) ~= "CFrame" then
		if shot and opts.flash ~= false then flash() end
		shot = nil
		return false
	end
	shot = {
		cf = cframe,
		fov = tonumber(opts.fov),
		untilT = GameClock.Now() + math.max(tonumber(seconds) or 3, 0.1),
		shake = math.max(tonumber(opts.shake) or 0, 0),
		lookAt = typeof(opts.lookAt) == "Vector3" and opts.lookAt or nil,
		flash = opts.flash ~= false,
	}
	if shot.flash then flash() end
	return true
end

function Cutscene.Active()
	return shot ~= nil
end

-- The start of every frame: the game's camera back as it was.
function Cutscene.Restore()
	if not saved then return end
	local camera = workspace.CurrentCamera
	if camera then
		camera.CFrame = saved.cframe
		camera.FieldOfView = saved.fov
	end
	saved = nil
end

-- The end of every frame: the shot, while there is one.
function Cutscene.Update(_deltaTime)
	local now = GameClock.Now()
	-- The flash: up fast, away slowly.
	if white and flashAt then
		local age = now - flashAt
		local t
		if age < FLASH_IN then
			t = 1 - age / FLASH_IN
		else
			t = math.clamp((age - FLASH_IN) / FLASH_OUT, 0, 1)
		end
		white.BackgroundTransparency = t
		if t >= 1 then flashAt = nil end
	end
	if not shot then return end
	if now >= shot.untilT then
		if shot.flash then flash() end
		shot = nil
		return
	end
	local camera = workspace.CurrentCamera
	if not camera then return end
	saved = { cframe = camera.CFrame, fov = camera.FieldOfView }
	local cf = shot.cf
	if shot.lookAt then cf = CFrame.lookAt(cf.Position, shot.lookAt) end
	if shot.shake > 0 then
		local s = shot.shake
		cf = cf * CFrame.new((math.random() * 2 - 1) * s, (math.random() * 2 - 1) * s, 0)
	end
	camera.CFrame = cf
	if shot.fov then camera.FieldOfView = shot.fov end
end

return Cutscene
