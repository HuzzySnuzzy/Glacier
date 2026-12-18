-- ModuleScript: Player/Flinch
-- BEING HIT by a weapon (HurtInfo, from the server): your view is knocked
-- (FLINCH) and you are slowed for a moment (TAGGING), as CS does both. The
-- view kick is the camera's only -- where your shots go is not changed, so
-- they stay where the server traces them.
--
--   sv_flinch          how hard the view is knocked (1; 0 off): by the damage,
--                      harder to the head, partly away from where the hit came
--   sv_tagging         your speed just after a hit, as a share of it (0.55;
--                      1: not slowed), easing back over sv_tagging_time (0.4 s)
--
-- Falls, hunger and the like (a hurt with a cause and no attacker) neither
-- flinch nor slow you.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local State = require(script.Parent.State)

local Flinch = {}

local RISE = 0.04       -- seconds to the full kick
local RECOVER = 0.35    -- seconds back

local kick = nil        -- { amount = Vector2, at }

local function now() return State.gameTime or 0 end

local function onHurt(info)
	if type(info) ~= "table" or info.weapon ~= true then return end
	local amount = tonumber(info.amount) or 0
	if amount <= 0 or State.dead then return end

	local scale = math.max(tonumber(Config.sv_flinch) or 1, 0)
	if scale > 0 then
		local deg = math.clamp(amount * 0.12, 0.4, 6) * scale
		if info.group == "head" then deg *= 1.5 end
		-- Partly away from where it came: hit from the right, the view goes left.
		local side = (math.random() - 0.5) * 0.4
		local cam = Workspace.CurrentCamera
		if cam and typeof(info.from) == "Vector3" then
			local rel = cam.CFrame:PointToObjectSpace(info.from)
			if rel.Magnitude > 1e-3 then side += math.clamp(rel.X / rel.Magnitude, -1, 1) * 0.6 end
		end
		kick = { amount = Vector2.new(side * deg, deg), at = now() }
	end

	local slow = math.clamp(tonumber(Config.sv_tagging) or 0.55, 0, 1)
	if slow < 1 then
		local time = math.max(tonumber(Config.sv_tagging_time) or 0.4, 0.01)
		State.tagSlow = math.min(slow, State.tagSlow or 1)
		State.tagFor = time
		State.tagUntil = now() + time
	end
end

-- The camera's knock this frame (Visuals adds it to the view punch).
function Flinch.ViewOffset()
	local k = kick
	if not k then return Vector2.zero end
	local t = now() - k.at
	if t < 0 then return Vector2.zero end
	local envelope
	if t < RISE then
		local u = t / RISE
		envelope = 1 - (1 - u) * (1 - u)
	else
		local u = (t - RISE) / RECOVER
		if u >= 1 then
			kick = nil
			return Vector2.zero
		end
		envelope = 1 - u * u * (3 - 2 * u)
	end
	return k.amount * envelope
end

-- Your speed now, as a share (Physics): 1 unless a hit has slowed you.
function Flinch.SpeedScale()
	local untilT = State.tagUntil
	if not untilT then return 1 end
	local left = (untilT - now()) / math.max(State.tagFor or 0.4, 0.01)
	if left <= 0 then
		State.tagUntil, State.tagSlow = nil, nil
		return 1
	end
	local slow = State.tagSlow or 1
	return 1 - (1 - slow) * math.clamp(left, 0, 1)
end

function Flinch.Init()
	task.spawn(function()
		local remote = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("HurtInfo", 30)
		if remote then remote.OnClientEvent:Connect(onHurt) end
	end)
end

return Flinch
