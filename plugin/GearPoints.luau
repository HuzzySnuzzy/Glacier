-- ModuleScript: GearPoints
-- ReplicatedStorage.GlacierModules.BodyGear, for the plugin: where on an R6
-- body a weapon carried but not held sits (slung on the back, holstered on a
-- hip), and how it is turned there -- kept the same as the engine's, so the
-- Weapons tab's Holster view shows it as the game will. Change one, change
-- the other.

local GearPoints = {}

local function along(pos, front, top)
	return CFrame.lookAt(pos, pos + front.Unit, top.Unit)
end

-- part: the body part it hangs from; cf: the gear's frame in that part's
-- space (x right, y up, z back).
GearPoints.POINTS = {
	back = { part = "Torso", cf = along(Vector3.new(0, 0.1, 0.7), Vector3.new(-0.55, 1, 0), Vector3.new(1, 0.55, 0)) },
	back2 = { part = "Torso", cf = along(Vector3.new(0, 0.1, 0.92), Vector3.new(0.55, 1, 0), Vector3.new(-1, 0.55, 0)) },
	hip_right = { part = "Right Leg", cf = along(Vector3.new(0.62, 0.45, 0), Vector3.new(0, -1, -0.12), Vector3.new(0, 0, -1)) },
	hip_left = { part = "Left Leg", cf = along(Vector3.new(-0.6, 0.4, 0.05), Vector3.new(0, -1, 0.1), Vector3.new(0, 0, -1)) },
	back_shield = { part = "Torso", cf = along(Vector3.new(0, 0, 0.72), Vector3.new(0, 0, 1), Vector3.new(0, 1, 0)) },
}

-- The choices the tab offers for a weapon's `holster`, in order.
GearPoints.SPOTS = {
	{ value = nil, label = "Auto" },
	{ value = "back", label = "Back" },
	{ value = "hip_right", label = "Right hip" },
	{ value = "hip_left", label = "Left hip" },
	{ value = "back_shield", label = "Flat on back" },
	{ value = "none", label = "None" },
}

local SORTS = { pistol = true, smg = true, ar = true, shotgun = true, lmg = true, sniper = true }

local function sortOf(stats)
	local own = type(stats.sort) == "string" and string.lower(stats.sort) or ""
	if own ~= "" then return own end
	if stats.special == true then return "special" end
	local ammo = type(stats.ammoType) == "string" and string.lower(stats.ammoType) or ""
	if SORTS[ammo] then return ammo end
	if type(stats.projectile) == "table" then return "launcher" end
	return "other"
end

-- Where a weapon with these stats goes (the engine's BodyGear.SpotFor): a
-- point's name, or nil for nowhere.
function GearPoints.SpotFor(stats)
	if type(stats) ~= "table" then return nil end
	local own = stats.holster
	if own == false or own == "none" then return nil end
	if type(own) == "string" and GearPoints.POINTS[own] then return own end
	if type(stats.throwable) == "table" then return nil end
	local fires = stats.kind == "weapon" or type(stats.fireRate) == "number"
	if not fires then return nil end
	local slot = type(stats.slot) == "string" and string.lower(stats.slot) or ""
	local sort = sortOf(stats)
	if slot == "melee" or sort == "melee" or sort == "knife" then return "hip_left" end
	if sort == "pistol" then return "hip_right" end
	return "back"
end

-- The gun's own frame in its handle's space: a HolsterAttachment in it, else
-- the way the hand holds it (`grip`, the grip joint's C1) at the gun's middle.
function GearPoints.Frame(model, handle, grip, isWeapon)
	local att = model:FindFirstChild("HolsterAttachment", true)
	if att and att:IsA("Attachment") and att.Parent and att.Parent:IsA("BasePart") then
		return handle.CFrame:ToObjectSpace(att.WorldCFrame)
	end
	if not isWeapon then return handle.CFrame:ToObjectSpace(model:GetPivot()) end
	local ok, box = pcall(function() return model:GetBoundingBox() end)
	local middle = (ok and typeof(box) == "CFrame") and handle.CFrame:PointToObjectSpace(box.Position) or Vector3.new()
	return CFrame.new(middle) * (grip or CFrame.identity).Rotation
end

return GearPoints
