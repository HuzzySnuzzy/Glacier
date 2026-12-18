-- ModuleScript: Hud
-- Parent: Player
--
-- What a player needs on screen, and nothing else: health and armour bottom
-- left, what they are holding and its ammo bottom right, and the HOTBAR
-- along the bottom -- every slot, its key, what is in it and its ammo, the
-- held one lit. Plain text, so it reads at any resolution and anyone can
-- restyle it.
--
-- The debug overlays (Player/Debug) used to be the only place health and
-- ammo were shown, which tied seeing your own health to having a page of
-- engine internals on screen. They are off by default now; this is on
-- (cl_hud), and reads the same numbers they do.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Inventory = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Inventory"))
local AmmoTypes = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("AmmoTypes"))
local ItemRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))
local State = require(script.Parent.State)
local Input = require(script.Parent.Input)
local GunLevels = require(script.Parent.GunLevels)

local Hud = {}

local plr = Players.LocalPlayer
local gui, healthLabel, armorLabel, healthFill, weaponLabel, ammoLabel
-- The held gun's level: its bar under the name, "LV 4" by it, and the XP
-- just earned over the ammo count (GunLevels).
local xp = {}
local hotbar, cells = nil, {}
local leftBox, rightBox          -- health, and ammo: their corners swap for touch
local touchLayout = nil          -- the layout last laid out for (State.touchUI)
local lastHotbar = nil   -- what the hotbar last drew, so it only redraws on change
-- WHAT HURT YOU: the last hit, under the health bar, for a few seconds --
-- "-24  soldier (NPC, M4A1)", "-12  fall". Damage from out of sight
-- otherwise reads as coming from nowhere (ScoreServer sends it).
local hurtLabel = nil
local hurtShownAt = -math.huge
local HURT_SHOW = 3

local ACTIVE = Color3.fromRGB(255, 205, 110)
local CELL_BG = Color3.fromRGB(18, 20, 24)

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

-- THE HOTBAR: one cell per slot in play (mp_slots), rebuilt when that
-- changes. Narrower cells past five, so ten still fit across the screen.
local builtCount = 0

local function buildHotbar()
	if hotbar then hotbar:Destroy() end
	table.clear(cells)
	lastHotbar = nil

	local count = Inventory.ActiveCount()
	builtCount = count
	-- Narrower between a phone's thumbs (and tapped to take a slot up).
	local touch = State.touchUI == true
	local width = touch and 66 or (count <= 5 and 120 or 78)

	hotbar = Instance.new("Frame")
	hotbar.BackgroundTransparency = 1
	hotbar.AnchorPoint = Vector2.new(0.5, 1)
	hotbar.Position = UDim2.new(0.5, 0, 1, touch and -6 or -20)
	hotbar.Size = UDim2.fromOffset(count * (width + 6) - 6, 58)
	hotbar.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = hotbar

	local named = not Inventory.FreeSlots()
	for index = 1, count do
		local cell = Instance.new("Frame")
		cell.LayoutOrder = index
		cell.Size = UDim2.fromOffset(width, 58)
		cell.BackgroundColor3 = CELL_BG
		cell.BackgroundTransparency = 0.35
		cell.BorderSizePixel = 0
		cell.Parent = hotbar
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 5)
		corner.Parent = cell
		local stroke = Instance.new("UIStroke")
		stroke.Color = ACTIVE
		stroke.Thickness = 2
		stroke.Enabled = false
		stroke.Parent = cell

		cells[index] = {
			frame = cell,
			stroke = stroke,
			key = label(cell, {
				Position = UDim2.fromOffset(6, 3), Size = UDim2.fromOffset(30, 14),
				TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = Color3.fromRGB(170, 175, 180),
			}),
			-- The slot's name means something only when slots have rules.
			slot = label(cell, {
				AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 3), Size = UDim2.fromOffset(80, 14),
				TextSize = 11, TextXAlignment = Enum.TextXAlignment.Right, Font = Enum.Font.Gotham,
				TextColor3 = Color3.fromRGB(130, 135, 140), Text = named and Inventory.SlotName(index) or "",
			}),
			name = label(cell, {
				Position = UDim2.fromOffset(6, 18), Size = UDim2.new(1, -12, 0, 20),
				TextSize = width > 100 and 15 or (width < 70 and 11 or 12), TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
			}),
			ammo = label(cell, {
				AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -6, 1, -3), Size = UDim2.fromOffset(100, 16),
				TextSize = 13, TextXAlignment = Enum.TextXAlignment.Right, Font = Enum.Font.GothamMedium,
				TextColor3 = Color3.fromRGB(200, 205, 210),
			}),
		}
	end
end

