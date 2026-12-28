-- ModuleScript: WornMarks
-- Parent: Glacier1
--
-- WHAT A BODY WEARS THAT NEEDS SOMETHING DONE WITH IT, marked as it is dressed, for every
-- screen: tails (GlacierModules/Tails) and ears (GlacierModules/Ears), which Player/WornSway
-- moves, and what is held in the hand (GlacierModules/HandHeld), which Player/HandsFull
-- puts out of sight while the hand holds something else.
--
--   WornMarks.Mark(model)     a body just dressed. Does not yield.
--   WornMarks.Ids(model)      what its accessories are in the catalog, written on them:
--                             for one that copies are taken of (only the one Roblox
--                             dressed can say)
--
-- An accessory seldom has its own name on a body ("Accessory", "MeshPartAccessory"): it
-- is the catalog's that says Tail, or Ears. Asked once an id, in the background, and only of
-- what is worn where it matters.

local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")
local CollectionService  = game:GetService("CollectionService")

local Modules  = ReplicatedStorage:WaitForChild("GlacierModules")
local Tails    = require(Modules:WaitForChild("Tails"))
local Ears     = require(Modules:WaitForChild("Ears"))
local HandHeld = require(Modules:WaitForChild("HandHeld"))
local R15Skin  = require(Modules:WaitForChild("R15Skin"))

local WornMarks = {}

local LATE = 2               -- seconds: looked at once more, for what was still being put on
local AGAIN = 6              -- seconds until one that was not answered is asked again,
local TRIES = 3              -- ...so many times
local GAP = 0.15             -- seconds between two asked one at a time

--=====================================================================
-- ITS NAME IN THE CATALOG
--=====================================================================

local names, asked = {}, {}  -- [id] = its name; those waiting for it
local line, busy = {}, false -- { id, how often it was asked }
local refused = 0            -- times running that a hundred at once were not answered

-- The names of these, as far as Roblox says: { [id] = name }. Many at once if it can be
-- had, for a full server of avatars is hundreds of hats; one after another if not.
local function lookUp(batch)
	local got = {}
	if #batch > 1 and refused < 3 then
		local ids = {}
		for i, one in ipairs(batch) do ids[i] = one[1] end
		local ok, list = pcall(function()
			return game:GetService("AvatarEditorService"):GetBatchItemDetailsAsync(ids, Enum.AvatarItemType.Asset)
		end)
		if ok and type(list) == "table" then
			refused = 0
			for _, info in ipairs(list) do
				if tonumber(info.Id) and type(info.Name) == "string" then got[tonumber(info.Id)] = info.Name end
			end
		else
			refused = refused + 1
		end
	end
	local before = false
	for _, one in ipairs(batch) do
		if not got[one[1]] then
			if before then task.wait(GAP) end
			before = true
			local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, one[1], Enum.InfoType.Asset)
			if ok and type(info) == "table" then got[one[1]] = tostring(info.Name or "") end
		end
	end
	return got
end

local function work()
	if busy then return end
	busy = true
	task.spawn(function()
		while line[1] do
			local batch = {}
			while line[1] and #batch < 100 do table.insert(batch, table.remove(line, 1)) end
			local got = lookUp(batch)
			for _, one in ipairs(batch) do
				local id, tries = one[1], one[2]
				if got[id] then
					names[id] = got[id]
					local waiting = asked[id]
					asked[id] = nil
					for _, tell in ipairs(waiting or {}) do tell(got[id]) end
				elseif tries < TRIES then
					task.delay(AGAIN, function()
						table.insert(line, { id, tries + 1 })
						work()
					end)
				else
					asked[id] = nil      -- (asked again for the next one that wears it)
				end
			end
		end
		busy = false
	end)
end

local function nameOf(id, tell)
	if names[id] then return tell(names[id]) end
	if asked[id] then
		table.insert(asked[id], tell)
		return
	end
	asked[id] = { tell }
	table.insert(line, { id, 1 })
	work()
end

