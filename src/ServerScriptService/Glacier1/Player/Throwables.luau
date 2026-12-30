-- ModuleScript: Throwables
-- Parent: Player (the LocalScript's module folder)
--
-- THROWING A GRENADE, the hands' half (GrenadeServer decides where it goes).
-- For any item with `throwable = { ... }` -- the dev nade is the engine's own.
--
--   G (+grenade; the d-pad's down)   from whatever is in your hands: the
--        first grenade in your slots is swapped in, and once it has gone,
--        what you were holding comes back.
--   TRIGGER / ALT FIRE               with a grenade in your hands: the same,
--        without the swap. Alt fire lobs it underhand.
--
-- PRESS: the pin comes out -- the Pull animation (or `pullTime` seconds),
-- then Hold loops while you keep the button down. A `cook` grenade's fuse is
-- running from the pin: the bar under the crosshair is what is left of it,
-- and if it runs out in your hand, that is where it goes off.
-- RELEASE: Throw (Lob underhand: alt fire, or Aim held as G is let go)
-- plays and the grenade leaves at its "Release" event (`releaseMarker`), or
-- `releaseAt` seconds in without one.
-- CANCEL: swap to anything else (a slot key, the wheel, empty hands) before
-- it leaves and the throw is called off: the pin goes back in, the grenade
-- stays in its slot, and you keep what you swapped to.
--
-- Pull and Throw are played for everyone (as every one-shot is); Hold is
-- yours.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")

local Glacier      = require(ReplicatedStorage:WaitForChild("Glacier"))
local ItemRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))
local Inventory    = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Inventory"))
local Recoil       = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Recoil"))
local State        = require(script.Parent.State)
local Flip = require(script.Parent:WaitForChild("Flip"))
local Input        = require(script.Parent.Input)
local Visuals      = require(script.Parent.Visuals)
local Sounds       = require(script.Parent.Sounds)

local plr = Players.LocalPlayer

local Throwables = {}

local SWAP_TIMEOUT = 2      -- seconds to wait for the grenade to come out
local MIN_THROW_TIME = 0.35 -- the throw holds the hands at least this long

local cur = nil             -- the throw under way, or nil
local remoteCache = nil

local function remote()
	if remoteCache and remoteCache.Parent then return remoteCache end
	remoteCache = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("NadeThrow")
	return remoteCache
end

local function send(...)
	local r = remote()
	if r then r:FireServer(...) end
end

local function now() return State.gameTime or os.clock() end

local function cfgOf(stats)
	return type(stats) == "table" and type(stats.throwable) == "table" and stats.throwable or nil
end

local function alive()
	local ok, puppet = pcall(Glacier.PuppetOf, plr)
	return ok and puppet ~= nil and puppet:GetAttribute("Dead") ~= true
end

-- The held one, else the first grenade in your slots: slot, stats.
local function findThrowable()
	local held = Inventory.Active(State)
	local heldStats = held and ItemRegistry.Stats(held.class)
	if cfgOf(heldStats) then return State.activeSlot, heldStats end
	for slot = 1, Inventory.SLOT_COUNT do
		local item = Inventory.Get(State, slot)
		local stats = item and ItemRegistry.Stats(item.class)
		if cfgOf(stats) then return slot, stats end
	end
	return nil
end

local function vmTrack(name)
	return State.vmWeaponTracks and State.vmWeaponTracks[name] or nil
end

local function hasAnim(stats, name)
	local anims = type(stats) == "table" and stats.viewmodelAnims
	local a = type(anims) == "table" and anims[name]
	local id = type(a) == "table" and a.id or a
	return id ~= nil and id ~= 0 and id ~= "" and id ~= "rbxassetid://0"
end

-- Hold loops on your viewmodel and your body while the pin is out.
local function setHold(on)
	for _, set in ipairs({ State.vmWeaponTracks, State.puppetWeaponTracks }) do
		local t = set and set.Hold
		if t then
			pcall(function()
				if on then t:Play(0.1) else t:Stop(0.12) end
			end)
		end
	end
end

--=====================================================================
-- THE COOK BAR
--=====================================================================

local bar = nil

