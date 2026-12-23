-- ModuleScript: BodyGear
-- Parent: ReplicatedStorage.GlacierModules
--
-- GEAR ON THE BODY: the guns you carry but aren't holding, slung on your back
-- or holstered on a hip, and things worn on the body, like a shield on the
-- back. Shared, so every side places them with the same rules:
--
--   the server  puts them on each player's body (BodyGearServer), for
--               everyone to see;
--   each client gives them a little swing as the body moves, and a rattle
--               on its steps (Player/GearJiggle);
--   Dev Tools   shows them on a body to place them (Weapons tab: Holster).
--
-- POINTS are spots on an R6 body: a body part and a frame in that part's
-- space (x right, y up, z BACK -- an R6 part faces -z). A piece of gear is
-- put with its own frame on the point's frame:
--
--   a gun's frame    the way the hand holds it (barrel -z, top +y), moved to
--                    the middle of the gun;
--   anything else's  its model's pivot (its front -z);
--   either           a HolsterAttachment in the model, when it has one: then
--                    exactly that.
--
-- A WEAPON'S SPOT comes from its type unless it says (weapon module fields):
--
--   holster        = "back" | "hip_right" | "hip_left" | "back_shield" | "none"
--                    (false is "none"). Unset: pistols on the right hip,
--                    knives and melee on the left, every other gun on the
--                    back (a second one crossed over it), grenades and
--                    items nowhere.
--   holsterOffset  = CFrame, on top of the spot (Dev Tools: Holster).
--   holsterSound   = a sound key or asset id: the rattle on each step
--                    (unset: "gear_rattle"; "" for none).
--   holsterJiggle  = how much it swings, times (1; 0 for none).

local ItemRegistry = require(script.Parent:WaitForChild("ItemRegistry"))

local BodyGear = {}

-- A frame at `pos` with its -z along `front` and its +y toward `top`.
local function along(pos, front, top)
	return CFrame.lookAt(pos, pos + front.Unit, top.Unit)
end

