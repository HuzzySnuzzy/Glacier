-- ModuleScript: ReplicatedStorage.GlacierModules.HandlePart
--
-- WHICH PART OF A HELD MODEL IS ITS HANDLE: the part a hand closes on, that
-- everything else in the model is welded to.
--
--   1. its PrimaryPart
--   2. a part called "Handle"
--   3. the part the server marked as its first (Mark)
--   4. its first part
--
-- Not just "the first part": a client has a model's parts in whatever order
-- they reached it, which is not the order they were made in and not the same
-- every time. The Tycoon's pick was held by its handle on the server, and by its
-- pommel or its wrapping in your own first-person hands. So the server, where
-- the order is the model's own, marks it while a pack is put in
-- (PackServer), for a model that says it in no other way.
--
-- (Plain Lua 5.1 syntax: tools/test_handlepart.lua runs it.)

local HandlePart = {}

HandlePart.MARK = "GlacierHandle"

local function named(model)
	local part = model:FindFirstChild("Handle", true)
	if part and part:IsA("BasePart") then return part end
	return nil
end

function HandlePart.Of(model)
	if not model then return nil end
	if model:IsA("BasePart") then return model end
	if model:IsA("Model") and model.PrimaryPart then return model.PrimaryPart end
	local part = named(model)
	if part then return part end
	local first = nil
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			if d:GetAttribute(HandlePart.MARK) then return d end
			first = first or d
		end
	end
	return first
end

-- The server's, on a model before any client has it: says which is its first
-- part, when there is more than one and nothing else says which is the handle.
function HandlePart.Mark(model)
	if not (model and model:IsA("Model")) or model.PrimaryPart or named(model) then return end
	local first, more = nil, false
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			if d:GetAttribute(HandlePart.MARK) then return end
			if first then more = true else first = d end
		end
	end
	if more then first:SetAttribute(HandlePart.MARK, true) end
end

return HandlePart
