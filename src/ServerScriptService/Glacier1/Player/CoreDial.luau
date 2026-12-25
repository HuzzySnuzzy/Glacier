-- ModuleScript: CoreDial
-- Parent: Player
--
-- THE ENGINE'S OWN DIAL, bottom right: ammo, grenades, the gun's name and the d-pad on a
-- steel field instrument (GlacierModules/HudSteel). It is up in every game whose mode
-- has no device of its own; one that puts one up (Glacier.HudDevice, Glacier.AmmoFace:
-- Zombies' ice, Multiplayer's hologram) has the corner to itself.
--
-- ITS FOUR KEYS are the d-pad AS IT IS NOW: your binds, a pack's over them. Each shows
-- what it does by its picture (ICONS below; a pack's command by the `icon` it was
-- defined with, Input.DefineCommand), its keyboard key when that is what you play on,
-- and has its lamp up while the thing is on: third person, the torch, the scores.
--
-- Settings > HUD > Instrument (cl_hud_dial). Off, or until its picture has an id
-- (GlacierModules/SteelImages), the ammo is the plain one (Player/AmmoHud).
--
--   CoreDial.Face()        what draws the ammo (Player/Hud gives it to AmmoHud), or nil
--   CoreDial.Shown(on)     whether the HUD is up at all

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Config = require(Modules:WaitForChild("Config"))
local HudMotion = require(Modules:WaitForChild("HudMotion"))
local SteelImages = require(Modules:WaitForChild("SteelImages"))
local State = require(script.Parent.State)
local Input = require(script.Parent.Input)
local Flashlight = require(script.Parent.Flashlight)

local CoreDial = {}

-- What a command looks like: one of the instrument's icons (HudSteel).
local ICONS = {
	["+showscores"] = "scores", thirdperson = "person", drop = "drop", flashlight = "torch",
	["+lookatweapon"] = "inspect", ["+grenade"] = "frag", inventory = "bag", gunsmith = "classes",
}
local WAYS = { up = "dpadup", right = "dpadright", down = "dpaddown", left = "dpadleft" }
local EVERY = 0.08          -- seconds between two looks at the d-pad

local plr = Players.LocalPlayer
local gui, dial, face = nil, nil, nil
local broken = false
local marks, health = {}, nil
local lookedAt, high, touch = -1, nil, nil

-- It must not take the rest of the HUD with it: a fault puts the plain ammo back.
local function fail(err)
	broken, face = true, nil
	warn("[Glacier] The instrument in the corner stopped, the plain ammo is back: " .. tostring(err))
	if dial then pcall(dial.Destroy) end
	if gui then gui:Destroy() end
	dial, gui = nil, nil
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.IgnoreGuiInset, gui.DisplayOrder = "CoreDial", false, true, 1
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Global
	gui.Parent = plr:WaitForChild("PlayerGui")
	-- (Its face is kept here rather than given to Glacier: a mode's own goes first.)
	dial = require(Modules:WaitForChild("HudDevice")).New({
		HudMount = HudMotion.Mount,
		AmmoFace = function(f) face = f end,
	}, { gui = gui, look = "steel", name = "Instrument" })
	if not dial then error("it could not be made") end
	dial.On(true)
	local draw = face.draw
	face.draw = function(...)
		local ok, err = pcall(draw, ...)
		if not ok then fail(err) end
	end
	marks, health = {}, nil
end

-- What a key of the d-pad does now: its picture, whether it is on, whether it is any use.
local function what(command, icon)
	icon = icon or ICONS[command] or "spare"
	if command == "thirdperson" then return icon, State.isThirdPerson == true, true end
	if command == "flashlight" then return icon, Flashlight.IsOn(), true end
	if command == "drop" then
		local stats = State.currentWeaponStats
		return icon, false, type(stats) == "table" and stats.slot ~= "melee"
	end
	return icon, Input.IsDown(command) == true, true
end

local function pad()
	for way, key in pairs(WAYS) do
		local command, own = Input.CommandOn(key)
		local plate, mark = nil, "none"
		if command then
			local icon, on, use = what(command, own)
			-- (On a controller the key is where it is.)
			local label = not Input.UsingPad() and Input.KeyLabel(command, true) or nil
			plate = { icon = icon, colour = use and dial.ICE or nil, strong = on, key = label }
			mark = ("%s|%s|%s|%s"):format(icon, tostring(on), tostring(use), label or "")
		end
		if marks[way] ~= mark then
			marks[way] = mark
			dial.Plate(way, plate)
		end
	end
end

-- The screen, and what became of you since.
local function look()
	local cam = workspace.CurrentCamera
	local h, t = cam and cam.ViewportSize.Y or 900, State.touchUI == true
	if h ~= high or t ~= touch then
		high, touch = h, t
		pcall(function() gui.ScreenInsets = t and Enum.ScreenInsets.CoreUISafeInsets or Enum.ScreenInsets.DeviceSafeInsets end)
		dial.Layout()
	end
	local puppet = State.playerPuppet
	local now = puppet and tonumber(puppet:GetAttribute("Health")) or nil
	if now and health and now < health - 0.5 then dial.Jolt(math.min((health - now) / 60, 1)) end
	health = now
	pad()
end

function CoreDial.Face()
	if broken or not SteelImages.Has() then return nil end
	if Config.cl_hud_dial == false then
		if dial then
			dial.On(false)
			marks = {}
		end
		return nil
	end
	if not dial then
		local ok, err = pcall(build)
		if not ok then fail(err) return nil end
	elseif not dial.on then
		dial.On(true)
	end
	local now = os.clock()
	if now - lookedAt >= EVERY then
		lookedAt = now
		local ok, err = pcall(look)
		if not ok then fail(err) end
	end
	return face
end

function CoreDial.Shown(on)
	if gui and gui.Enabled ~= on then gui.Enabled = on end
end

return CoreDial
