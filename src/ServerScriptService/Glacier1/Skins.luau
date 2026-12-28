-- ModuleScript: Skins
-- Parent: Glacier1
--
-- R15 MODE, the server's side (roblox_r15 1, docs/R15.md): the R15 body put over
-- each R6 one (GlacierModules/R15Skin says what that is; each screen poses it,
-- Player/R15Drive). The R6 body stays, unseen: what animates, aims, holds the gun
-- and is hit is still that. Until the R15 one is built (it waits on the web), or if
-- it cannot be, the R6 one is what is seen.
--
--   Skins.Wear(puppet, desc, npc)   dressed as `desc` (a HumanoidDescription; nil: as
--                                   the R6 body is). Yields. With R15 off it only
--                                   remembers the body, for when it is turned on.
--   Skins.Worn(puppet, npc)         for a body copied from one already dressed
--   Skins.Take(puppet)              off again
--   Skins.HideLimbs(puppet, names)  R6 names: those limbs gone from sight on both
--
-- Turned on or off while the game runs, every body follows. roblox_r15_npcs 0 keeps
-- it to the players.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Config  = require(Modules:WaitForChild("Config"))
local R15Skin = require(Modules:WaitForChild("R15Skin"))
local WornMarks = require(script.Parent:WaitForChild("WornMarks"))    -- the tails, ears and handhelds among what it wears

local Skins = {}

local ROOT = "HumanoidRootPart"
local worn = setmetatable({}, { __mode = "k" })    -- [puppet] = { npc }: every body that may have one
local turn = setmetatable({}, { __mode = "k" })    -- [puppet] = the newest build asked of it

local function wanted(npc)
	return Config.Values.roblox_r15 == true and not (npc and Config.Values.roblox_r15_npcs == false)
end
Skins.Wanted = wanted

--=====================================================================
-- BUILDING ONE
--=====================================================================

-- As Glacier's bodies are built: five studs tall, whatever the avatar's own scale.
-- What it is hit by is an R6 body that size; a body drawn taller could be shot
-- where it is not.
local SCALES = { HeightScale = 1, WidthScale = 1, DepthScale = 1, HeadScale = 1, BodyTypeScale = 0, ProportionScale = 0 }

-- Everything a description puts on, as text: two the same are built once and copied.
local FIELDS = { "Shirt", "Pants", "GraphicTShirt", "Face", "Head", "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg",
	"HeadColor", "TorsoColor", "LeftArmColor", "RightArmColor", "LeftLegColor", "RightLegColor",
	"IdleAnimation", "WalkAnimation", "RunAnimation", "JumpAnimation", "FallAnimation", "ClimbAnimation", "SwimAnimation" }
local function keyOf(desc)
	local bits = {}
	for _, field in ipairs(FIELDS) do
		local ok, value = pcall(function() return desc[field] end)
		table.insert(bits, ok and tostring(value) or "-")
	end
	local ok, list = pcall(function() return desc:GetAccessories(true) end)
	local on = {}
	for _, a in ipairs(ok and list or {}) do table.insert(on, tostring(a.AssetId) .. ":" .. tostring(a.Order)) end
	table.sort(on)
	return table.concat(bits, ",") .. "|" .. table.concat(on, ",")
end

