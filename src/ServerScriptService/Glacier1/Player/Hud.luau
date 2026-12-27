-- ModuleScript: Hud
-- Parent: Player
--
-- What a player needs on screen, and nothing else, after World at War's:
-- health and armour bottom left; the rounds in the gun, the count and the
-- grenades bottom right (Player/AmmoHud); and the HOTBAR along the bottom --
-- every slot, its key, what is in it and its ammo, the held one lit -- up for
-- a moment as you switch, then out of the way (cl_hotbar_fade; it stays on a
-- touch screen, where it is tapped, and with more than five slots). Its look
-- and its pictures are GlacierModules/HudImages; without them plain shapes.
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
local HudMotion = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("HudMotion"))
local TouchHud = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("TouchHud"))
local ButtonIcons = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ButtonIcons"))
local AmmoHud = require(script.Parent.AmmoHud)
local CoreDial = require(script.Parent.CoreDial)

local Hud = {}

local plr = Players.LocalPlayer
local gui, healthLabel, armorLabel, healthFill
local shieldIcon, helmetIcon
-- The held gun's level: its bar under the name, up with it or as XP comes
-- in, and the XP just earned beside it (GunLevels).
local xp = {}
local hotbar, cells = nil, {}
local leftBox, rightBox          -- health, and ammo: their corners swap for touch
local under = nil                -- what the hotbar hangs in (HudMotion)
local touchLayout = false        -- it is laid out for a phone
local relaid = true              -- to be laid out again (TouchHud says when)
local fits = {}                  -- the UIScales of the two corners
local lastHotbar = nil   -- what the hotbar last drew, so it only redraws on change
-- WHAT HURT YOU: the last hit, under the health bar, for a few seconds --
-- "-24  soldier (NPC, M4A1)", "-12  fall". Damage from out of sight
-- otherwise reads as coming from nowhere (ScoreServer sends it).
local hurtLabel = nil
local hurtShownAt = -math.huge
local HURT_SHOW = 3

local LOOK = HudImages.Look
-- The hotbar: how long it is up after a switch, and to come and go.
local BAR_SHOW, BAR_FADE = 2.4, 0.3
local bar = { solid = 1, at = -math.huge, slot = nil, drawn = nil }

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

-- THE HOTBAR: one cell per slot in play (mp_slots), rebuilt when that
-- changes. Narrower cells past five, so ten still fit across the screen.
local builtCount = 0

local function buildHotbar()
	if hotbar then hotbar:Destroy() end
	table.clear(cells)
	lastHotbar = nil

	local count = Inventory.ShownCount()
	builtCount = count
	-- Between a phone's thumbs, tapped to take a gun up: narrow, a name and
	-- its rounds, and only what you have.
	local phone = touchLayout and TouchHud.Now() or nil
	local room = phone and phone.guns
	local width = room and math.clamp(math.floor((room.w + 6) / math.max(count, 1)) - 6, 24, 84) or (count <= 5 and 120 or 78)
	local high = room and room.h or 58

	hotbar = Instance.new("Frame")
	hotbar.BackgroundTransparency = 1
	hotbar.AnchorPoint = Vector2.new(0.5, 1)
	hotbar.Position = room and UDim2.fromOffset(room.middle, room.y + high) or UDim2.new(0.5, 0, 1, -20)
	hotbar.Size = UDim2.fromOffset(count * (width + 6) - 6, high)
	hotbar.Parent = under
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = hotbar

	local named = not Inventory.FreeSlots()
	for index = 1, count do
		local cell = Instance.new("Frame")
		cell.LayoutOrder = index
		cell.Size = UDim2.fromOffset(width, high)
		cell.Name = "Slot" .. index
		cell.BackgroundTransparency = 1
		cell.BorderSizePixel = 0
		cell.Parent = hotbar

		cells[index] = {
			frame = cell,
			back = HudImages.Back(cell, {
				AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 14, 1, 6),
			}, Color3.new(0, 0, 0)),
			key = label(cell, {
				Position = UDim2.fromOffset(6, 2), Size = UDim2.fromOffset(30, 16),
				TextSize = 18, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = LOOK.key, Visible = not room,
			}),
			-- The slot's name means something only when slots have rules.
			slot = label(cell, {
				AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 3), Size = UDim2.fromOffset(80, 14),
				TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right,
				TextColor3 = LOOK.dim, Text = named and Inventory.SlotName(index) or "", Visible = not room,
			}),
			name = label(cell, {
				Position = UDim2.fromOffset(room and 4 or 6, room and high * 0.08 or 18), Size = UDim2.new(1, room and -8 or -12, 0, room and high * 0.46 or 20),
				TextSize = room and high * 0.42 or (width > 100 and 19 or 16), TextXAlignment = room and Enum.TextXAlignment.Center or Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
			}),
			ammo = label(cell, {
				AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, room and -4 or -6, 1, room and -high * 0.06 or -3), Size = room and UDim2.new(1, -8, 0, high * 0.4) or UDim2.fromOffset(100, 16),
				TextSize = room and high * 0.36 or 16, TextXAlignment = room and Enum.TextXAlignment.Center or Enum.TextXAlignment.Right, TextColor3 = LOOK.dim,
			}),
		}
	end
	bar.drawn = nil
