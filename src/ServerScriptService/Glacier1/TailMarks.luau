-- ModuleScript: TailMarks
-- Parent: Glacier1
--
-- WHICH ACCESSORIES ARE TAILS (GlacierModules/Tails): marked as a body is dressed, for
-- every screen to sway (Player/TailSway).
--
--   TailMarks.Mark(model)     a body just dressed. Does not yield.
--   TailMarks.Ids(model)      what its accessories are in the catalog, written on them:
--                             for one that copies are taken of (only the one Roblox
--                             dressed can say)
--
-- An accessory seldom has its own name on a body ("Accessory", "MeshPartAccessory"): it
-- is the catalog's that says Tail. Asked once an id, in the background, and only of what
-- hangs on a hip or a back.

local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")
local CollectionService  = game:GetService("CollectionService")

local Tails = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Tails"))

local TailMarks = {}

local LATE = 2               -- seconds: looked at once more, for what was still being put on

local names, asked = {}, {}  -- [id] = its name in the catalog; those waiting for it
local function nameOf(id, tell)
	if names[id] then return tell(names[id]) end
	if asked[id] then
		table.insert(asked[id], tell)
		return
	end
	asked[id] = { tell }
	task.spawn(function()
		local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, id, Enum.InfoType.Asset)
		local name = ok and type(info) == "table" and tostring(info.Name or "") or nil
		names[id] = name            -- (Not answered: asked again for the next one.)
		local waiting = asked[id]
		asked[id] = nil
		for _, one in ipairs(name and waiting or {}) do one(name) end
	end)
end

local function spotOf(acc)
	local handle = acc:FindFirstChild("Handle")
	local points = {}
	for _, a in ipairs(handle and handle:GetChildren() or {}) do
		if a:IsA("Attachment") then table.insert(points, a.Name) end
	end
	return Tails.Spot(acc.AccessoryType.Name, points)
end

function TailMarks.Ids(model)
	local hum = model:FindFirstChildOfClass("Humanoid")
	local desc = hum and hum:FindFirstChildOfClass("HumanoidDescription")
	if not desc then return end
	local left = {}                     -- [type] = ids that did not say which they are
	for _, d in ipairs(desc:GetChildren()) do
		if d:IsA("AccessoryDescription") and d.AssetId > 0 then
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

local function mark(model)
	local known = false
	for _, acc in ipairs(model:GetChildren()) do
		if acc:IsA("Accessory") and not CollectionService:HasTag(acc, Tails.TAG) then
			if acc:GetAttribute(Tails.SWAY) ~= nil then
				CollectionService:AddTag(acc, Tails.TAG)          -- (a pack's own say)
			elseif spotOf(acc) then
				if Tails.Called(acc.Name) then
					CollectionService:AddTag(acc, Tails.TAG)
				else
					if not known and not acc:GetAttribute(Tails.ID) then
						known = true
						TailMarks.Ids(model)
					end
					local id = tonumber(acc:GetAttribute(Tails.ID))
					if id then
						nameOf(id, function(name)
							if acc.Parent and Tails.Called(name) then CollectionService:AddTag(acc, Tails.TAG) end
						end)
					end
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
		warn("[Tails] " .. tostring(err))
	end
end

function TailMarks.Mark(model)
	try(model)
	task.delay(LATE, function()
		if model.Parent then try(model) end
	end)
end

return TailMarks
