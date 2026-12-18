-- ModuleScript: Player/Drones
-- Draws an engineer's drones and turrets (EngineerServer) on this screen.
--
--   DRONES fly the leg the server names on them (FlyFrom, FlyTo, FlyStart,
--   FlyTime, on GameClock.Shared), eased, with a gentle bob -- the server
--   sets one leg at a time, never a frame.
--   TURRETS turn to what the server says they aim at (AimAt), and back to
--   rest when it says nothing: a designed one's Head, the plain one's box.
--   DEPOTS show their store over them (Materials); a TURRET SITE being built
--   shows how far along it is (BuildProgress).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")

local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))

local Drones = {}

local rest = setmetatable({}, { __mode = "k" })    -- [turret head] = its pivot at rest
local headAim = setmetatable({}, { __mode = "k" }) -- [turret head] = current CFrame
local boards = setmetatable({}, { __mode = "k" })  -- [instance] = BillboardGui

local function ease(a)
	return a * a * (3 - 2 * a)
end

local function drawDrone(drone, now, t)
	local from, to = drone:GetAttribute("FlyFrom"), drone:GetAttribute("FlyTo")
	local start, length = tonumber(drone:GetAttribute("FlyStart")), tonumber(drone:GetAttribute("FlyTime"))
	local pos
	if typeof(from) == "Vector3" and typeof(to) == "Vector3" and start and length and length > 0 then
		local a = math.clamp((now - start) / length, 0, 1)
		pos = from:Lerp(to, ease(a))
	else
		pos = drone:GetPivot().Position
	end
	local heading = (typeof(to) == "Vector3" and typeof(from) == "Vector3") and (to - from) * Vector3.new(1, 0, 1) or nil
	local bob = math.sin(t * 2.4 + (drone:GetAttribute("FlyStart") or 0)) * 0.15
	local cf
	if heading and heading.Magnitude > 0.1 then
		cf = CFrame.lookAt(pos, pos + heading)
	else
		cf = CFrame.new(pos) * (drone:GetPivot() - drone:GetPivot().Position)
	end
	drone:PivotTo(cf + Vector3.new(0, bob, 0))
end

-- What turns: its Head model, or (the plain one-box turret) the box.
local function headOf(turret)
	local head = turret:FindFirstChild("Head")
	if head and head:IsA("Model") then return head end
	return turret.PrimaryPart
end

local function drawTurret(turret, dt)
	local head = headOf(turret)
	if not head then return end
	if not rest[head] then rest[head] = head:GetPivot() end
	local base = rest[head]
	local aim = turret:GetAttribute("AimAt")
	local want = base
	if typeof(aim) == "Vector3" and (aim - base.Position).Magnitude > 0.5 then
		want = CFrame.lookAt(base.Position, aim)
	end
	local now = headAim[head] or base
	now = now:Lerp(want, math.clamp(dt * 10, 0, 1))
	headAim[head] = now
	head:PivotTo(now)
end

local function boardOn(inst, color)
	local gui = boards[inst]
	if gui and gui.Parent then return gui end
	local adornee = inst:IsA("BasePart") and inst or (inst:IsA("Model") and inst.PrimaryPart) or nil
	if not adornee then return nil end
	gui = Instance.new("BillboardGui")
	gui.Name = "GlacierDroneBoard"
	gui.Size = UDim2.fromOffset(160, 26)
	gui.StudsOffset = Vector3.new(0, 3, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = 60
	gui.Adornee = adornee
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 0.4
	label.BackgroundColor3 = Color3.new(0, 0, 0)
	label.TextColor3 = color
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Parent = gui
	gui.Parent = adornee
	boards[inst] = gui
	return gui
end

local function drawBoards()
	for _, depot in ipairs(CollectionService:GetTagged("DroneDepot")) do
		if depot:IsDescendantOf(workspace) then
			local gui = boardOn(depot, Color3.fromRGB(255, 210, 120))
			if gui then
				gui.Text.Text = ("Materials: %d"):format(tonumber(depot:GetAttribute("Materials")) or 0)
			end
		end
	end
	for _, site in ipairs(CollectionService:GetTagged("TurretSite")) do
		local progress = tonumber(site:GetAttribute("BuildProgress"))
		local gui = boards[site]
		if progress and site:IsDescendantOf(workspace) then
			gui = boardOn(site, Color3.fromRGB(140, 220, 255))
			if gui then
				gui.Enabled = true
				gui.Text.Text = ("Building %d%%"):format(math.floor(progress * 100))
			end
		elseif gui then
			gui.Enabled = false
		end
	end
end

local started = false
function Drones.Init()
	if started then return end
	started = true
	local t, boardClock = 0, 0
	RunService.RenderStepped:Connect(function(realDt)
		local dt = GameClock.Delta(realDt)
		t += dt
		local now = GameClock.Shared()   -- the server's FlyStart is on this clock
		for _, drone in ipairs(CollectionService:GetTagged("GlacierDrone")) do
			if drone:IsA("Model") and drone:IsDescendantOf(workspace) then drawDrone(drone, now, t) end
		end
		for _, turret in ipairs(CollectionService:GetTagged("GlacierTurret")) do
			if turret:IsDescendantOf(workspace) then drawTurret(turret, dt) end
		end
		boardClock -= realDt
		if boardClock <= 0 then
			boardClock = 0.25
			drawBoards()
		end
	end)
end

Drones.Init()

return Drones
