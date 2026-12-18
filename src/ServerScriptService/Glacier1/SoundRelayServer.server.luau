-- Script: Glacier1/SoundRelayServer
-- Relays cosmetic positional audio between clients.
--
-- Cosmetic, so: UnreliableRemoteEvent. A dropped footstep is a dropped
-- footstep, and ordering doesn't matter. Never route gameplay-authoritative
-- audio (hit confirms) through here.
--
-- Two kinds of packet, both directions on the one remote:
--
--   client -> server                           server -> other clients
--   "shot", key, position, pitch, volScale     "shot", key, position, pitch, volScale
--   "loop", channel, key|false, pitch,         "loop", userId, channel, key|false,
--           volScale, seq                              pitch, volScale, seq
--
-- A SHOT is a one-off at a place: a footstep, a gunshot. A LOOP is the state
-- of something continuous -- a walking track -- and is re-sent while it plays
-- so a lost packet costs nothing; Player/Sounds (LOOPS) has the protocol.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local SoundKeys = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("SoundKeys"))
local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))

local remote = Instance.new("UnreliableRemoteEvent")
remote.Name = "SoundFX"
remote.Parent = ReplicatedStorage:WaitForChild("GlacierRemotes")

--------------------------------------------------------------------
-- AUTHORITATIVE POSITION
--------------------------------------------------------------------

-- Character.Spawn names the hull <UserId>RawBody, so the server can find it
-- directly. If you later expose WeaponServer's position history, swap this
-- for a lookup at the packet's game time -- it'll be tighter under lag.
local function bodyOf(player)
	return workspace:FindFirstChild(player.UserId .. "RawBody")
end

-- Where the server says a player is: their puppet, which PuppetSync keeps
-- current. The claimed position is never used -- honest packets that arrive
-- late still play, just from where the server thinks the player is.
local function sourceOf(player)
	local body = bodyOf(player)
	local puppet = body and body:FindFirstChild("Puppet")
	if puppet then return puppet:GetPivot().Position end
	return body and body.Position or nil
end

--------------------------------------------------------------------
-- RATE LIMIT
--------------------------------------------------------------------

-- Token buckets, one per kind. Shots: an 800 rpm rifle is 13 a second on
-- its own, with footsteps on top. Loops: a keepalive twice a second per
-- channel, plus pitch changes at most ten times a second.
local LIMITS = {
	shot = { rate = 30, burst = 40 },
	loop = { rate = 12, burst = 24 },
}

local buckets = {}   -- [player] = { shot = {tokens, last}, loop = {...} }

local function allow(player, kind)
	local limit = LIMITS[kind]
	local mine = buckets[player]
	if not mine then
		mine = {}
		buckets[player] = mine
	end
	local b = mine[kind]
	local now = os.clock()
	if not b then
		b = { tokens = limit.burst, last = now }
		mine[kind] = b
	end
	b.tokens = math.min(limit.burst, b.tokens + (now - b.last) * limit.rate)
	b.last = now
	if b.tokens < 1 then return false end
	b.tokens -= 1
	return true
end

Players.PlayerRemoving:Connect(function(p) buckets[p] = nil end)

-- Sanitised rather than dropped: a NaN pitch would poison the receiving
-- client's AudioPlayer.
local function number(value, default, lo, hi)
	value = tonumber(value) or default
	if value ~= value then value = default end
	return math.clamp(value, lo, hi)
end

-- Everyone but the sender who is close enough to hear it. Anyone who could
-- not hear it is not told it happened -- bandwidth, and it closes the
-- packet-sniffing angle.
local function forListeners(sender, position, range, fn)
	local cull = range * 1.25
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= sender then
			local otherBody = bodyOf(other)
			if otherBody and (otherBody.Position - position).Magnitude <= cull then
				fn(other)
			end
		end
	end
end

--------------------------------------------------------------------
-- RECEIVE + RELAY
--------------------------------------------------------------------

