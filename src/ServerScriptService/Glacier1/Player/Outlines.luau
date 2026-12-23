-- ModuleScript: Player/Outlines
--
-- OUTLINES (Roblox Highlights), on your screen only.
--
--   WHAT YOU WOULD USE: the door, the gun on the floor, the wall buy your
--   use key would act on (Player/Interact's target) gets a soft white
--   outline, turning gold and solid as you hold the key (cl_outline_use).
--   YOUR TEAMMATES: outlined through walls, faintly, in a co-op game
--   (mp_coop) or on your own team -- the nearest dozen (cl_outline_team).
--   A bot playing as one of the players (BotPlayer on its body) counts.
--
-- Roblox draws at most 31 Highlights at once, which is why this is kept to
-- these two and never every item in the world.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))
local State = require(script.Parent.State)
local Interact = require(script.Parent.Interact)
local Input = require(script.Parent.Input)

local Outlines = {}

local plr = Players.LocalPlayer

local USE_COLOUR = Color3.fromRGB(240, 244, 250)
local HOLD_COLOUR = Color3.fromRGB(255, 205, 90)
local TEAM_COLOUR = Color3.fromRGB(120, 200, 255)
local MAX_TEAM = 12
local TEAM_RANGE = 600      -- studs: further than this, no outline
local EASE = 14             -- how fast the use outline fades in and out, per second

local folder
local useLight
local useShown = 0          -- 0..1, eased
local useAdornee = nil
local team = {}             -- [Player, or a bot's body] = Highlight
local teamCheck = 0

local function ensureFolder()
	if folder and folder.Parent then return folder end
	folder = Instance.new("Folder")
	folder.Name = "GlacierOutlines"
	folder.Parent = Workspace
	return folder
end

local function highlight(name, depth)
	local h = Instance.new("Highlight")
	h.Name = name
	h.FillTransparency = 1
	h.OutlineTransparency = 1
	h.DepthMode = depth
	h.Enabled = false
	h.Parent = ensureFolder()
	return h
end

-- THE USE OUTLINE ------------------------------------------------------------

local function updateUse(dt)
	local target = Config.Values.cl_outline_use ~= false and not State.menuOpen
		and not Input.IsModal() and Interact.Target() or nil
	local inst = target and target.instance
	if inst and not inst:IsDescendantOf(Workspace) then inst = nil end
	-- A secret (UseHidden) is never outlined.
	if inst and inst:GetAttribute("UseHidden") == true then inst = nil end
	-- A thing with nothing to draw an outline round (an attachment) is skipped.
	if inst and not (inst:IsA("BasePart") or inst:IsA("Model")) then
		inst = inst:FindFirstAncestorWhichIsA("Model") or inst:FindFirstAncestorWhichIsA("BasePart")
	end

	if inst and inst ~= useAdornee then
		-- A new thing: the outline starts over on it, rather than sliding across.
		useAdornee = inst
		useShown = 0
	end
	useShown += ((inst and 1 or 0) - useShown) * math.min(1, EASE * dt)

	if useShown < 0.02 then
		if useLight then useLight.Enabled = false end
		if not inst then useAdornee = nil end
		return
	end
	useLight = useLight or highlight("Use", Enum.HighlightDepthMode.Occluded)
	if useLight.Adornee ~= useAdornee then useLight.Adornee = useAdornee end
	local progress = Interact.HoldProgress() or 0
	useLight.OutlineColor = USE_COLOUR:Lerp(HOLD_COLOUR, math.clamp(progress, 0, 1))
	useLight.OutlineTransparency = 1 - useShown * (0.55 + 0.4 * progress)
	useLight.Enabled = useAdornee ~= nil
end

-- TEAMMATES --------------------------------------------------------------------

local function puppetOf(p)
	local body = Workspace:FindFirstChild(tostring(p.UserId) .. "RawBody")
	local puppet = body and body:FindFirstChild("Puppet")
	if puppet and puppet:GetAttribute("Dead") ~= true then return puppet end
	return nil
end

local function isMate(p)
	if p == plr then return false end
	if Config.Values.mp_coop == true then return true end
	return not plr.Neutral and not p.Neutral and plr.Team ~= nil and p.Team == plr.Team
end

local function updateTeam()
	local want = {}
	if Config.Values.cl_outline_team ~= false and not State.menuOpen then
		local cam = Workspace.CurrentCamera
		local from = cam and cam.CFrame.Position or Vector3.zero
		local list = {}
		local function add(p, puppet)
			local ok, pivot = pcall(puppet.GetPivot, puppet)
			local d = ok and (pivot.Position - from).Magnitude or math.huge
			if d <= TEAM_RANGE then table.insert(list, { p = p, puppet = puppet, d = d }) end
		end
		for _, p in ipairs(Players:GetPlayers()) do
			if isMate(p) then
				local puppet = puppetOf(p)
				if puppet then add(p, puppet) end
			end
		end
		local npcs = Workspace:FindFirstChild("NPCs")
		for _, body in ipairs(npcs and npcs:GetChildren() or {}) do
			local puppet = body:FindFirstChild("Puppet")
			if puppet and puppet:GetAttribute("BotPlayer") == true and puppet:GetAttribute("Dead") ~= true
				and Glacier.SameSide(plr, puppet) then
				add(body, puppet)
			end
		end
		table.sort(list, function(a, b) return a.d < b.d end)
		for i = 1, math.min(#list, MAX_TEAM) do want[list[i].p] = list[i].puppet end
	end

	for p, h in pairs(team) do
		if not want[p] then
			h:Destroy()
			team[p] = nil
		end
	end
	for p, puppet in pairs(want) do
		local bot = not p:IsA("Player")
		local h = team[p] or highlight("Mate_" .. (bot and p.Name or p.UserId), Enum.HighlightDepthMode.AlwaysOnTop)
		team[p] = h
		if h.Adornee ~= puppet then h.Adornee = puppet end
		local on = bot and plr.Team or (not bot and not p.Neutral and p.Team) or nil
		local colour = on and on.TeamColor.Color or TEAM_COLOUR
		h.OutlineColor = colour
		h.OutlineTransparency = 0.55
		h.Enabled = true
	end
end

function Outlines.Update(dt)
	updateUse(math.max(dt or 0, 0))
	-- Teammates come and go slowly: four times a second is plenty.
	local now = os.clock()
	if now >= teamCheck then
		teamCheck = now + 0.25
		updateTeam()
	end
end

return Outlines
