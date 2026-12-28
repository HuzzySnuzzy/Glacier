-- ModuleScript: GunLevels (client)
-- YOUR GUNS' LEVELS (docs/WEAPON_LEVELS.md). The server sends every gun's XP
-- once your save is in, and each gain after (the WeaponXPUpdate remote);
-- the levels and unlocks are worked out here from the game's own settings
-- (ReplicatedStorage.GlacierModules.WeaponXP / WeaponLevels), as the server does.
--
-- Shows a LEVEL UP banner: the gun, its new level and what it unlocked. The
-- HUD (Player/Hud) draws the bar and the "+XP" by the ammo count from
-- here; the gunsmith (Player/GunsmithMenu) greys out what isn't unlocked.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Content = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Content"))   -- GlacierAssets / GlacierContent
local Players           = game:GetService("Players")
local TweenService      = game:GetService("TweenService")

local Config       = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local UiSound      = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("UiSound"))
local ItemRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))
local Gunsmith     = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Gunsmith"))
local Rules        = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("WeaponXP"))
local OnlyFor      = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("OnlyFor"))
local Abilities    = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Abilities"))
local Career       = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Career"))
local MyCareer     = require(script.Parent:WaitForChild("MyCareer"))

local plr = Players.LocalPlayer

local GunLevels = {}

local xpOf = {}          -- [gun] = total XP
local loaded = false
local gained = { amount = 0, at = -math.huge, gun = nil }   -- the "+XP" being shown

-- The gun a class was made from: where its XP is kept.
function GunLevels.GunOf(class)
	if type(class) ~= "string" then return nil end
	return ItemRegistry.BaseOf(class) or ItemRegistry.Class(class) or class
end

function GunLevels.On()
	return Config.sv_weapon_xp ~= false
end

function GunLevels.Loaded()
	return loaded
end

-- xp, level, XP into it, XP the next takes (math.huge at the top).
function GunLevels.Get(class)
	local gun = GunLevels.GunOf(class)
	local xp = gun and xpOf[gun] or 0
	local level, into, need = Rules.Level(xp)
	return xp, level, into, need
end

-- Whether the gun in your hands takes it yet: ok, the level it needs. A
-- camo with a price is bought, not unlocked (MyCareer): ok, nil, the price.
function GunLevels.Unlocked(class, kind, name)
	if kind == "camo" and MyCareer.Price("camo", name) then
		local owned, cost = MyCareer.Owns("camo", name)
		return owned, nil, cost
	end
	if not GunLevels.On() or Config.sv_weapon_unlocks == false then return true, 1 end
	local gun = GunLevels.GunOf(class)
	local _, level = GunLevels.Get(gun)
	return Rules.IsUnlocked(gun, kind, name, level)
end

-- All of it together, which unlocks abilities (GlacierModules.Abilities);
-- nil where everything is open.
function GunLevels.ForAbilities()
	if not GunLevels.On() or Config.sv_weapon_unlocks == false then return nil end
	return Abilities.Total(xpOf)
end

-- The last gain, summed while they keep coming: amount, seconds since, gun.
function GunLevels.LastGain()
	return gained.amount, os.clock() - gained.at, gained.gun
end

--=====================================================================
-- LEVEL UP
--=====================================================================

local gui, banner, bannerLevel, bannerGun, bannerUnlocks
local queue, showing = {}, false

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props or {}) do inst[k] = v end
	inst.Parent = parent
	return inst
end

