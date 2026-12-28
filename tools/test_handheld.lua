-- tools/test_handheld.lua: which accessories are held in the hand (GlacierModules/HandHeld,
-- the real one, with the real R15Skin), outside Roblox: by name, by shape on an R6 arm and
-- on an R15 one, and what a pack says. Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_handheld.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
local T = assert(loadfile(root .. "/tools/test_r15skin.lua"))(root, "dump")
local vec = T.vec
script = { Parent = { WaitForChild = function(_, name) return name end } }
local real = require
require = function(name) return name == "R15Skin" and T.M or real(name) end
local H = dofile(root .. "/src/ReplicatedStorage/GlacierModules/HandHeld.luau")

-- BY ITS NAME
for _, name in ipairs({ "Black Katana", "[Right Hand] Iced Coffee", "Handheld Plushie", "Held Teddy", "Hand-Held Fan", "Sword In Your Hand", "BobaTea", "Red Balloons", "Wizard Staff", "Accessory (IceCreamCup)", "Strawberry In Hand" }) do
	check(H.Says(name) == "held", name .. " is held: " .. tostring(H.Says(name)))
end
for _, name in ipairs({ "Black Gloves", "Fur Arm Warmers", "WolfPaws", "Gold Bracelet (Left)", "Shoulder Pads", "Iron Gauntlet", "Demon Claws", "Bandaged Arm" }) do
	check(H.Says(name) == "worn", name .. " is worn: " .. tostring(H.Says(name)))
end
for _, name in ipairs({ "Accessory", "MeshPartAccessory", "Rose Tattoo", "Shoulder Plush", "Kitty", "", "Shielding", "Beheld" }) do
	check(H.Says(name) == nil, name .. " says neither: " .. tostring(H.Says(name)))
end
check(H.Says(nil) == nil, "nameless says nothing")

-- ON A BODY: `limb` holds the box, in its own space, by a weld or a constraint.
local function part(name, size, parent)
	local p = { Name = name, Size = size, Parent = parent, kids = {} }
	function p:IsA(c) return c == "BasePart" end
	function p:GetChildren() return self.kids end
	function p:FindFirstChild(k) for _, d in ipairs(self.kids) do if d.Name == k then return d end end end
	if parent then table.insert(parent.kids, p) end
	return p
end
local function thing(name, limb, at, size, how, attrs)
	local acc = part(name, nil, limb.Parent)
	acc.GetAttribute = function(_, k) return (attrs or {})[k] end
	acc.IsA = function(_, c) return c == "Accessory" end
	acc.Destroy = function(me) for i, k in ipairs(me.Parent.kids) do if k == me then table.remove(me.Parent.kids, i) end end end
	local h = part("Handle", size, acc)
	local off = CFrame.new(vec(0.3, -0.2, 0.1)) * CFrame.Angles(0.4, 1, -0.3)      -- (wherever it is held by)
	local function joint(class, t) t.Name, t.IsA = "Joint", function(_, c) return c == class end table.insert(h.kids, t) end
	if how == "constraint" then
		joint("RigidConstraint", { Attachment0 = { Parent = limb, CFrame = at * off }, Attachment1 = { Parent = h, CFrame = off } })
	elseif how == "other way" then
		joint("JointInstance", { Part0 = limb, Part1 = h, C0 = at * off, C1 = off })
	else
		joint("JointInstance", { Part0 = h, Part1 = limb, C0 = off, C1 = at * off })
	end
	return acc
end
local function body() return part("Body") end
local WAYS = { "weld", "other way", "constraint" }
local function R(x, y, z) return CFrame.Angles(math.rad(x or 0), math.rad(y or 0), math.rad(z or 0)) end