local function ensureBar()
	if bar and bar.gui.Parent then return bar end
	local gui = Instance.new("ScreenGui")
	gui.Name = "Throwables"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 15
	gui.Parent = plr:WaitForChild("PlayerGui")
	local back = Instance.new("Frame")
	back.AnchorPoint = Vector2.new(0.5, 0)
	back.Position = UDim2.new(0.5, 0, 0.5, 34)
	back.Size = UDim2.fromOffset(120, 6)
	back.BackgroundColor3 = Color3.new(0, 0, 0)
	back.BackgroundTransparency = 0.45
	back.BorderSizePixel = 0
	back.Visible = false
	back.Parent = gui
	local fill = Instance.new("Frame")
	fill.Size = UDim2.new(1, 0, 1, 0)
	fill.BorderSizePixel = 0
	fill.Parent = back
	local note = Instance.new("TextLabel")
	note.AnchorPoint = Vector2.new(0.5, 0)
	note.Position = UDim2.new(0.5, 0, 0.5, 44)
	note.Size = UDim2.fromOffset(240, 18)
	note.BackgroundTransparency = 1
	note.Font = Enum.Font.GothamBold
	note.TextSize = 13
	note.TextColor3 = Color3.new(1, 1, 1)
	note.TextStrokeTransparency = 0.5
	note.Text = ""
	note.Visible = false
	note.Parent = gui
	bar = { gui = gui, back = back, fill = fill, note = note, noteUntil = 0 }
	return bar
end

local function say(text)
	local b = ensureBar()
	b.note.Text = text
	b.note.Visible = true
	b.noteUntil = os.clock() + 1.4
end

local function drawBar()
	local b = ensureBar()
	local cfg = cur and cur.cfg
	local cooking = cur and cfg and cfg.cook and cur.pinAt and (cur.phase == "pull" or cur.phase == "hold")
	b.back.Visible = cooking == true
	if cooking then
		local fuse = tonumber(cfg.fuse) or 1.6
		local left = math.clamp(fuse - (now() - cur.pinAt), 0, fuse)
		local frac = fuse > 0 and left / fuse or 0
		b.fill.Size = UDim2.new(frac, 0, 1, 0)
		b.fill.BackgroundColor3 = Color3.fromRGB(255, 200, 70):Lerp(Color3.fromRGB(255, 60, 50), 1 - frac)
	end
	if b.note.Visible and os.clock() > b.noteUntil then b.note.Visible = false end
end

--=====================================================================
-- THE THROW
--=====================================================================

local function finish()
	local c = cur
	cur = nil
	setHold(false)
	if not c then return end
	-- What you had out comes back: after a quick throw, or when the last
	-- grenade has gone and the hands are empty.
	local empty = Inventory.Get(State, c.slot) == nil
	if (c.quick or empty) and c.returnSlot and c.returnSlot ~= c.slot and Inventory.Get(State, c.returnSlot) then
		Input.SelectSlot(c.returnSlot)
	end
end

-- CANCELLED: you swapped to something else (or to empty hands) before it
-- left. The pin goes back in and the grenade stays in its slot -- cooked or
-- not -- and you keep what you swapped to rather than being put back.
local function abort(swapped)
	if cur and cur.pinAt and not cur.sent then send("cancel") end
	if cur and swapped then cur.quick = false cur.returnSlot = nil end
	finish()
end

local function startPull()
	cur.phase = "pull"
	cur.pinAt = now()
	local length = 0
	if hasAnim(cur.stats, "Pull") then
		Visuals.PlayAnim("Pull", 0.05)
		local t = vmTrack("Pull")
		if t then length = t.Length end
	end
	if cur.stats.sounds and cur.stats.sounds.Pull then Sounds.Push("weapon", "Pull") end
	cur.pullEnd = cur.pinAt + math.max(length > 0 and length or (tonumber(cur.cfg.pullTime) or 0.35), 0.05)
	send("pin", cur.slot)
end

-- Where you are looking, up and down included: the throw goes there.
local function aim()
	return Recoil.aimCFrame(Vector3.zero, State.aimX or State.cameraX or 0, State.aimY or State.cameraY or 0, Vector2.zero, State.upsideDown).LookVector
end

local function release()
	if not cur or cur.sent then return end
	cur.sent = true
	send("throw", cur.style, aim())
end

