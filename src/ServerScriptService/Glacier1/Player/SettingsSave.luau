-- ModuleScript: SettingsSave
-- Parent: Player
--
-- YOUR SETTINGS AND KEY BINDS, KEPT BETWEEN SESSIONS (SaveServer, section
-- "settings" of your save). On joining, it asks the server for them and puts
-- them back; from then on whatever you change -- a slider in Settings, a
-- bind, a cvar typed in the console -- is sent a couple of seconds later.
--
-- Only your own CLIENT cvars, and only those you have moved off their
-- default; never a server or cheat one. Every bind set (on foot, driving).
-- A pack's client cvar saved last time but not defined yet when the save
-- arrives is held and put back once the pack defines it, and is kept in the
-- save meanwhile rather than dropped.
--
-- One saved under a name it has had since (Config.NameOf) goes to the one it has now, and
-- is saved under that from then on.
--
-- cl_save_settings 0: nothing more is sent (what was saved stays saved).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Input = require(script.Parent.Input)

local SettingsSave = {}

local F = Config.FCVAR
local DEBOUNCE = 2   -- seconds after the last change before it is sent

local remote = nil
local ready = false       -- the saved settings are back: changes from here on are the player's
local applying = false    -- putting them back: those changes are not news
local dirtyAt = nil
local pending = {}        -- saved cvars not defined yet: [key] = saved value
local failed = false      -- the server's remote never appeared
local store = nil         -- where the server keeps them: "datastore", "memory" or "off"
local lastSent = nil      -- os.clock() of the last send

local function saveable(key)
	local flag = Config.Flags[key]
	return flag ~= nil and bit32.band(flag, F.REPLICATED) == 0 and bit32.band(flag, F.CHEAT) == 0
end

local function encode(v)
	if typeof(v) == "Color3" then return { "c3", v.R, v.G, v.B } end
	local t = type(v)
	if t == "number" or t == "boolean" or t == "string" then return v end
	return nil
end

local function decode(v)
	if type(v) == "table" and v[1] == "c3" then
		return Color3.new(tonumber(v[2]) or 0, tonumber(v[3]) or 0, tonumber(v[4]) or 0)
	end
	return v
end

local function snapshot()
	local cvars = {}
	for key, value in pairs(Config.Values) do
		if saveable(key) and value ~= Config.Defaults[key] then
			local e = encode(value)
			if e ~= nil then cvars[key] = e end
		end
	end
	for key, value in pairs(pending) do
		if cvars[key] == nil then cvars[key] = value end
	end
	return { cvars = cvars, binds = Input.SaveBindings() }
end

local function changed()
	if ready and not applying then dirtyAt = os.clock() end
end

local function applyCvar(key, value)
	key = Config.NameOf(key)
	if Config.Values[key] == nil then
		pending[key] = value
		return
	end
	if saveable(key) then
		pcall(Config.Set, key, decode(value))
	end
	pending[key] = nil
end

local function apply(packet)
	if type(packet) ~= "table" then packet = {} end
	if type(packet.store) == "string" then store = packet.store end
	applying = true
	if type(packet.cvars) == "table" then
		for key, value in pairs(packet.cvars) do
			local now = type(key) == "string" and Config.NameOf(key)
			if now and (now == key or packet.cvars[now] == nil) then applyCvar(key, value) end
		end
	end
	local binds = packet.binds
	if type(binds) == "table" and (type(binds.player) == "table" or type(binds.vehicle) == "table") then
		local ok, err = pcall(Input.LoadBindings, binds)
		if not ok then warn("[SettingsSave] binds: " .. tostring(err)) end
	end
	applying = false
	ready = true
	dirtyAt = nil
end

function SettingsSave.Init()
	remote = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("SettingsSync", 30)
	if not remote then
		failed = true
		warn("[SettingsSave] no SettingsSync remote -- settings will not be kept")
		return
	end

	remote.OnClientEvent:Connect(function(verb, packet)
		if verb == "settings" then apply(packet) end
	end)

	Config.OnAnyChange(function(key)
		if saveable(key) then
			pending[key] = nil   -- set by hand: the held value no longer applies
			changed()
		end
	end)
	Input.BindingChanged.Event:Connect(changed)

	remote:FireServer("get")

	-- Sending, a little after the last change; and the held cvars of packs
	-- that define theirs late.
	task.spawn(function()
		while true do
			task.wait(0.5)
			if next(pending) then
				applying = true
				for key, value in pairs(table.clone(pending)) do
					if Config.Values[key] ~= nil then applyCvar(key, value) end
				end
				applying = false
			end
			if ready and dirtyAt and os.clock() - dirtyAt >= DEBOUNCE then
				dirtyAt = nil
				if Config.cl_save_settings ~= false then
					remote:FireServer("put", snapshot())
					lastSent = os.clock()
				end
			end
		end
	end)
end

-- Send now (the settings menu's Done, say), if anything changed.
function SettingsSave.Flush()
	if ready and dirtyAt and remote and Config.cl_save_settings ~= false then
		dirtyAt = nil
		remote:FireServer("put", snapshot())
		lastSent = os.clock()
	end
end

-- For the settings menu's footer. state: "loading" (not back from the
-- server yet), "unavailable" (no server to send to), "pending" (a change
-- waiting to go), "saved". store: what the server said it keeps them in --
-- "datastore", "memory" (no API access: this session only) or "off".
function SettingsSave.Status()
	local state
	if failed then
		state = "unavailable"
	elseif not remote or not ready then
		state = "loading"
	elseif dirtyAt then
		state = "pending"
	else
		state = "saved"
	end
	return { state = state, store = store, sentAt = lastSent }
end

return SettingsSave