function Hud.Init()
	gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	-- Clear of a phone's notch or Dynamic Island, its corners and home bar
	-- (nothing, on a monitor).
	pcall(function() gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets end)
	gui.DisplayOrder = 1
	gui.Parent = plr:WaitForChild("PlayerGui")

	local left = Instance.new("Frame")
	leftBox = left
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

	hurtLabel = label(left, {
		Position = UDim2.fromOffset(0, 54), Size = UDim2.fromOffset(340, 16),
		TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromRGB(240, 125, 110), Text = "", TextTransparency = 1, TextStrokeTransparency = 1,
	})
	task.spawn(function()
		local remote = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("HurtInfo", 30)
		if not remote then return end
		remote.OnClientEvent:Connect(function(info)
			if type(info) ~= "table" or Config.cl_hurtinfo == false then return end
			hurtLabel.Text = ("-%d  %s"):format(math.floor((tonumber(info.amount) or 0) + 0.5), tostring(info.source or "?"))
			hurtShownAt = os.clock()
		end)
	end)

	local right = Instance.new("Frame")
	rightBox = right
	right.BackgroundTransparency = 1
	right.AnchorPoint = Vector2.new(1, 1)
	right.Position = UDim2.new(1, -20, 1, -20)
	right.Size = UDim2.fromOffset(260, 74)
	right.Parent = gui

	xp.bar = Instance.new("Frame")
	xp.bar.AnchorPoint = Vector2.new(1, 0)
	xp.bar.Position = UDim2.new(1, 0, 0, 66)
	xp.bar.Size = UDim2.fromOffset(150, 4)
	xp.bar.BackgroundColor3 = Color3.fromRGB(40, 46, 56)
	xp.bar.BackgroundTransparency = 0.25
	xp.bar.BorderSizePixel = 0
	xp.bar.Visible = false
	xp.bar.Parent = right
	xp.fill = Instance.new("Frame")
	xp.fill.Size = UDim2.fromScale(0, 1)
	xp.fill.BackgroundColor3 = Color3.fromRGB(120, 200, 255)
	xp.fill.BorderSizePixel = 0
	xp.fill.Parent = xp.bar
	xp.level = label(right, {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -156, 0, 61), Size = UDim2.fromOffset(70, 14),
		TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right, Font = Enum.Font.GothamBold,
		TextColor3 = Color3.fromRGB(150, 205, 255), Text = "",
	})
	xp.gain = label(right, {
		Position = UDim2.fromOffset(0, -20), Size = UDim2.new(1, 0, 0, 18),
		TextSize = 15, TextXAlignment = Enum.TextXAlignment.Right, Font = Enum.Font.GothamBold,
		TextColor3 = Color3.fromRGB(255, 214, 120), Text = "",
	})

	ammoLabel = label(right, {
		Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, 0, 0, 36),
		TextSize = 34, TextXAlignment = Enum.TextXAlignment.Right, Text = "",
	})
	weaponLabel = label(right, {
		Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, 0, 0, 20),
		TextSize = 16, TextXAlignment = Enum.TextXAlignment.Right,
		Font = Enum.Font.GothamMedium, TextColor3 = Color3.fromRGB(200, 205, 210), Text = "",
	})

	buildHotbar()
end

local function count(n)
	if n == nil then return "-" end
	if n == math.huge then return "" end
	return tostring(math.floor(n))
end

local function displayName(class)
	local stats = ItemRegistry.Stats(class)
	return (stats and type(stats.name) == "string" and stats.name ~= "") and stats.name or tostring(class)
end

-- The key a slot is on, as the player bound it -- not as it shipped. On a
-- controller, only a pad button: the slots are not on one by default (RB and
-- LB step through them), and a "1" under a slot is no use to a thumb.
local function keyFor(index)
	return Input.KeyLabel("slot" .. index, true) or ""
end

local function updateHotbar()
	if Inventory.ActiveCount() ~= builtCount then buildHotbar() end
	hotbar.Visible = Config.cl_hotbar ~= false
	if not hotbar.Visible then return end

	-- What would be drawn, as one string: the cells are rebuilt only when it
	-- changes, which is almost never between two frames.
	local parts = { tostring(State.activeSlot) }
	local rows = {}
	for index = 1, builtCount do
		local item = Inventory.Get(State, index)
		local row = { key = keyFor(index) }
		if item then
			row.name = displayName(item.class)
			if (item.count or 1) > 1 then
				row.ammo = "x" .. item.count
			elseif item.usesAmmo then
				-- The held weapon's live count; the others as they were left.
				local held = index == State.activeSlot
				local mag = held and State.currentAmmo or item.ammo
				-- A gun of an ammo class shows its pool (shared with the
				-- others of its class) plus what it carries itself.
				local reserve = held and State.reserveAmmo or Inventory.Reserve(State, item)
				row.ammo = ("%s / %s"):format(count(mag), count(reserve))
			end
		end
		rows[index] = row
		table.insert(parts, ("%s|%s|%s"):format(row.key, row.name or "", row.ammo or ""))
	end
	local signature = table.concat(parts, ";")
	if signature == lastHotbar then return end
	lastHotbar = signature

	for index, cell in ipairs(cells) do
		local row = rows[index]
		local active = index == State.activeSlot
		cell.key.Text = row.key
		cell.name.Text = row.name or "empty"
		cell.name.TextColor3 = row.name and Color3.new(1, 1, 1) or Color3.fromRGB(110, 115, 120)
		cell.ammo.Text = row.ammo or ""
		cell.stroke.Enabled = active
		cell.frame.BackgroundTransparency = active and 0.15 or 0.4
	end