--------------------------------------------------------------------
-- CONSOLE
--------------------------------------------------------------------

-- Which keys there are and whose: the engine's, or a pack's (Sounds).
Config.Command("sound_list", {
	args = { "string?" },
	flag = Config.FCVAR.REPLICATED,
	help = "sound_list [filter] -- the packs' sound keys and what was refused; with a filter, every key that matches",
	run = function(ctx, filter)
		local lines, engine, packs = {}, 0, 0
		local keys = {}
		for key in pairs(SoundKeys.Defs) do table.insert(keys, key) end
		table.sort(keys)
		for _, key in ipairs(keys) do
			local owner = SoundKeys.Owner and SoundKeys.Owner[key] or "engine"
			if owner == "engine" then engine += 1 else packs += 1 end
			local shown = filter and string.find(string.lower(key), string.lower(filter), 1, true)
				or (not filter and owner ~= "engine")
			if shown then
				local def = SoundKeys.Get(key)
				table.insert(lines, ("  %-28s %-16s %d id(s), range %s%s"):format(key, owner, #(def.ids or {}),
					tostring(def.range), def.fallback and (", falls back to " .. def.fallback) or ""))
			end
		end
		table.insert(lines, 1, ("[sounds] %d engine keys, %d from packs"):format(engine, packs))
		for _, p in ipairs(SoundKeys.Problems or {}) do
			table.insert(lines, ("  ! %s: %s %s"):format(tostring(p.pack), tostring(p.key or "module"), p.text))
		end
		if ctx and ctx.reply then ctx.reply(table.concat(lines, "\n")) end
		return true
	end,
})

local function relayShot(sender, key, _claimed, pitch, volScale)
	if type(key) ~= "string" then return end
	local def = SoundKeys.Get(key)
	if not def then return end
	if not allow(sender, "shot") then return end

	local position = sourceOf(sender)
	if not position then return end
	pitch = number(pitch, 1, 0.5, 2)
	volScale = number(volScale, 1, 0, 1)

	-- Out to its REACH: a gunshot is heard past its range, as distant
	-- gunfire (SoundKeys.Reach).
	forListeners(sender, position, SoundKeys.Reach(key), function(other)
		remote:FireClient(other, "shot", key, position, pitch, volScale)
	end)
end

local function relayLoop(sender, channel, key, pitch, volScale, seq)
	if type(channel) ~= "string" or not SoundKeys.LoopChannels[channel] then return end
	if not allow(sender, "loop") then return end
	seq = number(seq, 0, 0, 2 ^ 31)

	-- STOP goes to everyone. Whoever is hearing it has to be told, and the
	-- server does not keep track of who that is; a stop is a few bytes.
	if key == false or key == nil then
		for _, other in ipairs(Players:GetPlayers()) do
			if other ~= sender then
				remote:FireClient(other, "loop", sender.UserId, channel, false, 1, 0, seq)
			end
		end
		return
	end

	-- Only keys that ARE loops. A one-shot sent as a loop would play on
	-- repeat at every listener until it timed out.
	if type(key) ~= "string" then return end
	local def = SoundKeys.Get(key)
	if not (def and def.loop) then return end

	local position = sourceOf(sender)
	if not position then return end
	pitch = number(pitch, 1, 0.25, 4)   -- a floor's track can be tuned past 2
	volScale = number(volScale, 1, 0, 1)

	-- Culled like a shot. Someone who walks into range hears it from the
	-- next keepalive; someone who walks out stops being told, and times out.
	forListeners(sender, position, def.range, function(other)
		remote:FireClient(other, "loop", sender.UserId, channel, key, pitch, volScale, seq)
	end)
end

remote.OnServerEvent:Connect(function(sender, kind, ...)
	if kind == "shot" then
		relayShot(sender, ...)
	elseif kind == "loop" then
		relayLoop(sender, ...)
	end
end)
