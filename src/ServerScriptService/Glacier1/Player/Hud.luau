-- ModuleScript: Hud
-- Parent: Player
--
-- What a player needs on screen, and nothing else: health and armour bottom
-- left; the rounds in the gun, the count and the grenades bottom right
-- (Player/AmmoHud); and what you carry along the bottom (Player/Hotbar). Drawn
-- with the engine's plain pictures (GlacierModules/HudKit), its letters and
-- colours GlacierModules/HudImages'; without the pictures, plain shapes.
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
local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))
local State = require(script.Parent.State)
local Input = require(script.Parent.Input)
local GunLevels = require(script.Parent.GunLevels)
local MyCareer = require(script.Parent.MyCareer)
local HudImages = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("HudImages"))
local HudKit = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("HudKit"))
local HudMotion = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("HudMotion"))
local TouchHud = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("TouchHud"))
local AmmoHud = require(script.Parent.AmmoHud)
local Hotbar = require(script.Parent.Hotbar)
local CoreDial = require(script.Parent.CoreDial)

local Hud = {}

local plr = Players.LocalPlayer
local gui, healthLabel, armorLabel, healthFill, healthBar
local shieldIcon, helmetIcon
local pictures = false            -- there are pictures of those two
-- The held gun's level: its bar under the name, up with it or as XP comes
-- in, and the XP just earned beside it (GunLevels).
local xp = {}
local leftBox, rightBox          -- health, and ammo: their corners swap for touch
local relaid = true              -- to be laid out again (TouchHud says when)
local fits = {}                  -- the UIScales of the two corners
-- WHAT HURT YOU: the last hit, under the health bar, for a few seconds --
-- "-24  soldier (NPC, M4A1)", "-12  fall". Damage from out of sight
-- otherwise reads as coming from nowhere (ScoreServer sends it).
local hurtLabel = nil
local hurtShownAt = -math.huge
local HURT_SHOW = 3

local LOOK = HudImages.Look

