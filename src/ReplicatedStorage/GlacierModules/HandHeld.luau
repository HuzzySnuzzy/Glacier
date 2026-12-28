-- ModuleScript: HandHeld
-- Parent: ReplicatedStorage.GlacierModules
--
-- ACCESSORIES HELD IN THE HAND: a sword, a cup, a plush an avatar carries about. They
-- hang on an arm (Roblox sells them as Shoulder accessories) and are in the way of
-- whatever the hand holds in the game. The server finds them as a body is dressed and
-- marks them (Glacier1/WornMarks); each screen puts them out of sight while that body
-- holds something (Player/HandsFull), and no first person arms wear one (Strip).
--
--   HandHeld.Says(name)        "held", "worn", or nil: what a name makes of it
--   HandHeld.Shaped(box, size, hand, shoulder)   whether it is shaped and placed like
--                              something in the hand: about the hand, and more than a
--                              glove or a sleeve is. In the limb's own space.
--   HandHeld.Is(acc, name)     whether this one, on a body, is. name: the catalog's, if
--                              it is known; the accessory's own otherwise
--   HandHeld.Strip(model)      a model without any
--
-- A pack's own say: the attribute HandHeld on the accessory, true or false. Plain Lua 5.1
-- (tools/test_handheld.lua).

local R15Skin = require(script.Parent:WaitForChild("R15Skin"))

local HandHeld = {}

HandHeld.TAG = "GlacierHandHeld"
HandHeld.SAY = "HandHeld"

local V3 = Vector3.new

--=====================================================================
-- BY ITS NAME
--=====================================================================

local function set(list)
	local out = {}
	for w in string.gmatch(list, "%S+") do out[w] = true end
	return out
end
local SURE = set("handheld held holding holdable")
local THINGS = set([[sword greatsword katana blade dagger knife axe battleaxe scythe spear staff wand bow crossbow gun pistol
	revolver rifle shotgun hammer mace bat club trident lance halberd sickle kunai machete sceptre scepter cane shield saber
	sabre lightsaber whip chainsaw pickaxe shovel broom lantern torch flashlight candle cup mug coffee boba drink soda juice bottle
	milkshake latte tea matcha phone iphone camera mic microphone guitar violin book bag purse handbag tote briefcase suitcase basket
	bucket umbrella parasol fan bouquet flower rose balloon plush plushie teddy doll lollipop candy icecream popcorn pizza burger donut
	sign flag pom lightstick glowstick controller laptop tablet leash skateboard]])
local WORN = set([[glove mitten gauntlet bracer vambrace sleeve armband band bandage wrap bracelet bangle watch wristwatch cuff ring
	chain claw nail paw tattoo cast armor armour pauldron pad spike wing cape cloak scarf warmer arm shirt jacket sweater hoodie
	strap patch shoulder]])
function HandHeld.Says(name)
	if type(name) ~= "string" then return nil end
	name = string.lower((string.gsub(name, "(%l)(%u)", "%1 %2")))
	if string.find(name, "hand[%s%-]held") or string.find(name, "in%s+%a*%s*hands?%f[%A]") then return "held" end
	local thing, worn = false, false
	for w in string.gmatch(name, "%a+") do
		local one = string.gsub(w, "s$", "")
		if SURE[w] then return "held" end
		thing, worn = thing or THINGS[w] or THINGS[one] or false, worn or WORN[w] or WORN[one] or false
	end
	if thing == worn then return nil end        -- (neither; or a rose on a sleeve)
	return thing and "held" or "worn"
end

--=====================================================================
-- BY ITS SHAPE
--=====================================================================

local GRIP = 0.45            -- studs from the hand: in it
local ABOUT = 0.9            -- ...near it, for one whose name says what it is
local OUT = 0.95             -- it reaches this far from the arm's middle (an arm is half a stud),
local BELOW = 0.9            -- ...or this far below the hand: no glove
local BEHIND = V3(0, 0, 0.4) -- ...and it is not about the shoulder, nor hanging behind it: a sleeve, a cape

