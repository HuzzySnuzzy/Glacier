-- Script: JumpPadServer -- the jump pads' timers, and the NPCs they throw
--
-- Every part tagged JumpPad (GlacierModules/JumpPads has what it reads).
-- A player is thrown from their own screen the moment they're on a live pad
-- (Player/JumpPadRide), and says so (JumpPadLaunched) for the sound and the
-- pad's rest. NPCs are thrown from here (the NPC server's API.Fly). A pad
-- with a Charge counts down while someone (who it throws) stands on it,
-- then is live for ActiveFor seconds, then rests for Cooldown.
-- Each pad that throws NPCs is a way on their routes too (syncLink).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local JumpPads = require(Modules:WaitForChild("JumpPads"))
local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))
local Registry = require(script.Parent:WaitForChild("Registry"))

local Launched = Glacier.EnsureRemote("JumpPadLaunched")

local STEP = 0.1          -- seconds between looks at who stands where
local LIVE_AT_LEAST = 0.4 -- a charged pad stays live at least this long, for screens to see it

local pads = {}           -- [pad] = { state, untilT }
local thrown = {}         -- [player or NPC model] = server time last thrown

local function now() return workspace:GetServerTimeNow() end

-- Its effects (children named JumpPadFX) on while it charges and while live.
local function setFX(pad, on)
	for _, d in ipairs(pad:GetDescendants()) do
		if d.Name == JumpPads.FX then
			if d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Light") or d:IsA("Trail") then
				d.Enabled = on
			elseif d:IsA("Sound") then
				if on and not d.IsPlaying then d:Play() elseif not on then d:Stop() end
			end
		end
	end
end

local function setState(pad, st, state, untilT)
	if st.state == state and st.untilT == untilT then return end
	st.state, st.untilT = state, untilT
	pad:SetAttribute("JumpPadState", state)
	pad:SetAttribute("JumpPadUntil", untilT)
	setFX(pad, state == "charging" or state == "active")
end

-- The throw's sound, for everyone near: its LaunchSound, or jump_pad.
local function sound(pad)
	local at = JumpPads.Top(pad)
	local id = pad:GetAttribute("LaunchSound")
	local digits = id ~= nil and tostring(id):match("(%d+)")
	if digits then
		pcall(Glacier.SoundAt, at, digits)
	else
		pcall(Glacier.SoundKeyAt, "jump_pad", at)
	end
end

-- THE WAY OVER IT for NPCs' routes: a one-way PathfindingLink from the top
-- of the pad to its Landing, while it throws NPCs and has somewhere to land.
-- Looked at again now and then (a pad resized, its Who changed).
local function syncLink(pad)
	local link, from = pad:FindFirstChild("JumpPadLink"), pad:FindFirstChild("JumpPadLinkFrom")
	local land = pad:FindFirstChild("Landing")
	if not (JumpPads.Allows(pad, "npc") and land and land:IsA("Attachment") and pad:IsDescendantOf(workspace)) then
		if link then link:Destroy() end
		if from then from:Destroy() end
		return
	end
	if not from then
		from = Instance.new("Attachment")
		from.Name = "JumpPadLinkFrom"
		from.Archivable = false
		from.Parent = pad
	end
	-- (Passing by, they walk round it rather than over: NPCServer's cost for
	-- this. The pad itself is a way only for one that wants to be thrown.)
	if not pad:FindFirstChildOfClass("PathfindingModifier") then
		local over = Instance.new("PathfindingModifier")
		over.Label = "JumpPadTop"
		over.Archivable = false
		over.Parent = pad
	end
	local top = Vector3.new(0, pad.Size.Y / 2, 0)
	if from.Position ~= top then from.Position = top end
	if not link then
		link = Instance.new("PathfindingLink")
		link.Name = "JumpPadLink"
		link.Archivable = false
		link.IsBidirectional = false
		link.Label = JumpPads.LINK
		link.Attachment0, link.Attachment1 = from, land
		link.Parent = pad
	elseif link.Attachment0 ~= from or link.Attachment1 ~= land then
		link.Attachment0, link.Attachment1 = from, land
	end
end

local function arrived(pad)
	if not pad:IsA("BasePart") or pads[pad] then return end
	local st = {}
	pads[pad] = st
	setState(pad, st, "ready", nil)
	local ok, err = pcall(syncLink, pad)
	if not ok then warn("[JumpPads] " .. pad:GetFullName() .. " (its link): " .. tostring(err)) end
end

for _, pad in ipairs(CollectionService:GetTagged(JumpPads.TAG)) do task.defer(arrived, pad) end
CollectionService:GetInstanceAddedSignal(JumpPads.TAG):Connect(arrived)
CollectionService:GetInstanceRemovedSignal(JumpPads.TAG):Connect(function(pad) pads[pad] = nil end)