-- The avatar's own animations, off the Animate script it came with: a folder of
-- Animation objects named for what they are (Player/R15Drive plays them).
local MOVES = { idle = "Idle", walk = "Walk", run = "Run", jump = "Jump", fall = "Fall", climb = "Climb", swim = "Swim", swimidle = "SwimIdle" }
-- (Roblox's own, for one that came without.)
local USUAL = { Idle = 507766388, Walk = 507777826, Run = 507767714, Jump = 507765000, Fall = 507767968, Climb = 507765644,
	Swim = 507784897, SwimIdle = 507785072 }
local function keepMoves(model)
	local animate = model:FindFirstChild("Animate")
	local folder = Instance.new("Folder")
	folder.Name = R15Skin.ANIMS
	for _, holder in ipairs(animate and animate:GetChildren() or {}) do
		local name = MOVES[string.lower(holder.Name)]
		-- (Several: idles, mostly one with a rare look round among them. The usual one.)
		local best, weight = nil, -1
		for _, a in ipairs(name and holder:GetChildren() or {}) do
			if a:IsA("Animation") and a.AnimationId ~= "" then
				local w = a:FindFirstChild("Weight")
				w = w and tonumber(w.Value) or 0
				if w > weight then best, weight = a, w end
			end
		end
		if best then
			local copy = Instance.new("Animation")
			copy.Name, copy.AnimationId = name, best.AnimationId
			copy.Parent = folder
		end
	end
	for name, id in pairs(USUAL) do
		if not folder:FindFirstChild(name) then
			local a = Instance.new("Animation")
			a.Name, a.AnimationId = name, "rbxassetid://" .. id
			a.Parent = folder
		end
	end
	folder.Parent = model
end

-- Joined by AnimationConstraints (Roblox's newer joints): Motor6Ds in their place,
-- which is what is posed here and what a ragdoll comes apart at.
local function plainJoints(model)
	local gone = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Constraint") or d:IsA("NoCollisionConstraint") then
			table.insert(gone, d)
			if d.ClassName == "AnimationConstraint" and d.Attachment0 and d.Attachment1 then
				local from, to = d.Attachment0, d.Attachment1
				local m = Instance.new("Motor6D")
				m.Name = d.Name
				m.Part0, m.Part1 = from.Parent, to.Parent
				m.C0, m.C1 = from.CFrame, to.CFrame
				m.Parent = to.Parent
			end
		end
	end
	for _, d in ipairs(gone) do d:Destroy() end
end

local function tidy(model)
	keepMoves(model)
	plainJoints(model)
	local root = model:FindFirstChild(ROOT)
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not (root and hum) then return nil end
	model.Name = R15Skin.NAME
	model.PrimaryPart = root
	hum.EvaluateStateMachine = false
	hum.RequiresNeck = false
	hum.BreakJointsOnDeath = false
	hum.AutomaticScalingEnabled = false
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("LuaSourceContainer") or d:IsA("Sound") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored, d.Massless = false, true
			d.CanCollide, d.CanQuery, d.CanTouch, d.AudioCanCollide = false, false, false, false
		end
	end
	root.Transparency = 1
	CollectionService:AddTag(model, R15Skin.TAG)
	return model
end

local KEPT = 40
local made, order = {}, {}       -- [key] = the model copies are taken of; the oldest first
local function build(desc)
	local key = keyOf(desc)
	local from = made[key]
	if not from then
		local as = desc:Clone()
		for name, value in pairs(SCALES) do as[name] = value end
		local ok, model = pcall(Players.CreateHumanoidModelFromDescription, Players, as, Enum.HumanoidRigType.R15)
		if not (ok and model) then return nil, tostring(model) end
		from = tidy(model)
		if not from then
			model:Destroy()
			return nil, "no HumanoidRootPart or Humanoid on it"
		end
		WornMarks.Ids(from)
		if made[key] then
			from:Destroy()         -- (another of the same was built meanwhile)
			from = made[key]
		else
			made[key] = from
			table.insert(order, key)
			while #order > KEPT do
				local old = table.remove(order, 1)
				made[old]:Destroy()
				made[old] = nil
			end
		end
	end
	return from:Clone()
end

--=====================================================================
-- ON A BODY
--=====================================================================

local function hide(inst)
	if inst:GetAttribute(R15Skin.HID) == nil then inst:SetAttribute(R15Skin.HID, inst.Transparency) end
	inst.Transparency = 1
end

-- What the R6 body shows, out of sight: its limbs and what is drawn on them, and what
-- it wears. Not what it holds, nor gear hung on it: that stays where it is. keepHead:
-- a face of its own (a zombie's): that head is the one seen.
local function cover(puppet, skin, keepHead)
	local function gone(part)
		hide(part)
		for _, d in ipairs(part:GetChildren()) do
			if d:IsA("Decal") then hide(d) end      -- (a Texture is one too)
		end
	end
	for _, name in ipairs(R15Skin.R6_PARTS) do
		local part = puppet:FindFirstChild(name)
		if part and part:IsA("BasePart") and not (keepHead and name == "Head") then gone(part) end
	end
	for _, acc in ipairs(puppet:GetChildren()) do
		-- (Not one the R15 body has not got: a hat a pack put on by hand.)
		if acc:IsA("Accessory") and skin:FindFirstChild(acc.Name) then
			for _, d in ipairs(acc:GetDescendants()) do
				if d:IsA("BasePart") then gone(d) end
			end
		end
	end
end

local function uncover(puppet)
	for _, d in ipairs(puppet:GetDescendants()) do
		local was = d:GetAttribute(R15Skin.HID)
		if was ~= nil then
			d.Transparency = was
			d:SetAttribute(R15Skin.HID, nil)
		end
	end
end

-- Coloured and clothed as the R6 body is NOW: a pack may have made it ice, or put a
-- shirt of its own on it, or be about to.
local CLOTHES = { "Shirt", "Pants", "ShirtGraphic", "BodyColors" }
local PLAIN = { [Enum.Material.Plastic] = true, [Enum.Material.SmoothPlastic] = true }
local function match(puppet, skin)
	local bare = puppet:FindFirstChildOfClass("BodyColors") == nil
	for _, class in ipairs(CLOTHES) do
		local has, own = puppet:FindFirstChildOfClass(class), skin:FindFirstChildOfClass(class)
		if own then own:Destroy() end
		if has then has:Clone().Parent = skin end
	end
	for r6, list in pairs(R15Skin.LIMBS) do
		local from = puppet:FindFirstChild(r6)
		if from and from:IsA("BasePart") then
			local special = not PLAIN[from.Material]
			for _, name in ipairs(list) do
				local part = skin:FindFirstChild(name)
				if part and (special or bare) then
					part.Color = from.Color
					if special then
						part.Material = from.Material
						if part:IsA("MeshPart") then part.TextureID = "" end
						for _, d in ipairs(part:GetChildren()) do
							if d:IsA("SurfaceAppearance") then d:Destroy() end
						end
					end
				end
			end
		end
	end
end

local hideLimbs = R15Skin.HideLimbs
Skins.HeldBy = R15Skin.HeldBy

function Skins.HideLimbs(puppet, names)
	local skin = R15Skin.Of(puppet)
	if skin then hideLimbs(skin, names) end
	for _, name in ipairs(names) do
		local part = puppet:FindFirstChild(name)
		if part and part:GetAttribute(R15Skin.HID) ~= nil then part:SetAttribute(R15Skin.HID, 1) end   -- (gone for good)
	end
end

function Skins.Take(puppet)
	turn[puppet] = {}
	local skin = R15Skin.Of(puppet)
	if skin then skin:Destroy() end
	uncover(puppet)
end

local warned = false
function Skins.Wear(puppet, desc, npc)
	if not (typeof(puppet) == "Instance" and puppet:IsA("Model")) or puppet:GetAttribute("FreeBody") == true then return false end
	worn[puppet] = { npc = npc == true }
	if not wanted(npc) then
		if R15Skin.Of(puppet) then Skins.Take(puppet) end    -- (copied from one that had it)
		return false
	end
	local root = puppet:FindFirstChild(ROOT)
	local hum = puppet:FindFirstChildOfClass("Humanoid")
	if not (root and hum and puppet:FindFirstChild("Torso")) then return false end
	local mine = {}
	turn[puppet] = mine
	if not desc then
		local ok, d = pcall(hum.GetAppliedDescription, hum)
		desc = ok and d or Instance.new("HumanoidDescription")
	end
	local skin, why = build(desc)
	if not skin then
		if not warned then warn("[R15] a body stays R6: " .. tostring(why)) end
		warned = true
		return false
	end
	-- (Dressed again, or gone, while it was being built.)
	if turn[puppet] ~= mine or not puppet.Parent or puppet:GetAttribute("Dead") == true or not wanted(npc) then
		skin:Destroy()
		return false
	end

	local old = R15Skin.Of(puppet)
	if old then
		old:Destroy()
		uncover(puppet)
	end
	match(puppet, skin)
	local head = puppet:FindFirstChild("Head")
	local own = head ~= nil and (head:GetAttribute("OwnFace") == true or head:FindFirstChild("GlacierEyes") ~= nil)
	if own then hideLimbs(skin, { "Head" }) end
	if puppet:GetAttribute("Headless") == true then hideLimbs(skin, { "Head" }) end
	if puppet:GetAttribute("Legless") == true then hideLimbs(skin, { "Left Leg", "Right Leg" }) end
	skin:PivotTo(root.CFrame)
	local weld = Instance.new("Weld")
	weld.Name = "SkinWeld"
	weld.Part0, weld.Part1 = root, skin.PrimaryPart
	weld.Parent = skin.PrimaryPart
	skin.Parent = puppet
	cover(puppet, skin, own)
	WornMarks.Mark(skin)
	return true
end

function Skins.Worn(puppet, npc)
	if R15Skin.Of(puppet) and wanted(npc) then
		worn[puppet] = { npc = npc == true }
		return true
	end
	return Skins.Wear(puppet, nil, npc)
end

-- Turned on, off, or for other bodies, while the game runs.
local function again()
	for puppet, about in pairs(table.clone(worn)) do
		if puppet:IsDescendantOf(workspace) then
			if not wanted(about.npc) then
				Skins.Take(puppet)
			elseif not R15Skin.Of(puppet) then
				task.spawn(Skins.Wear, puppet, nil, about.npc)
			end
		end
	end
end
Config.OnChange("roblox_r15", again)
Config.OnChange("roblox_r15_npcs", again)

return Skins