local function label(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = LOOK.font
	l.TextColor3 = LOOK.text
	l.TextStrokeTransparency = 0.6
	l.Text = ""   -- (a new one says "Label")
	for key, value in pairs(props) do l[key] = value end
	l.Parent = parent
	return l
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
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Global   -- (smears under everything)
	gui.Parent = plr:WaitForChild("PlayerGui")

	-- (Each corner in a mount of its own: it hangs in front of you.)
	local left = Instance.new("Frame")
	leftBox = left
	left.BackgroundTransparency = 1
	left.AnchorPoint = Vector2.new(0, 1)
	left.Position = UDim2.new(0, 20, 1, -20)
	left.Size = UDim2.fromOffset(220, 70)
	left.Parent = HudMotion.Mount(gui, -0.85, 0.9)

	HudImages.Back(left, {
		Position = UDim2.fromOffset(-40, -12), Size = UDim2.fromOffset(290, 84), Rotation = 180,
	}, Color3.new(0, 0, 0))
	healthLabel = label(left, {
		Position = UDim2.fromOffset(0, 0), Size = UDim2.fromOffset(74, 38),
		TextSize = 40, TextXAlignment = Enum.TextXAlignment.Left, Text = "100",
	})
	shieldIcon = Instance.new("ImageLabel")
	shieldIcon.BackgroundTransparency = 1
	shieldIcon.Position, shieldIcon.Size = UDim2.fromOffset(78, 11), UDim2.fromOffset(20, 20)
	shieldIcon.Parent = left
	helmetIcon = Instance.new("ImageLabel")
	helmetIcon.BackgroundTransparency = 1
	helmetIcon.Position, helmetIcon.Size = UDim2.fromOffset(140, 10), UDim2.fromOffset(23, 23)
	helmetIcon.Parent = left
	pictures = HudKit.Icon(shieldIcon, "shield", LOOK.dim) or HudImages.Put(shieldIcon, "shield", LOOK.dim)
	if not HudKit.Icon(helmetIcon, "helmet", LOOK.dim) then HudImages.Put(helmetIcon, "helmet", LOOK.dim) end
	armorLabel = label(left, {
		Position = UDim2.fromOffset(pictures and 102 or 80, 8), Size = UDim2.fromOffset(110, 26),
		TextSize = 26, TextXAlignment = Enum.TextXAlignment.Left, Text = "",
	})
	-- (Cut off at how much there is, not squeezed: its slanted end stays as it is.)
	local back = HudKit.Plate(left, "bar", { Position = UDim2.fromOffset(0, 41), Size = UDim2.fromOffset(172, 9) })
	healthFill = Instance.new("Frame")
	healthFill.BackgroundTransparency = 1
	healthFill.ClipsDescendants = true
	healthFill.Size = UDim2.fromScale(1, 1)
	healthFill.Parent = back
	healthBar = HudKit.Plate(healthFill, "fill", { Position = UDim2.fromOffset(2, 2), Size = UDim2.fromOffset(168, 5), ZIndex = 2 })

	hurtLabel = label(left, {
		Position = UDim2.fromOffset(0, 52), Size = UDim2.fromOffset(340, 18),
		TextSize = 19, TextXAlignment = Enum.TextXAlignment.Left,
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
	right.Size = UDim2.fromOffset(320, 78)
	right.Parent = HudMotion.Mount(gui, 0.8, 0.9)
	AmmoHud.Init(right, gui)
	fits.left, fits.right = Instance.new("UIScale"), Instance.new("UIScale")
	fits.left.Parent, fits.right.Parent = left, right
	TouchHud.Connect(function() relaid = true end)

	xp.bar = Instance.new("Frame")
	xp.bar.AnchorPoint = Vector2.new(1, 0)
	xp.bar.Position = UDim2.new(1, 0, 0, 80)
	xp.bar.Size = UDim2.fromOffset(150, 3)
	xp.bar.BackgroundColor3 = Color3.new(0, 0, 0)
	xp.bar.BorderSizePixel = 0
	xp.bar.Visible = false
	xp.bar.Parent = right
	xp.fill = Instance.new("Frame")
	xp.fill.Size = UDim2.fromScale(0, 1)
	xp.fill.BackgroundColor3 = LOOK.key
	xp.fill.BorderSizePixel = 0
	xp.fill.Parent = xp.bar
	xp.gain = label(right, {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -158, 0, 70), Size = UDim2.fromOffset(200, 18),
		TextSize = 19, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = LOOK.key, Text = "",
	})

	Hotbar.Init(HudMotion.Mount(gui, 0, 0.9))
end

local function displayName(class)
	local stats = ItemRegistry.Stats(class)
	return (stats and type(stats.name) == "string" and stats.name ~= "") and stats.name or tostring(class)
end

-- ON A PHONE health and ammo go up to the top, out from under your thumbs,
-- and all of it smaller: where TouchHud's plan has it.
local function applyLayout()
	local plan = TouchHud.Now()
	fits.left.Scale, fits.right.Scale = 1, plan and plan.gun.scale or 1
	if plan then
		TouchHud.Put(leftBox, fits.left, plan.health)
		AmmoHud.Home(Vector2.new(1, 0), UDim2.fromOffset(plan.device.right - 6, plan.device.y + 6))
	else
		leftBox.AnchorPoint, leftBox.Position = Vector2.new(0, 1), UDim2.new(0, 20, 1, -20)
		AmmoHud.Home(Vector2.new(1, 1), UDim2.new(1, -20, 1, -20))
	end
	-- (What hurt you: beside it there, not under it.)
	hurtLabel.Position = plan and UDim2.fromOffset(170, 32) or UDim2.fromOffset(0, 52)
	xp.gain.Position = plan and UDim2.new(1, 0, 0, 85) or UDim2.new(1, -158, 0, 70)
	AmmoHud.Note(plan and plan.note)
	Hotbar.Layout()
end

-- Rounds came in for one of your guns (its item): "+17  AK-47".
function Hud.GainedAmmo(n, item)
	if gui and item then AmmoHud.Gained(os.clock(), n, displayName(ItemRegistry.BaseOf(item.class) or item.class)) end
end

-- The inventory slot under a point on screen (a touch), or nil.
function Hud.SlotAt(pos)
	return gui and gui.Enabled and Hotbar.SlotAt(pos) or nil
end

function Hud.Update()
	if not gui then return end
	if relaid then
		relaid = false
		applyLayout()
	end
	local puppet = State.playerPuppet
	local alive = State.playerBody ~= nil and puppet ~= nil and puppet.Parent ~= nil
		and puppet:GetAttribute("Dead") ~= true
	-- Not under the main/pause menu: health, ammo and what you carry are not
	-- left on show behind it.
	gui.Enabled = Config.cl_hud ~= false and alive and not State.menuOpen
	CoreDial.Shown(gui.Enabled)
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
	local color = frac > 0.5 and LOOK.text or frac > 0.25 and Color3.fromRGB(240, 190, 90) or LOOK.low
	healthLabel.TextColor3 = color
	HudKit.Tint(healthBar, color)

	local armor = puppet:GetAttribute("Armor") or 0
	local helmet = puppet:GetAttribute("Helmet") == true
	shieldIcon.Visible = pictures and armor > 0
	helmetIcon.Visible = pictures and armor > 0 and helmet
	armorLabel.Text = armor <= 0 and ""
		or pictures and tostring(math.floor(armor))
		or ("%d ARMOUR%s"):format(math.floor(armor), helmet and " +H" or "")

	-- What is in your hands.
	local now = os.clock()
	local s = State.currentWeaponStats
	local held = Inventory.Get(State, State.activeSlot)
	local isGun = s and type(s.fireRate) == "number" and s.slot ~= "melee" and held ~= nil
	local levels = isGun and GunLevels.On() and GunLevels.Loaded()
	local level, into, need
	if levels then
		local _
		_, level, into, need = GunLevels.Get(held.class)
	end
	local hand = nil
	if s then
		-- After its name: the pool it reloads from (a gun of an ammo class),
		-- and its level.
		local kind = held and Inventory.AmmoType(held)
		local def = kind and AmmoTypes.Def(kind)
		hand = {
			class = held and held.class, slot = State.activeSlot, stats = s,
			mag = State.currentAmmo, reserve = State.reserveAmmo,
			stack = held and (held.count or 1) > 1 and held.count or nil,
			reloading = State.isReloading == true,
			key = (Input.UsingPad and Input.UsingPad() and Input.KeyMark("+usereload", true)) or Input.KeyMark("+reload"),
			note = (def and ("  \u{00B7}  " .. def.name) or "")
				.. (levels and ("  \u{00B7}  " .. (need == math.huge and "LV MAX" or "LV " .. level)) or ""),
		}
	end
	-- Grenades, whichever slot or pocket they are in; tactical ones (`throwable.
	-- tactical = true`) apart.
	if now >= (Hud.grenadesAt or 0) then
		Hud.grenadesAt = now + 0.2
		local n, tactical = 0, 0
		for i = 1, Inventory.SLOT_COUNT do
			local item = Inventory.Get(State, i)
			local stats = item and ItemRegistry.Stats(item.class)
			if type(stats) == "table" and type(stats.throwable) == "table" then
				local these = math.max(tonumber(item.count) or 1, 1)
				if stats.throwable.tactical == true then tactical = tactical + these else n = n + these end
			end
		end
		Hud.grenades, Hud.tacticals = n, tactical
	end
	-- What draws the ammo: the mode's own device, else the engine's (Player/CoreDial),
	-- else the plain one (which does not tell grenades apart: all of them).
	local face = Glacier.ammoFace or CoreDial.Face() or nil
	local solid = AmmoHud.Update(now, hand, (Hud.grenades or 0) + (face and 0 or Hud.tacticals or 0), face, Hud.tacticals)

	-- The held gun's level: with its name, and as XP comes in.
	local amount, ago = GunLevels.LastGain()
	local earned = amount > 0 and math.clamp((1.8 - ago) / 0.6, 0, 1) or 0
	-- (And the credits that came with it: Player/MyCareer.)
	local credits, since = MyCareer.LastGain()
	local paid = credits > 0 and math.clamp((1.8 - since) / 0.6, 0, 1) or 0
	xp.gain.Text = (earned > 0 and ("+%d XP"):format(amount) or "") .. (earned > 0 and paid > 0 and "   " or "") .. (paid > 0 and ("+%d CR"):format(credits) or "")
	earned = math.max(earned, paid)
	xp.gain.TextTransparency = 1 - earned
	xp.gain.TextStrokeTransparency = 1 - 0.4 * earned
	local lit = levels and math.max(solid, earned) or 0
	xp.bar.Visible = lit > 0
	if lit > 0 then
		xp.fill.Size = UDim2.fromScale(need == math.huge and 1 or math.clamp(into / need, 0, 1), 1)
		xp.fill.BackgroundTransparency = 1 - lit
		xp.bar.BackgroundTransparency = 1 - 0.55 * lit
	end

	Hotbar.Update()
end

return Hud