local function startThrow()
	cur.phase = "throw"
	setHold(false)
	-- Underhand: alt fire started it, or Aim is held as G is let go.
	if cur.source == "key" then
		cur.style = Input.IsDown("+attack2") and "lob" or "throw"
	end
	local anim = (cur.style == "lob" and hasAnim(cur.stats, "Lob")) and "Lob" or "Throw"
	local track = nil
	if hasAnim(cur.stats, anim) then
		Visuals.PlayAnim(anim, 0.05)
		track = vmTrack(anim)
	end
	if cur.stats.sounds and cur.stats.sounds.Throw then Sounds.Push("weapon", "Throw") end

	local started = now()
	local marker = type(cur.cfg.releaseMarker) == "string" and cur.cfg.releaseMarker or nil
	local length = track and track.Length or 0
	if track and marker then
		-- At its event; past the end without one, at the end.
		local conn
		conn = track:GetMarkerReachedSignal(marker):Connect(function()
			if conn then conn:Disconnect() end
			release()
		end)
		cur.releaseBy = started + (length > 0 and length or 0.6) + 0.05
	else
		cur.releaseBy = started + math.max(tonumber(cur.cfg.releaseAt) or 0.15, 0)
	end
	cur.endAt = started + math.max(length, MIN_THROW_TIME)
end

-- Begin a throw. source: "key" (G), "trigger" or "alt".
local function begin(source, quiet)
	if cur then return end
	-- (HoldFire: a game mode's countdown.)
	if not alive() or plr:GetAttribute("HoldFire") == true then return end
	local slot, stats = findThrowable()
	if not slot then
		if source == "key" and not quiet then say("No grenades") end
		return
	end
	cur = {
		source = source, slot = slot, stats = stats, cfg = cfgOf(stats),
		style = source == "alt" and "lob" or "throw",
		quick = slot ~= State.activeSlot, returnSlot = State.activeSlot,
		phase = "swap", swapStarted = now(),
	}
	State.throwBusy = true
	if cur.quick then
		-- Into the hands for the throw, though a grenade can't be held.
		Input.SelectSlot(slot, true)
	elseif now() >= (State.equipEndTime or 0) then
		startPull()
	end
end

local function held()
	if not cur then return false end
	if cur.source == "key" then return Input.IsDown("+grenade") end
	if cur.source == "alt" then return Input.IsDown("+attack2") end
	return Input.IsDown("+attack")
end

local wasAttack, wasAlt = false, false

local function step()
	State.throwBusy = cur ~= nil
	-- The trigger, with a grenade in your hands.
	local attack, alt = Input.IsDown("+attack"), Input.IsDown("+attack2")
	if not cur and not Input.IsModal() and cfgOf(State.currentWeaponStats) then
		if attack and not wasAttack then begin("trigger")
		elseif alt and not wasAlt then begin("alt") end
	end
	wasAttack, wasAlt = attack, alt

	if cur then
		local t = now()
		if not alive() then
			abort()
		elseif cur.phase == "swap" then
			local s = State.currentWeaponStats
			if s == cur.stats and t >= (State.equipEndTime or 0) then
				startPull()
			elseif t - cur.swapStarted > SWAP_TIMEOUT or State.activeSlot ~= cur.slot then
				finish()
			end
		elseif State.activeSlot ~= cur.slot or State.currentWeaponStats ~= cur.stats then
			-- Swapped away mid-throw: called off.
			if cur.phase == "throw" and cur.sent then
				cur.quick = false
				finish()
			else
				if cur.pinAt and not cur.sent then say("Throw cancelled") end
				abort(true)
			end
		elseif cur.phase == "pull" then
			if t >= cur.pullEnd then
				if held() then
					cur.phase = "hold"
					if hasAnim(cur.stats, "Hold") then setHold(true) end
				else
					startThrow()
				end
			end
		elseif cur.phase == "hold" then
			if not held() then startThrow() end
		elseif cur.phase == "throw" then
			if not cur.sent and t >= cur.releaseBy then release() end
			if cur.sent and t >= cur.endAt then finish() end
		end
	end
	drawBar()
end

local started = false
function Throwables.Init()
	if started then return end
	started = true

	-- G from anything in your hands.
	Input.ActionPressed.Event:Connect(function(cmd)
		-- In the mod menu's UFO mode the key flies you too (ModMenu/Effects):
		-- held, you fly and cook one at once; let go, it's thrown as you
		-- drop. With none to throw, it only flies -- no "No grenades".
		if cmd == "+grenade" and not Input.IsModal() then begin("key", State.ufoMode == true) end
	end)

	-- Cooked too long: it went off in your hand.
	task.spawn(function()
		local r = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("NadeThrow", 30)
		if r then
			remoteCache = r
			r.OnClientEvent:Connect(function(what)
				if what == "blewup" and cur then
					cur.sent = true
					finish()
				end
			end)
		end
	end)

	RunService.RenderStepped:Connect(step)
end

-- Whether a throw has the hands (Weapons leaves the trigger alone then).
function Throwables.Busy()
	return cur ~= nil
end

return Throwables