end

-- The hotbar that solid, 0..1. What is held is in full; the rest dimmer.
local function fadeHotbar(solid)
	local key = solid .. "|" .. tostring(State.activeSlot)
	if key == bar.drawn then return end
	bar.drawn = key
	for index, cell in ipairs(cells) do
		local k = solid * (index == State.activeSlot and 1 or 0.62)
		for _, l in ipairs({ cell.key, cell.slot, cell.name, cell.ammo }) do
			l.TextTransparency = 1 - k
			l.TextStrokeTransparency = 1 - 0.4 * k
		end
		local clear = 1 - (index == State.activeSlot and 0.68 or 0.30) * solid
		cell.back.ImageTransparency = clear
		if not HudImages.Has() then cell.back.BackgroundTransparency = clear end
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
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Global   -- (smears under everything)
	gui.Parent = plr:WaitForChild("PlayerGui")

	-- (Each corner in a mount of its own: it hangs in front of you.)
	under = HudMotion.Mount(gui, 0, 0.9)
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
	HudImages.Put(shieldIcon, "shield", LOOK.dim)
	HudImages.Put(helmetIcon, "helmet", LOOK.dim)
	armorLabel = label(left, {
		Position = UDim2.fromOffset(HudImages.Has() and 102 or 80, 8), Size = UDim2.fromOffset(110, 26),
		TextSize = 26, TextXAlignment = Enum.TextXAlignment.Left, Text = "",
	})
	local back = Instance.new("Frame")
	back.BackgroundColor3 = Color3.new(0, 0, 0)
	back.BackgroundTransparency = 0.45
	back.BorderSizePixel = 0
	back.Position = UDim2.fromOffset(0, 43)
	back.Size = UDim2.fromOffset(160, 4)
	back.Parent = left
	healthFill = Instance.new("Frame")
	healthFill.BorderSizePixel = 0
	healthFill.Size = UDim2.fromScale(1, 1)
	healthFill.Parent = back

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
	return Input.KeyMark("slot" .. index, true) or ""
end

local function updateHotbar()
	if Inventory.ShownCount() ~= builtCount then buildHotbar() end
	-- Up as you switch, and for a moment after; or for good.
	local now = os.clock()
	if State.activeSlot ~= bar.slot then bar.slot, bar.at = State.activeSlot, now end
	local up = Config.cl_hotbar_fade == false or touchLayout or builtCount > 5 or now - bar.at < BAR_SHOW
	local dt = math.clamp(now - (bar.last or now), 0, 0.1)
	bar.last = now
	bar.solid = math.clamp(bar.solid + (up and dt or -dt) / BAR_FADE, 0, 1)
	-- (On a phone it is the buttons you change guns with.)
	hotbar.Visible = Config.sv_hotbar ~= false and (touchLayout or Config.cl_hotbar ~= false) and bar.solid > 0
	if not hotbar.Visible then return end
	fadeHotbar(bar.solid)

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
				row.ammo = (count(mag) ~= "" or count(reserve) ~= "") and ("%s / %s"):format(count(mag), count(reserve)) or nil
			end
		end
		rows[index] = row
		table.insert(parts, ("%s|%s|%s"):format(ButtonIcons.Plain(row.key), row.name or "", row.ammo or ""))
	end
	local signature = table.concat(parts, ";")
	if signature == lastHotbar then return end
	lastHotbar = signature

	for index, cell in ipairs(cells) do
		local row = rows[index]
		cell.frame.Visible = row.name ~= nil or not touchLayout
		ButtonIcons.Write(cell.key, row.key)
		cell.name.Text = row.name or "empty"
		cell.name.TextColor3 = row.name and LOOK.text or LOOK.dim
		cell.ammo.Text = row.ammo or ""
	end
end

-- ON A PHONE health and ammo go up to the top, out from under your thumbs,
-- and all of it smaller: where TouchHud's plan has it.
local function applyLayout()
	local plan = TouchHud.Now()
	touchLayout = plan ~= nil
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
	buildHotbar()
end

-- Rounds came in for one of your guns (its item): "+17  AK-47".
function Hud.GainedAmmo(n, item)
	if gui and item then AmmoHud.Gained(os.clock(), n, displayName(ItemRegistry.BaseOf(item.class) or item.class)) end
end

-- The hotbar slot under a point on screen (a touch), or nil.
function Hud.SlotAt(pos)
	if not (gui and gui.Enabled and hotbar and hotbar.Visible) then return nil end
	for index, cell in pairs(cells) do
		local at, size = cell.frame.AbsolutePosition, cell.frame.AbsoluteSize
		if cell.frame.Visible and pos.X >= at.X and pos.X <= at.X + size.X and pos.Y >= at.Y and pos.Y <= at.Y + size.Y then
			return index
		end
	end
	return nil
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
	-- Not under the main/pause menu: health, ammo and the hotbar are not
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
	healthFill.BackgroundColor3 = color

	local armor = puppet:GetAttribute("Armor") or 0
	local helmet = puppet:GetAttribute("Helmet") == true
	local pictures = HudImages.Has()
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

	updateHotbar()
end

return Hud
