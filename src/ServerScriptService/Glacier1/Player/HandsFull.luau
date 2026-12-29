-- ModuleScript: HandsFull
-- Parent: Player
--
-- NOT TWO THINGS IN ONE HAND: an accessory held in the hand (the server marks them:
-- Glacier1/WornMarks, GlacierModules/HandHeld) is out of sight while the body that wears
-- it holds a weapon or an item, on players, bots and NPCs, R6 bodies and R15 ones; and
-- back a moment after the hands are empty. With its lights and particles, on this screen
-- alone. avi_hide_handheld 0: left as they are.
--
-- By Transparency, not LocalTransparencyModifier: that one is written by whoever hides a
-- body from the eyes in it (Character, Spectate, Ragdoll). A body that falls is copied as
-- it is drawn, so what was put away stays away.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Modules   = ReplicatedStorage:WaitForChild("GlacierModules")
local Config    = require(Modules:WaitForChild("Config"))
local HandHeld  = require(Modules:WaitForChild("HandHeld"))
local R15Skin   = require(Modules:WaitForChild("R15Skin"))
local LocalHide = require(script.Parent:WaitForChild("LocalHide"))

local HandsFull = {}

local BACK = 0.35            -- seconds with nothing in hand before it is seen again (a swap)
local LOOK = 0.5             -- seconds between looks for more on it, or something shown again

local worn = {}              -- [accessory] = { [thing on it] = how it was }

local function putAway(acc, rec)
	for _, d in ipairs(acc:GetDescendants()) do
		if d:IsA("BasePart") or d:IsA("Decal") then
			if d.Transparency < 1 then
				rec.was[d] = d.Transparency
				d.Transparency = 1
			end
			if d:IsA("BasePart") then d:SetAttribute(LocalHide.AWAY, true) end
		elseif d:IsA("Light") then
			if d.Enabled then
				rec.was[d] = true
				d.Enabled = false
			end
		elseif LocalHide.IsEffect(d) then
			rec.was[d] = "effect"
			LocalHide.Set(d, true)
		end
	end
end

local function bringBack(acc, rec)
	for d, was in pairs(rec.was) do
		if was == "effect" then
			LocalHide.Set(d, false)
		elseif was == true then
			d.Enabled = true
		elseif d:GetAttribute(R15Skin.HID) == nil then      -- (else hidden for good, meanwhile: under an R15 body)
			d.Transparency = was
		end
	end
	for _, d in ipairs(acc:GetDescendants()) do
		if d:IsA("BasePart") then d:SetAttribute(LocalHide.AWAY, nil) end
	end
	rec.was = {}
end

function HandsFull.Update()
	if next(worn) == nil then return end
	local on = Config.Values.avi_hide_handheld ~= false
	local now = os.clock()
	for acc, rec in pairs(worn) do
		local body = acc.Parent
		if body and body.Name == R15Skin.NAME then body = body.Parent end
		if body then
			if on and body:FindFirstChild("Holding") then
				local handle = acc:FindFirstChild("Handle")
				if not rec.away or now >= rec.look or handle and handle.Transparency < 1 then
					rec.away, rec.look = true, now + LOOK
					putAway(acc, rec)
				end
				rec.till = now + BACK
			elseif rec.away and (not on or now >= rec.till) then
				rec.away = false
				bringBack(acc, rec)
			end
		end
	end
end

function HandsFull.Start()
	local function add(acc)
		-- (Not one lying there, nor one in a picture.)
		if worn[acc] or not acc:IsDescendantOf(workspace) or acc:FindFirstAncestor("Ragdolls") then return end
		worn[acc] = { was = {}, away = false, look = 0, till = 0 }
	end
	CollectionService:GetInstanceAddedSignal(HandHeld.TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(HandHeld.TAG):Connect(function(acc)
		local rec = worn[acc]
		worn[acc] = nil
		-- (It was none after all.)
		if rec and rec.away and acc.Parent then bringBack(acc, rec) end
	end)
	for _, acc in ipairs(CollectionService:GetTagged(HandHeld.TAG)) do add(acc) end
end

return HandsFull
