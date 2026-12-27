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
-- A PACK can say what they do, how that is doing, what is on the counters and over the
-- compass, and have all of it in its own pictures: Glacier.DPad (GlacierModules/PackPad).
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
local GameClock = require(Modules:WaitForChild("GameClock"))
local HudMotion = require(Modules:WaitForChild("HudMotion"))
local PackPad = require(Modules:WaitForChild("PackPad"))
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
local lookedAt, high = -1, nil
local wearing, counting = nil, nil      -- the look it was made in; the count over its compass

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
	}, { gui = gui, look = "steel", name = "Instrument", skin = wearing })
	if not dial then error("it could not be made") end
	dial.On(true)
	local draw = face.draw
	face.draw = function(...)
		local ok, err = pcall(draw, ...)
		if not ok then fail(err) end
	end
	marks, health, counting = {}, nil, nil
end

-- What a key of the d-pad does now: its picture, whether it is on, whether it is any use.
local function what(command, icon)
	local own = PackPad.Of(command)
	if own and (own.state or own.icon) then
		local use, on, count, colour = true, Input.IsDown(command) == true, nil, nil
		if own.state then
			use, on, count, colour = own.state()
		end
		return own.icon or icon or ICONS[command] or "spare", on == true, use ~= false, count, colour
	end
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
			local icon, on, use, count, colour = what(command, own)
			-- (On a controller the key is where it is; on a phone it is this one.)
			local label = not (Input.UsingPad() or Input.UsingTouch()) and Input.KeyLabel(command, true) or nil
			plate = { icon = icon, colour = use and (colour or dial.ICE) or nil, strong = on, key = label, count = count and tostring(count) or nil }
			mark = ("%s|%s|%s|%s|%s|%s"):format(tostring(icon), tostring(on), tostring(use), label or "", tostring(count), tostring(colour))
		end
		if marks[way] ~= mark then
			marks[way] = mark
			dial.Plate(way, plate)
		end
	end
end

-- What a pack has on it besides: its count, and what stands over the compass.
local function packs()
	local own = PackPad.Now()
	local spec = own and own.spec
	dial.Show(spec and spec.show and spec.show() or nil)
	local mid = spec and spec.middle and spec.middle() or nil
	local till = mid and tonumber(mid.till) or nil
	local mark = till and ("%.1f"):format(till) or mid and ("%s|%s"):format(tostring(mid.icon), tostring(mid.colour)) or nil
	if mark == counting then return end
	counting = mark
	if till then
		local left = till - GameClock.Now()
		dial.Burn(mid.colour or dial.ICE, left)
	else
		dial.Burn(nil)
	end
	dial.Middle(not till and mid or nil)
end

-- The screen, and what became of you since.
local function look()
	local cam = workspace.CurrentCamera
	local h = cam and cam.ViewportSize.Y or 900
	if h ~= high then
		high = h
		dial.Layout()
	end
	local puppet = State.playerPuppet
	local now = puppet and tonumber(puppet:GetAttribute("Health")) or nil
	if now and health and now < health - 0.5 then dial.Jolt(math.min((health - now) / 60, 1)) end
	health = now
	pad()
	packs()
end

function CoreDial.Face()
	local own = PackPad.Now()
	local look_ = own and own.spec.look or nil
	if broken or not (SteelImages.Has() or (look_ and (tonumber(look_.sheet) or 0) > 0)) then return nil end
	-- (In other pictures: made again.)
	if look_ ~= wearing then
		wearing = look_
		if dial then pcall(dial.Destroy) end
		if gui then gui:Destroy() end
		dial, gui, face = nil, nil, nil
	end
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