end

-- ON A TOUCH SCREEN health and ammo go up to the top corners, below
-- Roblox's own buttons, out from under your thumbs; the hotbar narrows.
local function applyLayout(touch)
	touchLayout = touch
	pcall(function()
		gui.ScreenInsets = touch and Enum.ScreenInsets.CoreUISafeInsets or Enum.ScreenInsets.DeviceSafeInsets
	end)
	if leftBox then
		leftBox.AnchorPoint = touch and Vector2.zero or Vector2.new(0, 1)
		leftBox.Position = touch and UDim2.fromOffset(14, 6) or UDim2.new(0, 20, 1, -20)
	end
	if rightBox then
		rightBox.AnchorPoint = touch and Vector2.new(1, 0) or Vector2.new(1, 1)
		rightBox.Position = touch and UDim2.new(1, -14, 0, 6) or UDim2.new(1, -20, 1, -20)
	end
	-- The XP just earned: over the ammo, or under the box at the top.
	if xp.gain then xp.gain.Position = touch and UDim2.fromOffset(0, 78) or UDim2.fromOffset(0, -20) end
	buildHotbar()
end

-- The hotbar slot under a point on screen (a touch), or nil.
function Hud.SlotAt(pos)
	if not (gui and gui.Enabled and hotbar and hotbar.Visible) then return nil end
	for index, cell in pairs(cells) do
		local at, size = cell.frame.AbsolutePosition, cell.frame.AbsoluteSize
		if pos.X >= at.X and pos.X <= at.X + size.X and pos.Y >= at.Y and pos.Y <= at.Y + size.Y then
			return index
		end
	end
	return nil
end

function Hud.Update()
	if not gui then return end
	if (State.touchUI == true) ~= touchLayout then applyLayout(State.touchUI == true) end
	local puppet = State.playerPuppet
	local alive = State.playerBody ~= nil and puppet ~= nil and puppet.Parent ~= nil
		and puppet:GetAttribute("Dead") ~= true
	-- Not under the main/pause menu: health, ammo and the hotbar are not
	-- left on show behind it.
	gui.Enabled = Config.cl_hud ~= false and alive and not State.menuOpen
	if not gui.Enabled then return end

	if hurtLabel then
		local age = os.clock() - hurtShownAt
		local fade = age < HURT_SHOW and math.clamp((age - (HURT_SHOW - 0.6)) / 0.6, 0, 1) or 1
		hurtLabel.TextTransparency = fade
		hurtLabel.TextStrokeTransparency = math.max(0.6, fade)   -- the outline goes with it
	end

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
	local held = Inventory.Get(State, State.activeSlot)
	if s then
		weaponLabel.Text = type(s.name) == "string" and s.name or ""
		if held and (held.count or 1) > 1 then
			-- A stack in hand (ten bandages): how many, where ammo would be.
			ammoLabel.Text = "x" .. held.count
		elseif type(s.magSize) == "number" and s.magSize ~= math.huge then
			ammoLabel.Text = ("%s / %s"):format(count(State.currentAmmo), count(State.reserveAmmo))
			-- Which pool it reloads from, for a gun of an ammo class, under
			-- the count with its name: "AK47  ·  Rifle Ammo".
			local kind = Inventory.AmmoType(held)
			local def = kind and AmmoTypes.Def(kind)
			if def then weaponLabel.Text = weaponLabel.Text .. "  \u{00B7}  " .. def.name end
		else
			ammoLabel.Text = ""
		end
	else
		weaponLabel.Text, ammoLabel.Text = "", ""
	end

	-- The held gun's level.
	if xp.bar then
		local isGun = s and type(s.fireRate) == "number" and s.slot ~= "melee" and held ~= nil
		if isGun and GunLevels.On() and GunLevels.Loaded() then
			local _, level, into, need = GunLevels.Get(held.class)
			xp.bar.Visible = true
			xp.fill.Size = UDim2.fromScale(need == math.huge and 1 or math.clamp(into / need, 0, 1), 1)
			xp.level.Text = need == math.huge and "LV MAX" or ("LV " .. level)
		else
			xp.bar.Visible = false
			xp.level.Text = ""
		end
		local amount, ago = GunLevels.LastGain()
		if amount > 0 and ago < 1.8 then
			xp.gain.Text = ("+%d XP"):format(amount)
			xp.gain.TextTransparency = ago < 1.2 and 0 or (ago - 1.2) / 0.6
		else
			xp.gain.Text = ""
		end
	end

	updateHotbar()
end

return Hud