local function build()
	gui = make("ScreenGui", plr:WaitForChild("PlayerGui"), {
		Name = "GlacierWeaponLevels", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 6,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,          -- (or a CanvasGroup does not fade)
	})
	pcall(function() gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets end)
	banner = make("CanvasGroup", gui, {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.16, 0), Size = UDim2.fromOffset(440, 96),
		BackgroundColor3 = Color3.fromRGB(14, 18, 26), BackgroundTransparency = 0.25, GroupTransparency = 1,
		Visible = false,
	})
	make("UICorner", banner, { CornerRadius = UDim.new(0, 6) })
	make("UIStroke", banner, { Color = Color3.fromRGB(120, 200, 255), Transparency = 0.35, Thickness = 1 })
	make("UIGradient", banner, {
		Color = ColorSequence.new(Color3.fromRGB(40, 90, 140), Color3.fromRGB(14, 18, 26)), Rotation = 90,
	})
	bannerLevel = make("TextLabel", banner, {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 0, 34),
		Font = Enum.Font.GothamBlack, TextSize = 30, TextColor3 = Color3.fromRGB(235, 245, 255), Text = "",
	})
	bannerGun = make("TextLabel", banner, {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 44), Size = UDim2.new(1, 0, 0, 18),
		Font = Enum.Font.GothamBold, TextSize = 15, TextColor3 = Color3.fromRGB(150, 205, 255), Text = "",
	})
	bannerUnlocks = make("TextLabel", banner, {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 66), Size = UDim2.new(1, -24, 0, 22),
		Font = Enum.Font.Gotham, TextSize = 14, TextColor3 = Color3.fromRGB(255, 214, 120), Text = "",
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
end

-- Its name to show, or nil when it is not for you (OnlyFor), not here, or an
-- attachment that does not go on this gun (every gun's list has them all).
local function labelOf(u, gun)
	if u.kind ~= "camo" and not Gunsmith.Fits(gun, u.name) then return nil end
	local folder = Content.Folder(u.kind == "camo" and "Camos" or "Attachments")
	local module = folder and folder:FindFirstChild(u.name, true)
	if not (module and module:IsA("ModuleScript")) then return nil end
	local ok, def = pcall(require, module)
	if not (ok and type(def) == "table") then return nil end
	if not OnlyFor.Allows(plr, def) then return nil end
	if u.kind == "camo" and (def.hidden == true or Career.CamoPrice(def)) then return nil end
	local name = type(def.name) == "string" and def.name ~= "" and def.name or u.name
	return u.kind == "camo" and (name .. " camo") or name
end

local function nextBanner()
	if showing or #queue == 0 then return end
	showing = true
	local item = table.remove(queue, 1)
	UiSound.Rank(item.top and "medium" or "low")
	bannerLevel.Text = item.top and "MAX LEVEL" or ("LEVEL " .. item.level)
	bannerGun.Text = string.upper(item.gunName)
	bannerUnlocks.Text = #item.unlocks > 0 and ("Unlocked: " .. table.concat(item.unlocks, ", ")) or ""
	banner.Size = UDim2.fromOffset(440, #item.unlocks > 0 and 96 or 72)
	banner.Visible = true
	banner.GroupTransparency = 1
	banner.Position = UDim2.new(0.5, 0, 0.16, -12)
	TweenService:Create(banner, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ GroupTransparency = 0, Position = UDim2.new(0.5, 0, 0.16, 0) }):Play()
	task.delay(#item.unlocks > 0 and 3.2 or 2.2, function()
		local out = TweenService:Create(banner, TweenInfo.new(0.35), { GroupTransparency = 1 })
		out:Play()
		out.Completed:Wait()
		banner.Visible = false
		showing = false
		nextBanner()
	end)
end

local function leveledUp(gun, from, to)
	local stats = ItemRegistry.Stats(gun)
	local gunName = stats and type(stats.name) == "string" and stats.name or gun
	local s = Rules.Settings()
	for level = from + 1, to do
		local unlocks = {}
		if Config.sv_weapon_unlocks ~= false then
			for _, u in ipairs(Rules.UnlocksAt(gun, level)) do
				local label = labelOf(u, gun)
				if label then table.insert(unlocks, label) end
			end
		end
		table.insert(queue, { gun = gun, gunName = gunName, level = level, top = level >= s.maxLevel, unlocks = unlocks })
	end
	-- Many at once (a console gift): the last few.
	while #queue > 4 do table.remove(queue, 1) end
	nextBanner()
end

--=====================================================================

function GunLevels.Init()
	build()
	task.spawn(function()
		local remote = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("WeaponXPUpdate", 60)
		if not remote then return end
		remote.OnClientEvent:Connect(function(op, a, b, c)
			if op == "all" and type(a) == "table" then
				xpOf = {}
				for gun, xp in pairs(a) do
					if type(gun) == "string" then xpOf[gun] = tonumber(xp) or 0 end
				end
				loaded = true
			elseif op == "gain" and type(a) == "string" then
				local before = xpOf[a] or 0
				local after = tonumber(b) or before
				xpOf[a] = after
				local amount = tonumber(c) or (after - before)
				if amount > 0 then
					UiSound.Play("xp_gain")
					if os.clock() - gained.at > 1.6 or gained.gun ~= a then gained.amount = 0 end
					gained.amount += amount
					gained.at = os.clock()
					gained.gun = a
				end
				local from, to = Rules.Level(before), Rules.Level(after)
				if to > from then leveledUp(a, from, to) end
			end
		end)
		remote:FireServer("get")
	end)
end

return GunLevels
