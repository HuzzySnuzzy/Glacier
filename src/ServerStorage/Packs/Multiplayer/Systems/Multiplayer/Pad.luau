-- ModuleScript: Multiplayer/Pad -- what a match has on the device in the corner,
-- the engine's HOLOGRAM (GlacierModules/HudHolo): your ammo, your grenades, the gun's
-- name; and on the d-pad round it
--
--   UP      the scoreboard, held; where you stand in the window: gold when you lead
--   DOWN    drop the gun in your hands
--   LEFT    your classes, for the next life (L on a keyboard)
--   RIGHT   third person, alight while you are in it
--   MIDDLE  the ability your class has. The bomb, while you carry it; once it is
--           planted, the seconds it has left, on everybody's
--
-- It breaks up for a moment when you are hit. Without its picture (HoloImages) the
-- engine's own ammo stays; the buttons do the same.
--
--   Pad.New(gui, G)    { Paint(state) }: every so often, with MultiplayerMatch; nil,
--                      when there is none

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Pad = {}
Pad.OVERLAY = { dpadleft = "mp_classes" }      -- (the engine's own, the other three)

local GOLD = Color3.fromRGB(255, 206, 92)
local plr = Players.LocalPlayer

-- 1 for whoever has the most, players and bots; nil: not in it.
function Pad.Place(rows, me)
	if not me then return nil end
	local n = 1
	for _, r in ipairs(rows) do
		if r ~= me and (r.score > me.score or (r.score == me.score and r.kills > me.kills)) then n = n + 1 end
	end
	return n
end

local ENDS = { "ST", "ND", "RD" }
function Pad.Nth(n)
	return n .. (n % 100 >= 11 and n % 100 <= 13 and "TH" or ENDS[n % 10] or "TH")
end

local function rowOf(inst)
	return { score = tonumber(inst:GetAttribute("MpScore")) or 0, kills = tonumber(inst:GetAttribute("Kills")) or 0 }
end

local function standing()
	local rows, me = {}, nil
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Team and p.Team.Name ~= "Spectator" then
			local r = rowOf(p)
			table.insert(rows, r)
			if p == plr then me = r end
		end
	end
	local bots = ReplicatedStorage:FindFirstChild("GlacierScoreBots")
	for _, b in ipairs(bots and bots:GetChildren() or {}) do table.insert(rows, rowOf(b)) end
	return Pad.Place(rows, me), me
end

function Pad.New(gui, G)
	local self = {}
	local match = nil
	local Input, State = nil, {}
	pcall(function() Input = G.Input end)
	pcall(function() State = G.State or State end)

	if Input then
		pcall(Input.DefineCommand, "mp_classes", { label = "Multiplayer: Classes", order = 42, onPress = function()
			if match and G.IsAlive(plr) and not G.MenuOpen() and not G.ClassesOpen() then G.OpenClasses({ look = "glacier" }) end
		end }, "l")
	end
	local laid = false
	local function overlay(on)
		if on == laid or not (Input and Input.Overlay) then return end
		laid = on
		Input.Overlay(on and Pad.OVERLAY or nil)
	end

	local device = G.HudDevice and G.HudDevice({ gui = gui, name = "Hologram", look = "holo" })
	self.device = device

	local function key(command)
		-- (On a controller it is where it is; on a phone it is the dial's own.)
		if not Input or Input.UsingPad() or Input.UsingTouch() then return nil end
		return Input.KeyLabel(command, true)
	end

	local last = {}
	local function plate(way, what)
		local mark = ("%s|%s|%s|%s"):format(what.icon, tostring(what.colour), what.count or "", what.key or "")
		if last[way] == mark then return end
		last[way] = mark
		device.Plate(way, what)
	end

	local function middle()
		local entry = match:FindFirstChild("Bomb")
		local boom = entry and entry:GetAttribute("State") == "planted" and tonumber(entry:GetAttribute("Boom")) or nil
		if boom ~= last.boom then
			last.boom = boom
			device.Burn(boom and device.BAD or nil, boom and boom - workspace:GetServerTimeNow())
		end
		local bomb = plr:GetAttribute("MpBomb") == true
		local what = bomb and "bomb" or plr:GetAttribute("ClassAbility") or "none"
		if what == last.middle then return end
		last.middle = what
		device.Middle(bomb and { icon = "bomb", colour = GOLD, pulse = true } or (what ~= "none" and { icon = what }) or nil)
	end

	local health = nil
	local function hit()
		local puppet = State.playerPuppet
		local now = puppet and tonumber(puppet:GetAttribute("Health")) or nil
		if now and health and now < health - 0.5 then device.Jolt(0.25 + (health - now) / 60) end
		health = now
	end

	function self.Paint(state)
		match = state
		overlay(state ~= nil)
		if not device then return end
		device.On(state ~= nil)
		if not state then
			last = {}
			device.Burn(nil)
			return
		end
		local at, me = standing()
		local led = at == 1 and me.score + me.kills > 0
		plate("up", { icon = "scores", colour = led and GOLD or device.ICE, strong = led, count = at and Pad.Nth(at), key = key("+showscores") })
		plate("right", { icon = "person", colour = State.isThirdPerson == true and device.ICE or nil, strong = true, key = key("thirdperson") })
		local stats = State.currentWeaponStats
		plate("down", { icon = "drop", colour = type(stats) == "table" and stats.slot ~= "melee" and device.ICE or nil, key = key("drop") })
		plate("left", { icon = "classes", colour = device.ICE, key = key("mp_classes") })
		middle()
		hit()
	end
	return self
end

return Pad
