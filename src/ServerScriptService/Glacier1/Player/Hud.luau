-- ModuleScript: Hud
-- Parent: Player
--
-- What a player needs on screen, and nothing else: health and armour bottom
-- left, what they are holding and its ammo bottom right. Plain text, so it
-- reads at any resolution and anyone can restyle it.
--
-- The debug overlays (Player/Debug) used to be the only place health and
-- ammo were shown, which tied seeing your own health to having a page of
-- engine internals on screen. They are off by default now; this is on
-- (cl_hud), and reads the same numbers they do.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local State = require(script.Parent.State)

local Hud = {}

local plr = Players.LocalPlayer
local gui, healthLabel, armorLabel, healthFill, weaponLabel, ammoLabel

local function label(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextStrokeTransparency = 0.6
	for key, value in pairs(props) do l[key] = value end
	l.Parent = parent
	return l
end

function Hud.Init()
	gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 1
	gui.Parent = plr:WaitForChild("PlayerGui")

	local left = Instance.new("Frame")
	left.BackgroundTransparency = 1
	left.AnchorPoint = Vector2.new(0, 1)
	left.Position = UDim2.new(0, 20, 1, -20)
	left.Size = UDim2.fromOffset(220, 70)
	left.Parent = gui

	healthLabel = label(left, {
		Position = UDim2.fromOffset(0, 0), Size = UDim2.fromOffset(120, 36),
		TextSize = 34, TextXAlignment = Enum.TextXAlignment.Left, Text = "100",
	})
	armorLabel = label(left, {
		Position = UDim2.fromOffset(110, 8), Size = UDim2.fromOffset(110, 26),
		TextSize = 20, TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromRGB(150, 190, 255), Text = "",
	})
	local back = Instance.new("Frame")
	back.BackgroundColor3 = Color3.fromRGB(20, 20, 24)
	back.BackgroundTransparency = 0.4
	back.BorderSizePixel = 0
	back.Position = UDim2.fromOffset(0, 42)
	back.Size = UDim2.fromOffset(200, 8)
	back.Parent = left
	healthFill = Instance.new("Frame")
	healthFill.BorderSizePixel = 0
	healthFill.Size = UDim2.fromScale(1, 1)
	healthFill.Parent = back

	local right = Instance.new("Frame")
	right.BackgroundTransparency = 1
	right.AnchorPoint = Vector2.new(1, 1)
	right.Position = UDim2.new(1, -20, 1, -20)
	right.Size = UDim2.fromOffset(260, 70)
	right.Parent = gui

	ammoLabel = label(right, {
		Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, 0, 0, 36),
		TextSize = 34, TextXAlignment = Enum.TextXAlignment.Right, Text = "",
	})
	weaponLabel = label(right, {
		Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, 0, 0, 20),
		TextSize = 16, TextXAlignment = Enum.TextXAlignment.Right,
		Font = Enum.Font.GothamMedium, TextColor3 = Color3.fromRGB(200, 205, 210), Text = "",
	})
end

local function count(n)
	if n == nil then return "-" end
	if n == math.huge then return "" end
	return tostring(math.floor(n))
end

function Hud.Update()
	if not gui then return end
	local puppet = State.playerPuppet
	local alive = State.playerBody ~= nil and puppet ~= nil and puppet.Parent ~= nil
		and puppet:GetAttribute("Dead") ~= true
	gui.Enabled = Config.cl_hud ~= false and alive
	if not gui.Enabled then return end

	local hp = puppet:GetAttribute("Health") or 100
	local maxHp = math.max(puppet:GetAttribute("MaxHealth") or 100, 1)
	local frac = math.clamp(hp / maxHp, 0, 1)
	healthLabel.Text = tostring(math.max(math.ceil(hp), 0))
	healthFill.Size = UDim2.fromScale(frac, 1)
	local color = frac > 0.5 and Color3.fromRGB(235, 235, 235)
		or frac > 0.25 and Color3.fromRGB(240, 190, 90)
		or Color3.fromRGB(235, 90, 80)
	healthLabel.TextColor3 = color
	healthFill.BackgroundColor3 = color

	local armor = puppet:GetAttribute("Armor") or 0
	armorLabel.Text = armor > 0
		and (("%d%s"):format(math.floor(armor), puppet:GetAttribute("Helmet") == true and " +H" or ""))
		or ""

	local s = State.currentWeaponStats
	if s then
		weaponLabel.Text = type(s.name) == "string" and s.name or ""
		if type(s.magSize) == "number" and s.magSize ~= math.huge then
			ammoLabel.Text = ("%s / %s"):format(count(State.currentAmmo), count(State.reserveAmmo))
		else
			ammoLabel.Text = ""
		end
	else
		weaponLabel.Text, ammoLabel.Text = "", ""
	end
end

return Hud
