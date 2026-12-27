-- ModuleScript: ViewHold
-- Parent: Player
--
-- HELD IN VIEW, NOT IN THE HAND: something carried that isn't a gun -- a
-- shield -- is put in first person where its module says, not where the
-- viewmodel's hand and animations would take it (a shield held like a knife
-- lay flat across the view like a plate). Its weapon module:
--
--   viewHold = {
--     at    = CFrame,   -- where its handle is, from the eye: x right, y up,
--                       -- z back; the view's bob and sway on top
--     arms  = false,    -- the viewmodel's arms hidden while it is out
--     jab   = 1.1,      -- studs it is shoved forward when fired (a bash)
--     raise = 0.3,      -- seconds it comes up from below when drawn
--   }
--
-- The hand's grip joint is let go while it is held so, and the model is
-- placed every frame (Visuals' updateViewmodel calls Apply). A Fire (or
-- FireAim) played on it shoves it forward and back (Jab).

local Workspace = game:GetService("Workspace")

local HandlePart = require(game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("HandlePart"))

local ViewHold = {}

local ARMS = { ["Right Arm"] = true, ["Left Arm"] = true, RightUpperArm = true, RightLowerArm = true,
	RightHand = true, LeftUpperArm = true, LeftLowerArm = true, LeftHand = true }

local held = nil       -- the weapon model placed last frame
local drawnAt = 0      -- when it came out
local jabAt = -math.huge
local armsHidden = nil -- the viewmodel whose arms are hidden

local function setArms(vm, hide)
	for _, d in ipairs(vm:GetChildren()) do
		if d:IsA("BasePart") and ARMS[d.Name] then
			d.LocalTransparencyModifier = hide and 1 or 0
			for _, x in ipairs(d:GetDescendants()) do
				if x:IsA("BasePart") or x:IsA("Decal") then x.LocalTransparencyModifier = hide and 1 or 0 end
			end
		end
	end
end

-- Its spec, or nil when the stats have none.
function ViewHold.Of(stats)
	local spec = type(stats) == "table" and stats.viewHold or nil
	if type(spec) ~= "table" then return nil end
	return spec
end

function ViewHold.Jab()
	jabAt = os.clock()
end

-- Every frame, after the viewmodel is placed: `frame` is the eye with the
-- view's bob and sway (no viewmodel offsets). True when it placed something.
function ViewHold.Apply(vm, frame, stats)
	local spec = ViewHold.Of(stats)
	local weapon = vm and vm:FindFirstChild("LocalWeapon")
	if not (spec and weapon) then
		if armsHidden and armsHidden.Parent then setArms(armsHidden, false) end
		armsHidden = nil
		held = nil
		return false
	end
	local handle = HandlePart.Of(weapon)
	if not handle then return false end

	if held ~= weapon then
		held = weapon
		drawnAt = os.clock()
		jabAt = -math.huge
		-- The hand lets go of it: placed by hand from here on.
		for _, arm in ipairs(vm:GetChildren()) do
			local grip = arm:IsA("BasePart") and arm:FindFirstChild("WeaponGrip")
			if grip and grip:IsA("JointInstance") then grip.Enabled = false end
		end
		handle.Anchored = true
	end

	local hide = spec.arms == false
	if hide and armsHidden ~= vm then
		setArms(vm, true)
		armsHidden = vm
	elseif not hide and armsHidden then
		setArms(armsHidden, false)
		armsHidden = nil
	end

	local at = typeof(spec.at) == "CFrame" and spec.at or CFrame.new(-1, -0.9, -2.4)
	local now = os.clock()

	-- Drawn: up from below.
	local raise = math.max(tonumber(spec.raise) or 0.3, 0.01)
	local r = math.clamp((now - drawnAt) / raise, 0, 1)
	r = 1 - (1 - r) * (1 - r)
	local up = CFrame.new(0, -1.6 * (1 - r), 0) * CFrame.Angles(math.rad(-25 * (1 - r)), 0, 0)

	-- Fired: shoved forward fast, back slower, a little up and in.
	local reach = tonumber(spec.jab) or 1.1
	local t = now - jabAt
	local k = 0
	if t >= 0 and t < 0.1 then
		k = math.sin(t / 0.1 * math.pi / 2)
	elseif t >= 0.1 and t < 0.38 then
		k = math.cos((t - 0.1) / 0.28 * math.pi / 2)
	end
	local jab = CFrame.new(0.35 * k, 0.15 * k, -reach * k) * CFrame.Angles(math.rad(-6 * k), math.rad(-12 * k), 0)

	local cam = Workspace.CurrentCamera
	local eye = frame or (cam and cam.CFrame) or CFrame.identity
	local handleCF = eye * up * jab * at
	weapon:PivotTo(handleCF * handle.CFrame:ToObjectSpace(weapon:GetPivot()))
	return true
end

return ViewHold