-- R6 Torso: 2 x 2 x 1. Legs: 1 x 2 x 1, hanging from the hips.
BodyGear.POINTS = {
	-- A long gun across the back, its side flat on it, the muzzle up past the
	-- left shoulder.
	back = { part = "Torso", cf = along(Vector3.new(0, 0.1, 0.7), Vector3.new(-0.55, 1, 0), Vector3.new(1, 0.55, 0)) },
	-- A second one over it, crossed the other way.
	back2 = { part = "Torso", cf = along(Vector3.new(0, 0.1, 0.92), Vector3.new(0.55, 1, 0), Vector3.new(-1, 0.55, 0)) },
	-- A pistol on the outside of the right thigh: muzzle down, slide forward.
	hip_right = { part = "Right Leg", cf = along(Vector3.new(0.62, 0.45, 0), Vector3.new(0, -1, -0.12), Vector3.new(0, 0, -1)) },
	-- A knife on the outside of the left thigh, blade down.
	hip_left = { part = "Left Leg", cf = along(Vector3.new(-0.6, 0.4, 0.05), Vector3.new(0, -1, 0.1), Vector3.new(0, 0, -1)) },
	-- Something worn flat on the back facing out behind you (its front -z
	-- turned to the body's +z): a shield.
	back_shield = { part = "Torso", cf = along(Vector3.new(0, 0, 0.72), Vector3.new(0, 0, 1), Vector3.new(0, 1, 0)) },
	-- The middle of a body part, facing as it does: clothing and kit built
	-- round it (a vest, a helmet, an armband; WearOnBody's frame says which
	-- point of the model goes there).
	head = { part = "Head", cf = CFrame.identity },
	chest = { part = "Torso", cf = CFrame.identity },
	arm_left = { part = "Left Arm", cf = CFrame.identity },
	arm_right = { part = "Right Arm", cf = CFrame.identity },
	leg_left = { part = "Left Leg", cf = CFrame.identity },
	leg_right = { part = "Right Leg", cf = CFrame.identity },
}

-- Worn on the back over slung guns: this much further out.
BodyGear.OVER_GUNS = 0.3

-- The order points are shown in (Dev Tools).
BodyGear.ORDER = { "back", "back2", "hip_right", "hip_left", "back_shield" }

BodyGear.DEFAULT_SOUND = "gear_rattle"

-- A point moved or added (a pack's own: a quiver on the back, say). `part`
-- is the body part's name; `cf` the frame in its space.
function BodyGear.SetPoint(name, part, cf)
	if type(name) ~= "string" or type(part) ~= "string" or typeof(cf) ~= "CFrame" then return false end
	BodyGear.POINTS[name] = { part = part, cf = cf }
	if not table.find(BodyGear.ORDER, name) then table.insert(BodyGear.ORDER, name) end
	return true
end

function BodyGear.Point(name)
	return type(name) == "string" and BodyGear.POINTS[name] or nil
end

-- The gun's type, as the gunsmith sorts them (GunsmithMenu): its own `sort`,
-- "special", its ammo class, a launcher, or "other".
local SORTS = { pistol = true, smg = true, ar = true, shotgun = true, lmg = true, sniper = true }
function BodyGear.SortOf(stats)
	if type(stats) ~= "table" then return "other" end
	local own = type(stats.sort) == "string" and string.lower(stats.sort) or ""
	if own ~= "" then return own end
	if stats.special == true then return "special" end
	local ammo = type(stats.ammoType) == "string" and string.lower(stats.ammoType) or ""
	if SORTS[ammo] then return ammo end
	if type(stats.projectile) == "table" then return "launcher" end
	return "other"
end

local function asOffset(o)
	if typeof(o) == "CFrame" then return o end
	if typeof(o) == "Vector3" then return CFrame.new(o) end
	return CFrame.identity
end

-- Where `class` goes when carried but not held, and how: spot (nil: nowhere),
-- offset, sound, jiggle.
function BodyGear.SpotFor(class)
	local stats = ItemRegistry.Stats(class)
	if type(stats) ~= "table" then return nil end
	local own = stats.holster
	local spot
	if own == false or own == "none" then
		return nil
	elseif type(own) == "string" and BodyGear.POINTS[own] then
		spot = own
	else
		if ItemRegistry.Action(stats) ~= "fire" then return nil end
		local slot = type(stats.slot) == "string" and string.lower(stats.slot) or ""
		local sort = BodyGear.SortOf(stats)
		if slot == "melee" or sort == "melee" or sort == "knife" then
			spot = "hip_left"
		elseif sort == "pistol" then
			spot = "hip_right"
		else
			spot = "back"
		end
	end
	local sound = stats.holsterSound
	if sound == nil then sound = BodyGear.DEFAULT_SOUND end
	if type(sound) == "number" then sound = tostring(math.floor(sound)) end
	if type(sound) ~= "string" then sound = "" end
	local jiggle = tonumber(stats.holsterJiggle) or 1
	return spot, asOffset(stats.holsterOffset), sound, jiggle
end

-- A HolsterAttachment anywhere in the model: its frame, in `handle`'s space.
local function ownFrame(model, handle)
	local att = model:FindFirstChild("HolsterAttachment", true)
	if att and att:IsA("Attachment") and att.Parent and att.Parent:IsA("BasePart") then
		return handle.CFrame:ToObjectSpace(att.WorldCFrame)
	end
	return nil
end

-- The middle of everything in the model, in `handle`'s space.
local function middleOf(model, handle)
	local ok, box = pcall(function() return model:GetBoundingBox() end)
	if ok and typeof(box) == "CFrame" then return handle.CFrame:PointToObjectSpace(box.Position) end
	return Vector3.zero
end

-- A gun's frame in its handle's space: `grip` is the grip joint's C1 (how
-- the hand holds the handle: ItemRegistry.GripFor), turned the same way
-- but at the gun's middle.
function BodyGear.WeaponFrame(model, handle, grip)
	local own = ownFrame(model, handle)
	if own then return own end
	grip = typeof(grip) == "CFrame" and grip or CFrame.identity
	return CFrame.new(middleOf(model, handle)) * grip.Rotation
end

-- Anything else's frame in its handle's space: its pivot.
function BodyGear.ItemFrame(model, handle)
	local own = ownFrame(model, handle)
	if own then return own end
	if model:IsA("Model") then return handle.CFrame:ToObjectSpace(model:GetPivot()) end
	return CFrame.identity
end

-- The joint's C0 for a point with an offset on top.
function BodyGear.C0(pointName, offset)
	local point = BodyGear.POINTS[pointName]
	if not point then return nil end
	return point.cf * asOffset(offset)
end

-- Where the handle is put: the body part's frame, the point (with its
-- offset), and the gear's own frame. For a preview that places it by hand.
function BodyGear.HandleAt(partCFrame, pointName, offset, frame)
	local c0 = BodyGear.C0(pointName, offset)
	if not c0 then return nil end
	return partCFrame * c0 * frame:Inverse()
end

return BodyGear