-- The arm straight down, the hand at the bottom: on an R6 arm, and on each part of an R15 one.
local r6 = body()
local ARM = part("Right Arm", vec(1, 2, 1), r6)
local r15 = body()
local UP, LOW, HAND = part("RightUpperArm", vec(1, 1.17, 1), r15), part("RightLowerArm", vec(1, 1.05, 1), r15), part("RightHand", vec(1, 0.3, 1), r15)
local limbs = {
	{ ARM, vec(0, -0.9, 0) }, { UP, vec(0, -1.22, 0) }, { LOW, vec(0, -0.626, 0) }, { HAND, vec(0, 0, 0) },
}
-- From the hand, box and size: held things, whatever their name.
local HELD = {
	["a sword pointing ahead"] = { CFrame.new(vec(0, 0, -2)), vec(0.4, 0.5, 4.6) },
	["a sword held up"] = { CFrame.new(vec(0, 1.6, -0.7)), vec(0.3, 4.4, 0.6) },
	["a sword over the shoulder's height, leaning"] = { CFrame.new(vec(0, 1, -1.1)) * R(-40), vec(0.3, 4, 0.5) },
	["a sword hanging down"] = { CFrame.new(vec(0, -1.6, 0)), vec(0.4, 3.6, 0.6) },
	["a cup"] = { CFrame.new(vec(0, 0.1, -0.8)), vec(0.8, 1.1, 0.8) },
	["a big plush"] = { CFrame.new(vec(0.3, -0.3, -0.7)), vec(2, 2, 1.6) },
	["a bag"] = { CFrame.new(vec(0, -1.1, 0)), vec(0.7, 2, 1.8) },
	["a balloon on a string"] = { CFrame.new(vec(0.4, 2.5, -1)), vec(1.6, 5.4, 1.6) },
}
-- ...and things that are not.
local NOT = {
	["a glove"] = { CFrame.new(vec(0, 0.1, 0)), vec(1.15, 0.9, 1.15) },
	["a furry cuff"] = { CFrame.new(vec(0, 0.4, 0)), vec(1.7, 0.7, 1.7) },
	["a sleeve"] = { CFrame.new(vec(0, 0.9, 0)), vec(1.3, 2.1, 1.3) },
	["a wide sleeve"] = { CFrame.new(vec(0, 0.7, 0)), vec(2.4, 2.6, 2) },
	["a wristwatch"] = { CFrame.new(vec(0, 0.35, 0)), vec(1.1, 0.3, 1.1) },
	["a shoulder pad"] = { CFrame.new(vec(0.1, 2, 0)), vec(1.6, 0.9, 1.5) },
	["a parrot on the shoulder"] = { CFrame.new(vec(0, 2.7, 0)), vec(0.8, 1.5, 1) },
	["a cape from the shoulder"] = { CFrame.new(vec(0, 0.7, 0.8)), vec(1.6, 3.4, 1.2) },
}
for _, limb in ipairs(limbs) do
	local on = limb[1].Name
	local to = CFrame.new(limb[2])
	for i, how in ipairs(WAYS) do
		for what, b in pairs(HELD) do check(H.Is(thing("Accessory", limb[1], to * b[1], b[2], how)), ("%s on the %s (%s) is held"):format(what, on, how)) end
		for what, b in pairs(NOT) do check(not H.Is(thing("Accessory", limb[1], to * b[1], b[2], how)), ("%s on the %s (%s) is not"):format(what, on, how)) end
	end
	-- Its name over its shape, near enough to the hand; its catalog name over its own.
	local fist = { to * CFrame.new(vec(0, 0.1, 0)), vec(1.1, 0.8, 1.1) }
	check(H.Is(thing("Accessory", limb[1], fist[1], fist[2]), "Tiny Boba Cup"), "called a cup, a small thing is one")
	check(not H.Is(thing("Accessory", limb[1], to * CFrame.new(vec(0, -1, 0)), vec(1.4, 2.4, 1.4)), "Huge Wolf Claws"), "called claws, a long thing is not held")
	check(not H.Is(thing("KnightSword", limb[1], to * CFrame.new(vec(0, 2.6, 0)), vec(0.6, 1.4, 1))), "a sword up on the shoulder is not in the hand")
	check(H.Is(thing("Accessory", limb[1], fist[1], fist[2], nil, { HandHeld = true })) and not H.Is(thing("Sword", limb[1], to * CFrame.new(vec(0, 0, -2)), vec(0.4, 0.5, 4.6), nil, { HandHeld = false })), "a pack's own say")
end
-- With attachments of its own, a longer arm's hand is where they say.
for _, a in ipairs({ { UP, "RightElbowRigAttachment", -0.8 }, { LOW, "RightElbowRigAttachment", 0.7 }, { LOW, "RightWristRigAttachment", -0.8 }, { HAND, "RightWristRigAttachment", 0.2 } }) do
	table.insert(a[1].kids, { Name = a[2], Position = vec(0, a[3], 0), IsA = function(_, c) return c == "Attachment" end })
end
check(H.Is(thing("Accessory", UP, CFrame.new(vec(0, -2.5, -0.8)), vec(0.6, 0.8, 0.8))) and not H.Is(thing("Accessory", UP, CFrame.new(vec(0, -1.2, -0.8)), vec(0.6, 0.6, 0.8))), "a long arm's hand is lower")

-- NOT ON AN ARM
local torso, head, leg = part("Torso", vec(2, 2, 1), r6), part("Head", vec(1, 1, 1), r6), part("Right Leg", vec(1, 2, 1), r6)
local far = CFrame.new(vec(1.5, -0.9, -2))
check(H.Is(thing("Handheld Sword", torso, far, vec(0.4, 0.5, 4))) and H.Is(thing("Accessory", torso, far, vec(0.4, 0.5, 4)), "Held Sword"), "hung on the body, and called held")
check(not H.Is(thing("Sword", torso, far, vec(0.4, 0.5, 4))) and not H.Is(thing("Accessory", torso, CFrame.new(vec(0, 0, 0.8)), vec(1, 4, 0.4)), "Katana On Back"), "a sword on the back stays")
check(not H.Is(thing("Held Back Hair", head, CFrame.new(), vec(1.4, 1.4, 1.4))) and not H.Is(thing("Accessory", leg, CFrame.new(vec(0, -0.9, -2)), vec(0.4, 0.5, 4))), "nor anything on a head or a leg")

-- FIRST PERSON ARMS made from an avatar.
local vm = body()
local arm = part("Right Arm", vec(1, 2, 1), vm)
thing("Accessory", arm, CFrame.new(vec(0, -0.9, -2)), vec(0.4, 0.5, 4.6))
thing("Accessory", arm, CFrame.new(vec(0, -0.8, 0)), vec(1.15, 0.9, 1.15))
H.Strip(vm)
check(#vm.kids == 2 and vm.kids[2].kids[1].Size.X == 1.15, "the sword goes, the glove stays: " .. #vm.kids)

print(("handheld: %d checks, %d failed"):format(n, bad))
if bad > 0 then os.exit(1) end