local function off(box, size, p)
	local q = box:Inverse() * p
	local x = math.max(math.abs(q.X) - size.X / 2, 0)
	local y = math.max(math.abs(q.Y) - size.Y / 2, 0)
	local z = math.max(math.abs(q.Z) - size.Z / 2, 0)
	return math.sqrt(x * x + y * y + z * z)
end

function HandHeld.Shaped(box, size, hand, shoulder)
	if off(box, size, hand) > GRIP or off(box, size, shoulder) < 0.1 or off(box, size, shoulder + BEHIND) < 0.1 then return false end
	local r, u, b, c = box.RightVector, box.UpVector, box.LookVector, box.Position
	local function half(axis) return (math.abs(r[axis]) * size.X + math.abs(u[axis]) * size.Y + math.abs(b[axis]) * size.Z) / 2 end
	return math.abs(c.X - hand.X) + half("X") > OUT or math.abs(c.Z - hand.Z) + half("Z") > OUT or hand.Y - (c.Y - half("Y")) > BELOW
end

--=====================================================================
-- ONE ON A BODY
--=====================================================================

-- The hand and the shoulder of the arm it hangs on, in that limb's space, the arm straight
-- down. Nil: not an arm.
local function armOf(limb)
	local side, part = string.match(limb.Name, "^(%a+) (Arm)$")
	if side then return V3(0, limb.Size.Y * -0.45, 0), V3(0, limb.Size.Y * 0.4, 0) end
	side, part = string.match(limb.Name, "^(%a-t)(%u%a+)$")
	if not ((side == "Left" or side == "Right") and (part == "UpperArm" or part == "LowerArm" or part == "Hand")) then return nil end
	local body = limb.Parent
	local function point(name, attachment, usual)
		local p = body and body:FindFirstChild(side .. name)
		local a = p and p:FindFirstChild(side .. attachment .. "RigAttachment")
		return a and a:IsA("Attachment") and a.Position or V3(0, usual, 0)
	end
	-- (Without its attachments: as Roblox's blocky one is.)
	local elbow = point("UpperArm", "Elbow", -0.334) - point("LowerArm", "Elbow", 0.259)       -- from the forearm's middle to the upper arm's
	local wrist = point("LowerArm", "Wrist", -0.501) - point("Hand", "Wrist", 0.125)
	local top = V3(0, 0.39, 0)
	if part == "UpperArm" then return elbow + wrist, top end
	if part == "LowerArm" then return wrist, top - elbow end
	return V3(0, 0, 0), top - elbow - wrist
end

function HandHeld.Is(acc, name)
	local said = acc:GetAttribute(HandHeld.SAY)
	if type(said) == "boolean" then return said end
	local handle = acc:FindFirstChild("Handle")
	if not (handle and handle:IsA("BasePart")) then return false end
	local limb, box = R15Skin.HeldBy(handle)
	if not limb then return false end
	local says = HandHeld.Says(name or acc.Name)
	local hand, shoulder = armOf(limb)
	if not hand then
		-- (Some hang what is in the hand on the body itself: only by its word.)
		return limb.Name ~= "Head" and says == "held" and string.find(string.lower(name or acc.Name), "held") ~= nil
	end
	if handle:FindFirstChild("RightGripAttachment") or handle:FindFirstChild("LeftGripAttachment") then return says ~= "worn" end
	if not box then return says == "held" end
	if says == "worn" or off(box, handle.Size, hand) > ABOUT then return false end
	return says == "held" or HandHeld.Shaped(box, handle.Size, hand, shoulder)
end

function HandHeld.Strip(model)
	for _, acc in ipairs(model:GetChildren()) do
		if acc:IsA("Accessory") and HandHeld.Is(acc) then acc:Destroy() end
	end
end

return HandHeld