function WornMarks.Ids(model)
	local hum = model:FindFirstChildOfClass("Humanoid")
	local desc = hum and hum:FindFirstChildOfClass("HumanoidDescription")
	if not desc then return end
	local left = {}                     -- [type] = ids that did not say which they are
	local told = {}                     -- (a copy of one that was gone through: those are known)
	for _, acc in ipairs(model:GetChildren()) do
		if acc:IsA("Accessory") then told[acc:GetAttribute(Tails.ID) or 0] = true end
	end
	for _, d in ipairs(desc:GetChildren()) do
		if d:IsA("AccessoryDescription") and d.AssetId > 0 and not told[d.AssetId] then
			local ok, acc = pcall(d.GetAppliedInstance, d)
			if ok and typeof(acc) == "Instance" and acc:IsDescendantOf(model) then
				acc:SetAttribute(Tails.ID, d.AssetId)
			else
				local list = left[d.AccessoryType] or {}
				left[d.AccessoryType] = list
				table.insert(list, d.AssetId)
			end
		end
	end
	-- (The only one of its kind it wears, and the only one in the list: that one.)
	for kind, ids in pairs(left) do
		local found = {}
		for _, acc in ipairs(model:GetChildren()) do
			if acc:IsA("Accessory") and acc.AccessoryType == kind and not acc:GetAttribute(Tails.ID) then table.insert(found, acc) end
		end
		if #ids == 1 and #found == 1 then found[1]:SetAttribute(Tails.ID, ids[1]) end
	end
end

--=====================================================================
-- WHICH ARE WHICH
--=====================================================================

local function has(acc, tag) return CollectionService:HasTag(acc, tag) end

local function spotOf(acc, handle)
	local points = {}
	for _, a in ipairs(handle:GetChildren()) do
		if a:IsA("Attachment") then table.insert(points, a.Name) end
	end
	return Tails.Spot(acc.AccessoryType.Name, points)
end

-- What it is, going by that name. True: that settles it, and nobody need be asked.
local function judge(acc, handle, name)
	local limb = R15Skin.HeldBy(handle)
	local on = limb and limb.Name or ""
	local spot = spotOf(acc, handle)
	if spot then
		if Tails.Called(name) then
			CollectionService:AddTag(acc, Tails.TAG)
			return true
		end
	elseif on == "Head" then
		if Ears.Called(name) then
			acc:SetAttribute(Ears.MUCH, Ears.Much(name, acc.AccessoryType.Name))
			CollectionService:AddTag(acc, Ears.TAG)
			return true
		end
		return false
	end
	-- (By its shape until its name is known, which may say otherwise.)
	if HandHeld.Is(acc, name) then
		CollectionService:AddTag(acc, HandHeld.TAG)
	elseif has(acc, HandHeld.TAG) then
		CollectionService:RemoveTag(acc, HandHeld.TAG)
	end
	return not spot and HandHeld.Says(name) ~= nil
end

local function mark(model)
	local known = false
	for _, acc in ipairs(model:GetChildren()) do
		local handle = acc:IsA("Accessory") and acc:FindFirstChild("Handle")
		-- (Nor one that is fitted to the body like a skin: a jacket.)
		if handle and handle:IsA("BasePart") and not has(acc, Tails.TAG) and not has(acc, Ears.TAG)
			and not handle:FindFirstChildWhichIsA("WrapLayer") then
			local id = tonumber(acc:GetAttribute(Tails.ID))
			if acc:GetAttribute(Tails.SWAY) ~= nil then
				-- (A pack's own say, as much as it says.)
				CollectionService:AddTag(acc, Ears.Called(acc.Name) and Ears.TAG or Tails.TAG)
			elseif not judge(acc, handle, names[id or false] or acc.Name) then
				if not known and not id then
					known = true
					WornMarks.Ids(model)
				end
				id = tonumber(acc:GetAttribute(Tails.ID))
				if id and not names[id] then
					nameOf(id, function(name)
						if acc.Parent and handle.Parent then judge(acc, handle, name) end
					end)
				end
			end
		end
	end
end

-- (Never in the way of dressing somebody: a fault is said, once.)
local warned = false
local function try(model)
	local ok, err = pcall(mark, model)
	if not ok and not warned then
		warned = true
		warn("[Worn] " .. tostring(err))
	end
end

function WornMarks.Mark(model)
	try(model)
	task.delay(LATE, function()
		if model.Parent then try(model) end
	end)
end

return WornMarks
