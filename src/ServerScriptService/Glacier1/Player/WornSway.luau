-- ModuleScript: WornSway
-- Parent: Player
--
-- TAILS SWAY AND EARS MOVE: the accessories the server marked (Glacier1/WornMarks: called
-- "Tail", on a hip or a back; called "Ears", on a head) on players, bots and NPCs, R6
-- bodies and R15 ones, moved by GlacierModules/Tails and Ears, on this screen alone: the
-- joint each hangs by is turned about where the thing is held, from how it was made.
-- avi_tail_sway, avi_ear_move: how much (0 still).
--
-- Roblox holds an accessory by a weld (AccessoryWeld) or, now, by a constraint between two
-- attachments (AccessoryRigidConstraint), which has nothing to turn: a weld of our own
-- takes its place on this screen, and the constraint is off here.
--
-- One nobody can see (off the screen, far off, hidden: your own in first person, an R6
-- body's under its R15 one) is left as it is and costs next to nothing.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Modules   = ReplicatedStorage:WaitForChild("GlacierModules")
local Config    = require(Modules:WaitForChild("Config"))
local Tails     = require(Modules:WaitForChild("Tails"))
local Ears      = require(Modules:WaitForChild("Ears"))
local GameClock = require(Modules:WaitForChild("GameClock"))
local InView    = require(script.Parent:WaitForChild("InView"))

local WornSway = {}

local RANGE = 120            -- studs from the camera (as it looks: through a scope, nearer)
local TRY = 0.5              -- seconds between looks for a joint that is not there yet
local LONGEST = 0.25         -- seconds in one go

local worn = {}              -- [accessory] = its record

-- The constraints on it off: the first one's attachments, its own and the limb's.
local function letGo(handle)
	local own, limb
	for _, c in ipairs(handle:GetChildren()) do
		if c:IsA("RigidConstraint") then
			local a, b = c.Attachment0, c.Attachment1
			if b and b.Parent == handle then a, b = b, a end
			if a and b and a.Parent == handle and b.Parent and b.Parent:IsA("BasePart") then
				if not own then own, limb = a, b end
				if c.Enabled then c.Enabled = false end
			end
		end
	end
	return own, limb
end

-- Its handle, the joint it hangs by, and the limb it hangs on.
local function hangsBy(acc)
	local handle = acc:FindFirstChild("Handle")
	if not (handle and handle:IsA("BasePart")) then return nil end
	for _, j in ipairs(handle:GetChildren()) do
		if j:IsA("JointInstance") and j.Part0 and j.Part1 then
			if j.Part0 == handle then return handle, j, j.Part1, "C1" end
			if j.Part1 == handle then return handle, j, j.Part0, "C0" end
		end
	end
	local own, limb = letGo(handle)
	if not own then return nil end
	local w = Instance.new("Weld")
	w.Name = "SwayWeld"
	w.Part0, w.Part1 = handle, limb.Parent
	w.C0, w.C1 = own.CFrame, limb.CFrame
	w.Parent = handle
	return handle, w, limb.Parent, "C1"
end

local function find(acc, rec, now)
	if now < (rec.look or 0) then return false end
	rec.look = now + TRY
	local handle, joint, limb, side = hangsBy(acc)
	if not joint then return false end
	local box = side == "C1" and joint.C1 * joint.C0:Inverse() or joint.C0 * joint.C1:Inverse()
	rec.handle, rec.joint, rec.limb, rec.side = handle, joint, limb, side
	rec.base, rec.wrote = joint[side], joint[side]
	rec.it = rec.kind.New(rec.kind.Root(limb.Name, limb.Size, box, handle.Size), box.Position, math.random())
	local sway = acc:GetAttribute(Tails.SWAY)
	if sway == nil then sway = acc:GetAttribute(Ears.MUCH) end
	rec.much = sway == false and 0 or tonumber(sway) or 1
	return true
end

local function still(rec)
	if rec.moved and rec.joint.Parent then
		rec.joint[rec.side] = rec.base
		rec.wrote = rec.joint[rec.side]
	end
	rec.moved = false
	rec.kind.Still(rec.it)
end

local function hidden(handle)
	return handle.Transparency >= 1 or handle.LocalTransparencyModifier >= 1
end

function WornSway.Update(realDt)
	if next(worn) == nil then return end
	local now = os.clock()
	local dt = math.min(realDt, LONGEST) * GameClock.Scale()
	InView.Look()
	for acc, rec in pairs(worn) do
		local joint, kind = rec.joint, rec.kind
		if joint and not (joint.Parent and joint.Part0 and joint.Part1) then
			rec.joint, joint = nil, nil              -- (dressed again)
		end
		if joint and now >= rec.look then
			rec.look = now + TRY
			letGo(rec.handle)              -- (Roblox put one on since, or on again)
		end
		if joint or find(acc, rec, now) then
			joint = rec.joint
			local much = math.clamp(tonumber(Config.Values[kind.VAR]) or 1, 0, 2)
			local on, _, looks = InView.Of(rec.handle.Position, 4)
			if much <= 0 or rec.much <= 0 or not on or looks > RANGE or hidden(rec.handle) then
				still(rec)
			elseif dt > 0 then
				if joint[rec.side] ~= rec.wrote then rec.base = joint[rec.side] end      -- (somebody else moved it)
				kind.Step(rec.it, dt, rec.limb.CFrame)
				joint[rec.side] = kind.Turn(rec.it, much * rec.much) * rec.base
				rec.wrote, rec.moved = joint[rec.side], true
			end
		end
	end
end

function WornSway.Start()
	for _, kind in ipairs({ Tails, Ears }) do
		local function add(acc)
			-- (Not one lying there, nor one in a picture.)
			if worn[acc] or not acc:IsDescendantOf(workspace) or acc:FindFirstAncestor("Ragdolls") then return end
			worn[acc] = { kind = kind }
		end
		CollectionService:GetInstanceAddedSignal(kind.TAG):Connect(add)
		CollectionService:GetInstanceRemovedSignal(kind.TAG):Connect(function(acc) worn[acc] = nil end)
		for _, acc in ipairs(CollectionService:GetTagged(kind.TAG)) do add(acc) end
	end
end

return WornSway