-- Who stands on it, of those it throws: { who, kind, npc }.
local function occupants(pad)
	local out = {}
	if JumpPads.Allows(pad, "player") then
		for _, plr in ipairs(Players:GetPlayers()) do
			if Glacier.IsAlive(plr) and plr:GetAttribute("Downed") ~= true then
				local at = Glacier.PositionOf(plr, "player")
				-- (The middle of the body: the feet are a couple of studs under.)
				if at and JumpPads.On(pad, at - Vector3.new(0, 2.5, 0)) then
					table.insert(out, { who = plr, kind = "player" })
				end
			end
		end
	end
	local api = Registry.NPC
	if JumpPads.Allows(pad, "npc") and api and api.List then
		local ok, list = pcall(api.List)
		if ok and type(list) == "table" then
			for _, npc in ipairs(list) do
				if npc.alive and not npc.downed and not npc.gliding and npc.model and npc.model.Parent
					and typeof(npc.pos) == "Vector3" and JumpPads.On(pad, npc.pos) then
					table.insert(out, { who = npc.model, kind = "npc", npc = npc })
				end
			end
		end
	end
	return out
end

-- An NPC on it, thrown (not one just thrown, still landing).
local function throwNPC(pad, o, t, s)
	if t - (thrown[o.who] or -math.huge) < s.time + JumpPads.AGAIN then return false end
	local p0, c1, c2, p3 = JumpPads.Curve(pad, o.npc.pos)
	if not p0 then return false end
	local api = Registry.NPC
	local ok, went = pcall(api.Fly, o.who, c1, c2, p3, s.time)
	if ok and went then
		thrown[o.who] = t
		return true
	end
	return false
end

local function stepPad(pad, st, t)
	local s = JumpPads.Read(pad)
	if st.state == "resting" then
		if t >= (st.untilT or 0) then setState(pad, st, "ready", nil) end
		return
	end
	if s.charge <= 0 then
		-- AT ONCE: any NPC on it goes now (a player, from their own screen).
		local any = false
		for _, o in ipairs(occupants(pad)) do
			if o.kind == "npc" and throwNPC(pad, o, t, s) then any = true end
		end
		if any then
			sound(pad)
			if s.cooldown > 0 then setState(pad, st, "resting", t + s.cooldown) end
		end
		return
	end
	local on = occupants(pad)
	if st.state == "active" then
		for _, o in ipairs(on) do
			if o.kind == "npc" then throwNPC(pad, o, t, s) end
		end
		if t >= (st.untilT or 0) then
			if s.cooldown > 0 then
				setState(pad, st, "resting", t + s.cooldown)
			else
				setState(pad, st, "ready", nil)
			end
		end
	elseif st.state == "charging" then
		if #on == 0 then
			-- Stepped off before it went: it winds down.
			setState(pad, st, "ready", nil)
		elseif t >= (st.untilT or 0) then
			setState(pad, st, "active", t + math.max(s.activeFor, LIVE_AT_LEAST))
			sound(pad)
			for _, o in ipairs(on) do
				if o.kind == "npc" then throwNPC(pad, o, t, s) end
			end
		end
	elseif #on > 0 then
		setState(pad, st, "charging", t + s.charge)
	end
end

-- A player's screen threw them: the sound for everyone, and an at-once
-- pad's rest. (Their own screen does the flying; nothing to check it by
-- but that they were near it.)
Launched.OnServerEvent:Connect(function(plr, pad)
	if typeof(pad) ~= "Instance" or not pads[pad] then return end
	local t = now()
	if t - (thrown[plr] or -math.huge) < 0.5 then return end
	local at = Glacier.PositionOf(plr, "player")
	if not at or (at - JumpPads.Top(pad)).Magnitude > math.max(pad.Size.Magnitude, 8) + 6 then return end
	thrown[plr] = t
	sound(pad)
	local st, s = pads[pad], JumpPads.Read(pad)
	if s.charge <= 0 and s.cooldown > 0 and st.state ~= "resting" then
		setState(pad, st, "resting", t + s.cooldown)
	end
end)

Players.PlayerRemoving:Connect(function(plr) thrown[plr] = nil end)

task.spawn(function()
	while true do
		task.wait(STEP)
		local t = now()
		for pad, st in pairs(pads) do
			if not pad.Parent then
				pads[pad] = nil
			elseif pad:IsDescendantOf(workspace) then
				if t >= (st.linkAt or 0) then
					st.linkAt = t + 2
					pcall(syncLink, pad)
				end
				local ok, err = pcall(stepPad, pad, st, t)
				if not ok then warn("[JumpPads] " .. pad:GetFullName() .. ": " .. tostring(err)) end
			end
		end
		-- Forget the long-landed.
		for who, at in pairs(thrown) do
			if t - at > 30 or (typeof(who) == "Instance" and not who.Parent) then thrown[who] = nil end
		end
	end
end)
